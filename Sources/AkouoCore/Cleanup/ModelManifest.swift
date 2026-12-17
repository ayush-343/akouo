import CryptoKit
import Foundation

public enum ManifestError: Error, Equatable, Sendable {
    case promptVersionMismatch
    case checksumMismatch
}

public struct CleanupPrompt: Codable, Equatable, Sendable {
    public let version: String
    public let system: String

    public static let bundled: CleanupPrompt = {
        guard let url = Bundle.module.url(forResource: "prompt", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let prompt = try? JSONDecoder().decode(CleanupPrompt.self, from: data) else {
            return CleanupPrompt(
                version: "p1",
                system: "Format this dictation. Add quotation marks, list layout and self-corrections, and remove filler words where needed; otherwise return it unchanged."
            )
        }
        return prompt
    }()
}

public struct ModelManifest: Codable, Equatable, Sendable {
    public let version: String
    public let promptVersion: String
    public let sha256: String
    public let quant: String
    public let baseModel: String

    enum CodingKeys: String, CodingKey {
        case version
        case promptVersion = "prompt_version"
        case sha256
        case quant
        case baseModel = "base_model"
    }

    public init(version: String, promptVersion: String, sha256: String, quant: String, baseModel: String) {
        self.version = version
        self.promptVersion = promptVersion
        self.sha256 = sha256
        self.quant = quant
        self.baseModel = baseModel
    }

    public static func load(from url: URL) throws -> ModelManifest {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(ModelManifest.self, from: data)
    }

    public func validate(modelFile: URL, expectedPromptVersion: String = CleanupPrompt.bundled.version) throws {
        guard promptVersion == expectedPromptVersion else {
            throw ManifestError.promptVersionMismatch
        }
        let actual = try Self.sha256Hex(of: modelFile)
        guard actual.lowercased() == sha256.lowercased() else {
            throw ManifestError.checksumMismatch
        }
    }

    public static func sha256Hex(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        let chunkSize = 1024 * 1024
        while true {
            let chunk = try handle.read(upToCount: chunkSize)
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
