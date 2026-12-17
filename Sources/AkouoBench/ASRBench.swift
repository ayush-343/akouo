import AkouoCore
import Foundation

func runASRBench(dir: String) async throws {
    let base = URL(fileURLWithPath: dir)
    let wavs = try FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "wav" }.sorted { $0.path < $1.path }
    let t = try await ParakeetTranscriber.load { _ in }
    await t.warmUp()
    var wers: [Double] = [], lat: [Double] = []
    for wav in wavs {
        let ref = try String(contentsOf: wav.deletingPathExtension().appendingPathExtension("txt"), encoding: .utf8)
        let samples = try WAVReader.read(wav)
        let start = ContinuousClock.now
        let hyp = try await t.transcribe(samples)
        let c = ContinuousClock.now - start
        lat.append(Double(c.components.seconds) * 1000 + Double(c.components.attoseconds) / 1e15)
        wers.append(WER.rate(reference: ref, hypothesis: hyp))
    }
    func pct(_ p: Double) -> Double {
        let s = lat.sorted()
        return s.isEmpty ? 0 : s[min(s.count - 1, Int((p * Double(s.count)).rounded(.up)) - 1)]
    }
    let mean = wers.isEmpty ? 0 : wers.reduce(0, +) / Double(wers.count)
    func r(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }
    print("{ \"files\": \(wers.count), \"wer\": \(r(mean)), \"latency_ms\": { \"p50\": \(r(pct(0.5))), \"p95\": \(r(pct(0.95))) } }")
}
