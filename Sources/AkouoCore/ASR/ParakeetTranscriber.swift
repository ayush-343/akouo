import FluidAudio
import Foundation

public enum ASRModelChoice: String, CaseIterable, Codable, Sendable {
    /// NVIDIA Parakeet TDT 0.6B v2 — English-only, fastest and highest English accuracy.
    case parakeetV2
    /// NVIDIA Parakeet TDT 0.6B v3 — Multilingual (25 European languages).
    case parakeetV3

    public var displayName: String {
        switch self {
        case .parakeetV2: "English (Parakeet v2)"
        case .parakeetV3: "Multilingual — 25 languages (Parakeet v3)"
        }
    }

    internal var fluidVersion: AsrModelVersion {
        switch self {
        case .parakeetV2: .v2
        case .parakeetV3: .v3
        }
    }
}

public actor ParakeetTranscriber: Transcriber {
    private let manager: AsrManager
    public let choice: ASRModelChoice

    private init(manager: AsrManager, choice: ASRModelChoice) {
        self.manager = manager
        self.choice = choice
    }

    /// `downloadAndLoad` has no progress callback in this FluidAudio version: reports 0 then 1.
    public static func load(
        choice: ASRModelChoice = .parakeetV2,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> ParakeetTranscriber {
        progress(0)
        let models = try await AsrModels.downloadAndLoad(version: choice.fluidVersion)
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        progress(1)
        return ParakeetTranscriber(manager: manager, choice: choice)
    }

    public func warmUp() async {
        _ = try? await transcribe([Float](repeating: 0, count: 16_000))
    }

    public func transcribe(_ samples: [Float]) async throws -> String {
        var state = TdtDecoderState.make(decoderLayers: await manager.decoderLayerCount)
        let result = try await manager.transcribe(samples, decoderState: &state)
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
