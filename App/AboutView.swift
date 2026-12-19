import SwiftUI

struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2.0"
    }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 10) {
                AkouoAppGlyph(size: 54)
                VStack(spacing: 4) {
                    Text("Akouo")
                        .font(.system(size: 22, weight: .bold))
                    HStack(spacing: 8) {
                        Text("Version \(version)")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text("MIT License")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                StatusPill(text: "100% On-Device · Open Weights", tone: .ready)
            }
            .padding(.top, 4)

            SectionCard(title: "Open-Weight Engines & Licenses") {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("Speech Recognition")
                                .font(.system(size: 12.5, weight: .semibold))
                            Spacer()
                            Text("CC-BY-4.0")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Text("NVIDIA Parakeet TDT 0.6B v2 & v3 running natively on Apple Silicon via FluidAudio.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 12) {
                            Link("Parakeet on Hugging Face", destination: URL(string: "https://huggingface.co/nvidia/parakeet-tdt-0.6b-v2")!)
                                .font(.system(size: 11.5))
                            Link("FluidAudio", destination: URL(string: "https://github.com/FluidInference/FluidAudio")!)
                                .font(.system(size: 11.5))
                        }
                        .padding(.top, 2)
                    }
                    .padding(14)

                    CardDivider()

                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("Smart Formatting")
                                .font(.system(size: 12.5, weight: .semibold))
                            Spacer()
                            Text("Apache-2.0")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Text("Fine-tuned Qwen3-1.7B Pro & Qwen3-0.6B Fast by Alibaba Cloud, running locally on llama.cpp Metal.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 12) {
                            Link("Open Weights", destination: URL(string: "https://huggingface.co/JustCoding343/akouo-cleanup")!)
                                .font(.system(size: 11.5))
                            Link("Qwen3", destination: URL(string: "https://huggingface.co/Qwen/Qwen3-0.6B")!)
                                .font(.system(size: 11.5))
                        }
                        .padding(.top, 2)
                    }
                    .padding(14)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(24)
        .background(AkouoTheme.windowBackground)
        .frame(width: 420, height: 430)
    }
}
