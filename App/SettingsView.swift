import SwiftUI
import AVFoundation
import AkouoCore

struct SettingsView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        TabView {
            GeneralSettingsTab(controller: controller)
                .tabItem { Label("General", systemImage: "gearshape") }

            DictionarySettingsTab(controller: controller)
                .tabItem { Label("Dictionary", systemImage: "character.book.closed") }
        }
        .padding(.top, 8)
        .frame(width: 460, height: 470)
    }
}

private struct GeneralSettingsTab: View {
    @ObservedObject var controller: AppController
    private let mics = AVCaptureDevice.DiscoverySession(
        deviceTypes: [.microphone, .external],
        mediaType: .audio,
        position: .unspecified
    ).devices

    var body: some View {
        Form {
            Picker("Dictation key", selection: $controller.settings.trigger) {
                ForEach(TriggerKey.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            Picker("Microphone", selection: $controller.settings.micDeviceUID) {
                Text("System default").tag(String?.none)
                ForEach(mics, id: \.uniqueID) { Text($0.localizedName).tag(String?.some($0.uniqueID)) }
            }
            Picker("Speech model", selection: $controller.settings.asrModel) {
                ForEach(ASRModelChoice.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            Toggle("Launch at login", isOn: $controller.settings.launchAtLogin)
            Toggle("App-aware formatting", isOn: $controller.settings.appAwareFormatting)
            Text("Adapts trailing punctuation for chat apps (Slack, Messages) and terminals/IDEs.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Toggle("Smart formatting & filler removal", isOn: $controller.settings.cleanupEnabled)
            smartFormattingRow
            Toggle("Keep audio recordings", isOn: $controller.settings.keepAudio)
            Button("Open recordings folder") {
                try? FileManager.default.createDirectory(at: WAVWriter.recordingsFolder, withIntermediateDirectories: true)
                NSWorkspace.shared.open(WAVWriter.recordingsFolder)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private var smartFormattingRow: some View {
        switch controller.cleanupModelState {
        case .notInstalled:
            VStack(alignment: .leading, spacing: 4) {
                Button("Download smart formatting (≈ 0.6 GB)") {
                    Task { await controller.downloadCleanupModel() }
                }
                Text("Adds quotes, lists, and self-corrections on-device. Filler removal works without it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .downloading(let progress):
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: progress)
                Text("Downloading smart formatting… \(Int(progress * 100))%")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .loading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading smart formatting model…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .ready(let manifest):
            HStack {
                Text("Smart formatting ready (\(manifest.version), \(manifest.quant))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Remove", role: .destructive) {
                    Task { await controller.removeCleanupModel() }
                }
                .controlSize(.small)
            }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 4) {
                Text("Smart formatting unavailable: \(message)")
                    .font(.footnote)
                    .foregroundStyle(.red)
                Button("Download smart formatting (≈ 0.6 GB)") {
                    Task { await controller.downloadCleanupModel() }
                }
            }
        }
    }
}

private struct DictionarySettingsTab: View {
    @ObservedObject var controller: AppController
    @State private var spoken = ""
    @State private var replacement = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add names, acronyms, or technical terms so Akouo always spells and capitalizes them the way you want.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                TextField("Spoken (optional, e.g. a kuo)", text: $spoken)
                    .textFieldStyle(.roundedBorder)
                TextField("Replace with (e.g. Akouo)", text: $replacement)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addEntry)
                Button("Add", action: addEntry)
                    .disabled(replacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if controller.settings.vocabulary.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "character.book.closed")
                        .font(.system(size: 24))
                        .foregroundStyle(.secondary)
                    Text("No custom terms yet")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Leave \"Spoken\" blank to fix capitalization (e.g. SwiftUI, macOS, GGUF).")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(controller.settings.vocabulary) { entry in
                        HStack {
                            if !entry.spoken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(entry.spoken)
                                    .foregroundStyle(.secondary)
                                Image(systemName: "arrow.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            Text(entry.replacement)
                                .fontWeight(.medium)
                            Spacer()
                            Button {
                                controller.settings.vocabulary.removeAll { $0.id == entry.id }
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
            }
        }
        .padding(16)
    }

    private func addEntry() {
        let cleanReplacement = replacement.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanReplacement.isEmpty else { return }
        let cleanSpoken = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        controller.settings.vocabulary.append(
            VocabularyEntry(spoken: cleanSpoken, replacement: cleanReplacement)
        )
        spoken = ""
        replacement = ""
    }
}
