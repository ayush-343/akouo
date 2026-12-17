import Foundation

public final class FileAudioSource: AudioCapturing {
    private let samples: [Float]
    public init(samples: [Float]) { self.samples = samples }
    public func start() throws {}
    public func stop() -> [Float] { samples }
    public var level: Float { 0.5 }
}
