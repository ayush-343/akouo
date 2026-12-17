import AVFoundation
import CoreAudio
import Foundation

public final class MicrophoneRecorder: AudioCapturing, @unchecked Sendable {
    nonisolated(unsafe) private static var loggedFallback = false
    private let deviceUID: String?
    private let maxSamples: Int
    private let onLimitReached: () -> Void
    private let lock = NSLock()
    private var engine: AVAudioEngine?
    private var samples: [Float] = []
    private var currentLevel: Float = 0
    private var limitFired = false

    public init(deviceUID: String? = nil, maxSeconds: Double = 300, onLimitReached: @escaping () -> Void) {
        self.deviceUID = deviceUID
        self.maxSamples = Int(maxSeconds * Resampler.outputRate)
        self.onLimitReached = onLimitReached
    }

    public var level: Float { lock.withLock { currentLevel } }

    public func snapshot() -> [Float] { lock.withLock { samples } }

    public func start() throws {
        if engine != nil { _ = stop() }
        lock.withLock { samples = []; currentLevel = 0; limitFired = false }
        let engine = AVAudioEngine()
        if let deviceUID {
            do { try Self.select(deviceUID: deviceUID, on: engine) } catch {
                if !Self.loggedFallback { Self.loggedFallback = true; NSLog("Akouo: saved microphone not found, using the system default") }
            }
        }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw AudioError.micUnavailable }
        let resampler = Resampler(inputRate: format.sampleRate, channels: Int(format.channelCount))
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            self?.append(resampler.convert(buffer))
        }
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw AudioError.micUnavailable
        }
        self.engine = engine
    }

    public func stop() -> [Float] {
        if let engine {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            self.engine = nil
        }
        return lock.withLock { samples }
    }

    private func append(_ chunk: [Float]) {
        guard !chunk.isEmpty else { return }
        var fire = false
        lock.withLock {
            let tail = chunk.suffix(800)  // ~50 ms
            currentLevel = min(1, (tail.reduce(0) { $0 + $1 * $1 } / Float(tail.count)).squareRoot())
            let room = maxSamples - samples.count
            if room > 0 { samples.append(contentsOf: chunk.prefix(room)) }
            if samples.count >= maxSamples && !limitFired { limitFired = true; fire = true }
        }
        if fire { onLimitReached() }
    }

    private static func select(deviceUID: String, on engine: AVAudioEngine) throws {
        var uid = deviceUID as CFString
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        let status = withUnsafeMutablePointer(to: &uid) {
            AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                       UInt32(MemoryLayout<CFString>.size), $0, &size, &deviceID)
        }
        guard status == noErr, deviceID != 0, let unit = engine.inputNode.audioUnit else { throw AudioError.micUnavailable }
        let set = AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                       &deviceID, UInt32(MemoryLayout<AudioDeviceID>.size))
        guard set == noErr else { throw AudioError.micUnavailable }
    }
}
