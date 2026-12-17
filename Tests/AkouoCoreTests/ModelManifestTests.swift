import CryptoKit
import Foundation
import Testing
@testable import AkouoCore

@Suite("ModelManifestTests")
struct ModelManifestTests {
    @Test func manifestRejectsWrongPromptVersion() throws {
        let tmpFile = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("hello".utf8).write(to: tmpFile)
        defer { try? FileManager.default.removeItem(at: tmpFile) }

        let sha = try ModelManifest.sha256Hex(of: tmpFile)
        let m = ModelManifest(version: "v1", promptVersion: "p0", sha256: sha, quant: "Q8_0", baseModel: "Qwen/Qwen3-0.6B")
        #expect(throws: ManifestError.promptVersionMismatch) {
            try m.validate(modelFile: tmpFile)
        }
    }

    @Test func manifestRejectsBadChecksum() throws {
        let tmpFile = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("hello".utf8).write(to: tmpFile)
        defer { try? FileManager.default.removeItem(at: tmpFile) }

        let m = ModelManifest(version: "v1", promptVersion: "p1", sha256: "0000000000000000", quant: "Q8_0", baseModel: "Qwen/Qwen3-0.6B")
        #expect(throws: ManifestError.checksumMismatch) {
            try m.validate(modelFile: tmpFile)
        }
    }

    @Test func manifestAcceptsValidModel() throws {
        let tmpFile = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("valid model bytes".utf8).write(to: tmpFile)
        defer { try? FileManager.default.removeItem(at: tmpFile) }

        let sha = try ModelManifest.sha256Hex(of: tmpFile)
        let m = ModelManifest(version: "v1", promptVersion: "p1", sha256: sha, quant: "Q8_0", baseModel: "Qwen/Qwen3-0.6B")
        try m.validate(modelFile: tmpFile)
    }

    @Test func loadsJSONManifest() throws {
        let tmpJSON = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        let json = """
        {"version":"v1","prompt_version":"p1","sha256":"abc123","quant":"Q8_0","base_model":"Qwen/Qwen3-0.6B"}
        """
        try Data(json.utf8).write(to: tmpJSON)
        defer { try? FileManager.default.removeItem(at: tmpJSON) }

        let m = try ModelManifest.load(from: tmpJSON)
        #expect(m.version == "v1")
        #expect(m.promptVersion == "p1")
        #expect(m.sha256 == "abc123")
        #expect(m.quant == "Q8_0")
        #expect(m.baseModel == "Qwen/Qwen3-0.6B")
    }
}
