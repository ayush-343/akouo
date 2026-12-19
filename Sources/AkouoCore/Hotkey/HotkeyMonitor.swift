import Foundation
import CoreGraphics

public enum TriggerKey: String, CaseIterable, Codable, Sendable { case fn, rightOption, rightCommand }

/// Listen-only global event tap that turns primary (dictation), optional secondary (voice edit),
/// and Esc events into `HotkeyEvent`s.
public final class HotkeyMonitor: @unchecked Sendable {
    private let trigger: TriggerKey
    private let secondaryTrigger: TriggerKey?
    private let onEvent: (HotkeyEvent) -> Void
    private let onSecondaryEvent: ((HotkeyEvent) -> Void)?
    private var tap: CFMachPort?
    private var runLoop: CFRunLoop?
    private var thread: Thread?
    private var triggerDown = false
    private var secondaryDown = false

    public init(
        trigger: TriggerKey,
        secondaryTrigger: TriggerKey? = nil,
        onEvent: @escaping (HotkeyEvent) -> Void,
        onSecondaryEvent: ((HotkeyEvent) -> Void)? = nil
    ) {
        self.trigger = trigger
        self.secondaryTrigger = (secondaryTrigger == trigger) ? nil : secondaryTrigger
        self.onEvent = onEvent
        self.onSecondaryEvent = onSecondaryEvent
    }

    /// Returns false if the event tap can't be created (no Accessibility permission).
    public func start() -> Bool {
        guard tap == nil else { return true }
        let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue) | CGEventMask(1 << CGEventType.keyDown.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon!).takeUnretainedValue()
            monitor.handle(type: type, event: event)
            return Unmanaged.passUnretained(event)
        }
        let retained = Unmanaged.passRetained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                                          eventsOfInterest: mask, callback: callback,
                                          userInfo: retained) else { Unmanaged<HotkeyMonitor>.fromOpaque(retained).release(); return false }
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)!
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            self?.runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            ready.signal()
            CFRunLoopRun()
            // Tap thread is done: tear down here so no other thread touches tap/triggerDown.
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            self?.tap = nil
            self?.runLoop = nil
            self?.triggerDown = false
            self?.secondaryDown = false
            Unmanaged<HotkeyMonitor>.fromOpaque(retained).release()
        }
        thread.name = "akouo.hotkey"
        self.thread = thread
        thread.start()
        ready.wait()
        return true
    }

    /// Asks the tap thread to tear the tap down; returns without waiting.
    public func stop() {
        guard let runLoop else { return }
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { CFRunLoopStop(CFRunLoopGetCurrent()) }
        CFRunLoopWakeUp(runLoop)
    }

    private func handle(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        // Ignore Akouo's own synthetic ⌘C / ⌘V events so they never trigger `.chord` cancellation.
        if Self.isSyntheticAkouoEvent(event) {
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let keycode = event.getIntegerValueField(.keyboardEventKeycode)
        if type == .keyDown {
            if keycode == 53 {
                onEvent(.escape)
                onSecondaryEvent?(.escape)
            } else {
                if triggerDown { onEvent(.chord) }
                if secondaryDown { onSecondaryEvent?(.chord) }
            }
            return
        }
        guard type == .flagsChanged else { return }

        if let down = matchTrigger(trigger, keycode: keycode, flags: event.flags), down != triggerDown {
            triggerDown = down
            onEvent(down ? .down(at: now) : .up(at: now))
        }
        if let secondary = secondaryTrigger,
           let down = matchTrigger(secondary, keycode: keycode, flags: event.flags),
           down != secondaryDown {
            secondaryDown = down
            onSecondaryEvent?(down ? .down(at: now) : .up(at: now))
        }
    }

    internal static func isSyntheticAkouoEvent(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.eventSourceUserData) == SystemKeys.syntheticEventTag
    }

    private func matchTrigger(_ key: TriggerKey, keycode: Int64, flags: CGEventFlags) -> Bool? {
        switch key {
        case .fn:
            return flags.contains(.maskSecondaryFn)
        case .rightOption:
            guard keycode == 61 else { return nil }
            return flags.contains(.maskAlternate)
        case .rightCommand:
            guard keycode == 54 else { return nil }
            return flags.contains(.maskCommand)
        }
    }
}
