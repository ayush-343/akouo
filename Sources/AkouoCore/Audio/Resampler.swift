import AVFoundation

/// Converts audio buffers of any rate / channel count to 16 kHz mono Float32 (channels averaged).
/// Keeps converter state between calls, so consecutive buffers of one stream join without clicks.
public struct Resampler {
    public static let outputRate: Double = 16_000

    private final class State: @unchecked Sendable {
        var converter: AVAudioConverter?
        var inputFormat: AVAudioFormat?
    }

    private let inputRate: Double
    private let channels: Int
    private let state = State()
    private let outputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Resampler.outputRate,
                                             channels: 1, interleaved: false)!

    public init(inputRate: Double, channels: Int) {
        self.inputRate = inputRate
        self.channels = channels
    }

    public func convert(_ buffer: AVAudioPCMBuffer) -> [Float] {
        // Downmix by averaging ourselves so every channel counts equally.
        guard let source = Self.averagedMono(buffer) else { return [] }
        if state.converter == nil || state.inputFormat != source.format {
            state.converter = AVAudioConverter(from: source.format, to: outputFormat)
            state.inputFormat = source.format
        }
        guard let converter = state.converter else { return [] }
        return run(converter, source)
    }

    private func run(_ converter: AVAudioConverter, _ source: AVAudioPCMBuffer) -> [Float] {
        let ratio = Resampler.outputRate / source.format.sampleRate
        let capacity = AVAudioFrameCount(Double(source.frameLength) * ratio) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return [] }
        var supplied = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if supplied { status.pointee = .noDataNow; return nil }
            supplied = true
            status.pointee = .haveData
            return source
        }
        guard error == nil, let data = out.floatChannelData else { return [] }
        return Array(UnsafeBufferPointer(start: data[0], count: Int(out.frameLength)))
    }

    /// Returns a mono Float32 buffer holding the channel average (the input itself when already mono), or nil.
    private static func averagedMono(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let count = Int(buffer.format.channelCount)
        if count == 1 { return buffer }
        guard count > 1, let data = buffer.floatChannelData,
              let monoFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: buffer.format.sampleRate,
                                             channels: 1, interleaved: false),
              let mono = AVAudioPCMBuffer(pcmFormat: monoFormat, frameCapacity: buffer.frameLength)
        else { return nil }
        mono.frameLength = buffer.frameLength
        let frames = Int(buffer.frameLength)
        let interleaved = buffer.format.isInterleaved
        let dst = mono.floatChannelData![0]
        for i in 0..<frames {
            var sum: Float = 0
            for c in 0..<count { sum += interleaved ? data[0][i * count + c] : data[c][i] }
            dst[i] = sum / Float(count)
        }
        return mono
    }
}
