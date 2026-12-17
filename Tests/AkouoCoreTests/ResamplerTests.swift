import AVFoundation
import Testing
@testable import AkouoCore

func sine(freq: Double, amp: Float, rate: Double, seconds: Double) -> [Float] {
    (0..<Int(rate * seconds)).map { amp * Float(sin(2 * Double.pi * freq * Double($0) / rate)) }
}

func sineBuffer(freq: Double, rate: Double, seconds: Double, channels: Int) -> AVAudioPCMBuffer {
    let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate,
                               channels: AVAudioChannelCount(channels), interleaved: false)!
    let frames = AVAudioFrameCount(rate * seconds)
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
    buffer.frameLength = frames
    let samples = sine(freq: freq, amp: 0.5, rate: rate, seconds: seconds)
    for c in 0..<channels {
        for i in 0..<Int(frames) { buffer.floatChannelData![c][i] = samples[i] }
    }
    return buffer
}

/// Strongest frequency (1 Hz resolution) found with a Goertzel scan of 100...2000 Hz.
func dominantFrequency(_ samples: [Float], rate: Double) -> Double {
    var best = (freq: 0.0, power: -1.0)
    for f in stride(from: 100.0, through: 2000.0, by: 1.0) {
        let w = 2 * Double.pi * f / rate
        let coeff = 2 * cos(w)
        var s1 = 0.0, s2 = 0.0
        for x in samples {
            let s0 = Double(x) + coeff * s1 - s2
            s2 = s1; s1 = s0
        }
        let power = s1 * s1 + s2 * s2 - coeff * s1 * s2
        if power > best.power { best = (f, power) }
    }
    return best.freq
}

extension Double {
    func isApproximately(_ other: Double, within tolerance: Double) -> Bool { abs(self - other) <= tolerance }
}

@Test(arguments: [24_000.0, 44_100.0, 48_000.0]) func resamplesCommonRates(rate: Double) {
    let buf = sineBuffer(freq: 440, rate: rate, seconds: 1, channels: 2)
    let out = Resampler(inputRate: rate, channels: 2).convert(buf)
    #expect(abs(out.count - 16_000) <= 160)
    #expect(dominantFrequency(out, rate: 16_000).isApproximately(440, within: 5))
}

@Test func resamplesInterleavedStereo() {
    let rate = 48_000.0
    let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 2, interleaved: true)!
    let frames = AVAudioFrameCount(rate)
    let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
    buf.frameLength = frames
    let s = sine(freq: 440, amp: 0.5, rate: rate, seconds: 1)
    for i in 0..<Int(frames) { buf.floatChannelData![0][i * 2] = s[i]; buf.floatChannelData![0][i * 2 + 1] = s[i] }
    let out = Resampler(inputRate: rate, channels: 2).convert(buf)
    #expect(abs(out.count - 16_000) <= 160)
    #expect(dominantFrequency(out, rate: 16_000).isApproximately(440, within: 5))
}
