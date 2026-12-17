public protocol Transcriber: Sendable { func transcribe(_ samples: [Float]) async throws -> String }
