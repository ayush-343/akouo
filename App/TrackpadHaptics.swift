import AppKit
import Darwin
import Foundation
import IOKit

enum HapticEvent {
    case start
    case lockHandsFree
    case processing
    case finished
    case cancel
    case failed
}

/// Triggers physical Force Touch trackpad vibrations even when Akouo is in the background
/// and no finger is touching the trackpad, using `MultitouchSupport.framework`'s `MTActuator`
/// loaded dynamically at runtime (with automatic fallback to `NSHapticFeedbackManager`).
@MainActor enum TrackpadHaptics {
    static func perform(_ event: HapticEvent, intensity: Double) {
        let clamped = min(1.0, max(0.2, intensity))
        let profile = actuationProfile(for: clamped)

        let actuationID: Int32
        switch event {
        case .start, .lockHandsFree, .finished:
            actuationID = profile.primaryID
        case .processing, .cancel, .failed:
            actuationID = profile.secondaryID
        }

        if !MTActuatorBridge.shared.actuate(actuationID: actuationID) {
            // Fallback when no Force Touch actuator is available (e.g. external desktop Mac).
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    private struct ActuationProfile {
        let primaryID: Int32
        let secondaryID: Int32
    }

    /// Maps the 0.2...1.0 slider to a single crisp Force Touch hardware actuation ID.
    private static func actuationProfile(for intensity: Double) -> ActuationProfile {
        switch intensity {
        case ..<0.35:
            return ActuationProfile(primaryID: 3, secondaryID: 3)
        case ..<0.55:
            return ActuationProfile(primaryID: 4, secondaryID: 3)
        case ..<0.75:
            return ActuationProfile(primaryID: 5, secondaryID: 4)
        case ..<0.95:
            return ActuationProfile(primaryID: 6, secondaryID: 5)
        default:
            return ActuationProfile(primaryID: 16, secondaryID: 6)
        }
    }
}

/// Runtime `dlopen` / `dlsym` bridge to `MultitouchSupport.framework`'s `MTActuator` API.
@MainActor private final class MTActuatorBridge {
    static let shared = MTActuatorBridge()

    private typealias CreateFn = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
    private typealias OpenFn = @convention(c) (CFTypeRef) -> IOReturn
    private typealias CloseFn = @convention(c) (CFTypeRef) -> IOReturn
    private typealias ActuateFn = @convention(c) (CFTypeRef, Int32, UInt32, Float32, Float32) -> IOReturn

    private let createFromDeviceID: CreateFn?
    private let openActuator: OpenFn?
    private let closeActuator: CloseFn?
    private let actuateFn: ActuateFn?
    private var cachedDeviceIDs: [UInt64] = []

    private init() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let handle = dlopen(path, RTLD_LAZY) else {
            createFromDeviceID = nil
            openActuator = nil
            closeActuator = nil
            actuateFn = nil
            return
        }
        createFromDeviceID = Self.loadSymbol(handle, "MTActuatorCreateFromDeviceID", as: CreateFn.self)
        openActuator = Self.loadSymbol(handle, "MTActuatorOpen", as: OpenFn.self)
        closeActuator = Self.loadSymbol(handle, "MTActuatorClose", as: CloseFn.self)
        actuateFn = Self.loadSymbol(handle, "MTActuatorActuate", as: ActuateFn.self)
        cachedDeviceIDs = Self.discoverActuatorDeviceIDs()
    }

    private static func loadSymbol<T>(_ handle: UnsafeMutableRawPointer, _ name: String, as type: T.Type) -> T? {
        guard let sym = dlsym(handle, name) else { return nil }
        return unsafeBitCast(sym, to: type)
    }

    func actuate(actuationID: Int32) -> Bool {
        guard let createFromDeviceID, let openActuator, let closeActuator, let actuateFn else {
            return false
        }

        if cachedDeviceIDs.isEmpty {
            cachedDeviceIDs = Self.discoverActuatorDeviceIDs()
        }

        if fire(on: cachedDeviceIDs, actuationID: actuationID, create: createFromDeviceID, open: openActuator, close: closeActuator, actuate: actuateFn) {
            return true
        }

        // Re-discover once in case of sleep/wake or external Magic Trackpad hot-plug.
        cachedDeviceIDs = Self.discoverActuatorDeviceIDs()
        return fire(on: cachedDeviceIDs, actuationID: actuationID, create: createFromDeviceID, open: openActuator, close: closeActuator, actuate: actuateFn)
    }

    private func fire(
        on deviceIDs: [UInt64],
        actuationID: Int32,
        create: CreateFn,
        open: OpenFn,
        close: CloseFn,
        actuate: ActuateFn
    ) -> Bool {
        var didActuate = false
        for deviceID in deviceIDs {
            guard let actuator = create(deviceID)?.takeRetainedValue() else { continue }
            guard open(actuator) == kIOReturnSuccess else { continue }
            let result = actuate(actuator, actuationID, 0, 0.0, 0.0)
            _ = close(actuator)
            if result == kIOReturnSuccess {
                didActuate = true
            }
        }
        return didActuate
    }

    private static func discoverActuatorDeviceIDs() -> [UInt64] {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("AppleMultitouchDevice"),
              IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var ids: [UInt64] = []
        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            let supported = (IORegistryEntryCreateCFProperty(
                service,
                "ActuationSupported" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? Bool) ?? false
            guard supported else { continue }

            if let idNumber = IORegistryEntryCreateCFProperty(
                service,
                "Multitouch ID" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? NSNumber {
                ids.append(idNumber.uint64Value)
            }
        }
        return ids
    }
}
