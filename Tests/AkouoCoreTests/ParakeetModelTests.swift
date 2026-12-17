import CryptoKit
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

/// Skipped until the owner has run scripts/mirror-models.sh (which creates Resources/models.json).
@Test(.tags(.model)) func modelFilesMatchManifest() async throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let manifestURL = root.appendingPathComponent("Resources/models.json")
    guard FileManager.default.fileExists(atPath: manifestURL.path) else { return }
    let manifest = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: manifestURL))
    _ = try await ParakeetTranscriber.load { _ in }
    let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("FluidAudio/Models/parakeet-tdt-0.6b-v2")
    for (rel, sha) in manifest {
        let data = try Data(contentsOf: dir.appendingPathComponent(rel))
        #expect(SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == sha, "\(rel)")
    }
}
