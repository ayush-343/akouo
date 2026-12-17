import Foundation
import Testing
@testable import AkouoCore

private struct GuardCase: Decodable {
    let input: String
    let output: String
    let ok: Bool
    let why: String

    static func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // AkouoCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
    }

    static func loadShared() throws -> [GuardCase] {
        let url = repoRoot().appendingPathComponent("shared/guard_cases.json")
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([GuardCase].self, from: data)
    }
}

@Suite("GuardTests")
struct GuardTests {
    @Test func sharedCases() throws {
        let cases = try GuardCase.loadShared()
        #expect(cases.count >= 40)
        for c in cases {
            #expect(Guard.check(input: c.input, output: c.output) == c.ok, Comment(rawValue: c.why))
        }
    }

    @Test func bundledPromptMatchesShared() throws {
        let sharedURL = GuardCase.repoRoot().appendingPathComponent("shared/prompt.json")
        let sharedData = try Data(contentsOf: sharedURL)
        let bundledURL = try #require(Bundle.module.url(forResource: "prompt", withExtension: "json"))
        let bundledData = try Data(contentsOf: bundledURL)
        let sharedObj = try JSONDecoder().decode([String: String].self, from: sharedData)
        let bundledObj = try JSONDecoder().decode([String: String].self, from: bundledData)
        #expect(sharedObj == bundledObj)
    }

    @Test func constantsMatchPythonConfig() throws {
        let configURL = GuardCase.repoRoot().appendingPathComponent("training/akouo_train/config.py")
        let src = try String(contentsOf: configURL, encoding: .utf8)

        func extractStrings(after name: String) -> [String] {
            guard let startRange = src.range(of: name) else { return [] }
            let tail = src[startRange.upperBound...]
            guard let openIdx = tail.firstIndex(where: { $0 == "{" || $0 == "(" }),
                  let closeIdx = tail[openIdx...].firstIndex(where: { $0 == "}" || $0 == ")" }) else { return [] }
            let block = String(tail[openIdx...closeIdx])
            let regex = try! NSRegularExpression(pattern: #""([^"]+)""#)
            let ns = block as NSString
            return regex.matches(in: block, range: NSRange(location: 0, length: ns.length))
                .map { ns.substring(with: $0.range(at: 1)) }
        }

        #expect(Set(extractStrings(after: "FILLERS")) == Guard.fillers)
        #expect(extractStrings(after: "CORRECTION_CUES") == Guard.correctionCues)
        #expect(Set(extractStrings(after: "LIST_CUE_WORDS")) == Guard.listCueWords)
    }
}
