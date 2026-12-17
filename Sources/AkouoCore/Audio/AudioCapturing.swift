public protocol AudioCapturing: AnyObject {
    func start() throws            // throws AudioError.micUnavailable
    func stop() -> [Float]         // 16 kHz mono Float32 since start()
    var level: Float { get }       // 0...1 RMS of the last ~50 ms, for the indicator
    func snapshot() -> [Float]     // Non-destructive copy of audio captured so far (for live preview)
}

public extension AudioCapturing {
    func snapshot() -> [Float] { [] }
}

public enum AudioError: Error, Equatable { case micUnavailable }
