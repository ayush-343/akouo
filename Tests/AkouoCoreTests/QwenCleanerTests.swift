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
        let dir = modelURL.deletingLastPathComponent()
        let proManifestURL = dir.appendingPathComponent("manifest-pro.json")
        let stdManifestURL = dir.appendingPathComponent("manifest.json")
        let manifestURL = path.contains("v3") && FileManager.default.fileExists(atPath: proManifestURL.path)
            ? proManifestURL
            : stdManifestURL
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

    @Test(.tags(.model)) func polishToneRemovesFillersFormatsTimeAndLists() async throws {
        guard let cleaner = try Self.makeCleaner() else { return }
        await cleaner.warmUp()

        let lunchInput = "Hi, uh so I was thinking that we can go to uh one place I had in mind uh and uh it's basically for lunch tomorrow uh around uh twelve thirty a uh twelve thirty pm so I was thinking that I'll ask you out for uh lunch as a date."
        let veryCasual = await cleaner.polishTone(lunchInput, style: .veryCasual)
        print("VERY_CASUAL:", veryCasual ?? "nil")
        #expect(veryCasual != nil)
        if let out = veryCasual {
            let normalized = SpokenNumberNormalizer.normalize(out)
            #expect(!normalized.lowercased().contains(" uh "))
            #expect(normalized.contains("12:30"))
        }

        let groceryInput = "I need to buy groceries today milk eggs bread butter and apples"
        let naturalList = await cleaner.polishTone(groceryInput, style: .natural)
        print("NATURAL_LIST:", naturalList ?? "nil")
        #expect(naturalList != nil)
        if let out = naturalList {
            #expect(out.contains("\n") && (out.contains("- ") || out.contains("1.")))
        }

        let rewritten = await cleaner.rewrite(selection: "I wanted to reach out and let you know that I will be running a little bit late to the meeting today.", instruction: "make this much shorter")
        print("REWRITTEN:", rewritten ?? "nil")
        #expect(rewritten != nil)
        if let out = rewritten {
            #expect(out.count < 80)
        }
    }
}
