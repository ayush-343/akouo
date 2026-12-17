import Foundation
import Testing
@testable import AkouoCore

extension Tag { @Tag static var model: Self }

enum Fixtures {
    static func load(_ name: String) throws -> ([Float], String) {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/audio")
        let samples = try WAVReader.read(dir.appendingPathComponent("\(name).wav"))
        let text = try String(contentsOf: dir.appendingPathComponent("\(name).txt"), encoding: .utf8)
        return (samples, text)
    }
}

@Test(.tags(.model)) func transcribesFixture() async throws {
    let t = try await ParakeetTranscriber.load { _ in }
    let (samples, expected) = try Fixtures.load("meeting-moved")
    #expect(WER.rate(reference: expected, hypothesis: try await t.transcribe(samples)) <= 0.10)
}
