import AkouoCore
import Foundation

struct NoOpInserter: TextInserting {
    func insert(_ text: String) async -> InsertResult { .pasted }
}

@MainActor func runE2EBench(dir: String, modelPath: String? = nil) async throws {
    let base = URL(fileURLWithPath: dir)
    let wavs = try FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "wav" }.sorted { $0.path < $1.path }
    let t = try await ParakeetTranscriber.load { _ in }
    await t.warmUp()

    let cleaner: any Cleaner
    if let modelPath {
        let url = URL(fileURLWithPath: modelPath)
        let manifest = try ModelManifest.load(from: url.deletingLastPathComponent().appendingPathComponent("manifest.json"))
        let qwen = try QwenCleaner(modelURL: url, manifest: manifest)
        await qwen.warmUp()
        cleaner = qwen
    } else {
        cleaner = FillerCleaner()
    }

    var wers: [Double] = [], lat: [Double] = []
    for wav in wavs {
        let ref = try String(contentsOf: wav.deletingPathExtension().appendingPathExtension("txt"), encoding: .utf8)
        let session = DictationSession(audio: FileAudioSource(samples: try WAVReader.read(wav)),
                                       transcriber: t, cleaner: cleaner, inserter: NoOpInserter())
        await session.handle(.arm)
        let start = ContinuousClock.now
        await session.handle(.finish)
        let c = ContinuousClock.now - start
        guard case .finished(let text) = session.phase else { throw E2EError.notFinished(wav.lastPathComponent) }
        lat.append(Double(c.components.seconds) * 1000 + Double(c.components.attoseconds) / 1e15)
        wers.append(WER.rate(reference: ref, hypothesis: text))
    }
    func pct(_ p: Double) -> Double {
        let s = lat.sorted()
        return s.isEmpty ? 0 : s[min(s.count - 1, Int((p * Double(s.count)).rounded(.up)) - 1)]
    }
    let mean = wers.isEmpty ? 0 : wers.reduce(0, +) / Double(wers.count)
    func r(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }
    print("{ \"files\": \(wers.count), \"wer\": \(r(mean)), \"latency_ms\": { \"p50\": \(r(pct(0.5))), \"p95\": \(r(pct(0.95))) } }")
}

enum E2EError: Error { case notFinished(String) }
