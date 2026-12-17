public enum SpeechDetector {
    /// Speech = at least 5 frames of 30 ms whose RMS is >= 0.01.
    public static func containsSpeech(_ samples: [Float], sampleRate: Double = 16_000) -> Bool {
        let frame = Int(sampleRate * 0.030)
        guard frame > 0 else { return false }
        var loud = 0
        var start = 0
        while start + frame <= samples.count {
            var sum: Float = 0
            for i in start..<(start + frame) { sum += samples[i] * samples[i] }
            if (sum / Float(frame)).squareRoot() >= 0.01 {
                loud += 1
                if loud >= 5 { return true }
            }
            start += frame
        }
        return false
    }
}
