import FluidAudio
import Foundation

public enum ModelSource {
    /// Set to the project's own Hugging Face mirror (e.g. "https://huggingface.co") once the
    /// owner has mirrored the model; nil keeps FluidAudio's default (FluidInference).
    /// Note: ModelRegistry.baseURL repoints the host only; a mirror under a different owner
    /// also needs ModelRegistry.repoOverrides (see scripts/mirror-models.sh output).
    public static let mirrorBaseURL: URL? = nil

    public static func apply() {
        if let mirrorBaseURL { ModelRegistry.baseURL = mirrorBaseURL.absoluteString }
    }
}
