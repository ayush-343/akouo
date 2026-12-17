import Foundation
import Testing
@testable import AkouoCore

@Suite("QwenCleanerTests", .serialized)
struct QwenCleanerTests {
    private static func makeCleaner(maxTokensOverride: Int? = nil) throws -> QwenCleaner? {
        guard let path = ProcessInfo.processInfo.environment["AKOUO_CLEANUP_MODEL"], !path.isEmpty else {
            return nil
        }
        let modelURL = URL(fileURLWithPath: path)
        let manifestURL = modelURL.deletingLastPathComponent().appendingPathComponent("manifest.json")
        let manifest = try ModelManifest.load(from: manifestURL)
        return try QwenCleaner(modelURL: modelURL, manifest: manifest, maxTokensOverride: maxTokensOverride)
    }

    @Test(.tags(.model)) func correctsSelfCorrection() async throws {
        guard let cleaner = try Self.makeCleaner() else { return }
        await cleaner.warmUp()
        let out = await cleaner.clean("Meet at 2, actually 3.")
        #expect(out == "Meet at 3.")
    }

    @Test(.tags(.model)) func leavesPlainTextAlone() async throws {
        guard let cleaner = try Self.makeCleaner() else { return }
        await cleaner.warmUp()
        let out = await cleaner.clean("I actually liked the movie.")
        #expect(out == "I actually liked the movie.")
    }

    @Test(.tags(.model)) func truncatedOutputFallsBack() async throws {
        guard let cleaner = try Self.makeCleaner(maxTokensOverride: 8) else { return }
        await cleaner.warmUp()
        let long = String(repeating: "and then we talked about the plan ", count: 80)
        let out = await cleaner.clean(long)
        #expect(out == long)
    }

    @Test(.tags(.model)) func latencyUnder250ms() async throws {
        guard let cleaner = try Self.makeCleaner() else { return }
        await cleaner.warmUp()

        struct Case: Decodable { let input: String; let expected: String; let skill: String }
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("shared/handwritten_cases.json"))
        let cases = try JSONDecoder().decode([Case].self, from: data)
            .filter { $0.input.split(separator: " ").count <= 60 }
            .prefix(20)

        var latencies: [Double] = []
        for c in cases {
            let t0 = ContinuousClock.now
            _ = await cleaner.clean(c.input)
            let dt = t0.duration(to: .now)
            let secs = Double(dt.components.seconds) + Double(dt.components.attoseconds) / 1e18
            latencies.append(secs)
        }
        latencies.sort()
        let p95 = latencies[min(latencies.count - 1, Int(Double(latencies.count - 1) * 0.95))]
        #expect(p95 <= 0.25, "p95 latency was \(Int(p95 * 1000)) ms (limit 250 ms)")
    }
}
