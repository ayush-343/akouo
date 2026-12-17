import FluidAudio
import Foundation

public actor ParakeetTranscriber: Transcriber {
    private let manager: AsrManager

    private init(manager: AsrManager) { self.manager = manager }

    /// `downloadAndLoad` has no progress callback in this FluidAudio version: reports 0 then 1.
    public static func load(progress: @escaping @Sendable (Double) -> Void) async throws -> ParakeetTranscriber {
        progress(0)
        let models = try await AsrModels.downloadAndLoad(version: .v2)
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        progress(1)
        return ParakeetTranscriber(manager: manager)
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
