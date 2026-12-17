import Foundation
import Testing
@testable import AkouoCore

@Suite("CleanupModelStoreTests")
struct CleanupModelStoreTests {
    private let dummyRemote = URL(string: "https://example.invalid/models")!

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("akouo-store-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func installedNilWhenEmpty() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(CleanupModelStore(directory: dir, remoteBase: dummyRemote).installed() == nil)
    }

    @Test func installedNilWhenChecksumBad() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let manifest = ModelManifest(
            version: "v1",
            promptVersion: "p1",
            sha256: "deadbeef",
            quant: "Q8_0",
            baseModel: "Qwen/Qwen3-0.6B"
        )
        let modelURL = dir.appendingPathComponent(CleanupModelStore.modelFilename(for: manifest))
        try Data("fake gguf payload".utf8).write(to: modelURL)
        try JSONEncoder().encode(manifest).write(to: dir.appendingPathComponent("manifest.json"))

        #expect(CleanupModelStore(directory: dir, remoteBase: dummyRemote).installed() == nil)
    }

    @Test func installedReturnsValidModel() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let modelURL = dir.appendingPathComponent("akouo-cleanup-v1-Q8_0.gguf")
        try Data("valid gguf payload".utf8).write(to: modelURL)
        let sha = try ModelManifest.sha256Hex(of: modelURL)
        let manifest = ModelManifest(
            version: "v1",
            promptVersion: "p1",
            sha256: sha,
            quant: "Q8_0",
            baseModel: "Qwen/Qwen3-0.6B"
        )
        try JSONEncoder().encode(manifest).write(to: dir.appendingPathComponent("manifest.json"))

        let installed = CleanupModelStore(directory: dir, remoteBase: dummyRemote).installed()
        #expect(installed != nil)
        #expect(installed?.0 == modelURL)
        #expect(installed?.1 == manifest)
    }
}
