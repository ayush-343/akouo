import SwiftUI

struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "mic.fill").font(.system(size: 36))
            Text("Akouo").font(.title.bold())
            Text("Version \(version)").foregroundStyle(.secondary)
            Text("Released under the MIT License.")
            Divider()
            Text("Speech recognition: Parakeet TDT 0.6B v2 by NVIDIA, licensed CC-BY-4.0.")
                .multilineTextAlignment(.center)
            Link("huggingface.co/nvidia/parakeet-tdt-0.6b-v2",
                 destination: URL(string: "https://huggingface.co/nvidia/parakeet-tdt-0.6b-v2")!)
            Text("Runs on-device with FluidAudio.")
            Link("github.com/FluidInference/FluidAudio",
                 destination: URL(string: "https://github.com/FluidInference/FluidAudio")!)
        }
        .padding(24)
        .frame(width: 380, height: 330)
    }
}
