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

            AppsSettingsTab(controller: controller)
                .tabItem { Label("Apps", systemImage: "app.badge") }
        }
        .padding(.top, 8)
        .frame(width: 520, height: 540)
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
            VStack(alignment: .leading, spacing: 4) {
                Picker("Voice edit key", selection: $controller.settings.voiceEditTrigger) {
                    Text("Off").tag(TriggerKey?.none)
                    ForEach(TriggerKey.allCases.filter { $0 != controller.settings.trigger }, id: \.self) {
                        Text($0.displayName).tag(TriggerKey?.some($0))
                    }
                }
                Text("Highlight text, hold this key, and speak a command (e.g. \"make this shorter\" or \"turn into bullet points\").")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Picker("Microphone", selection: $controller.settings.micDeviceUID) {
                Text("System default").tag(String?.none)
                ForEach(mics, id: \.uniqueID) { Text($0.localizedName).tag(String?.some($0.uniqueID)) }
            }
            VStack(alignment: .leading, spacing: 4) {
                Picker("Speech model", selection: $controller.settings.asrModel) {
                    ForEach(ASRModelChoice.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                asrModelStatusRow
            }
            Toggle("Launch at login", isOn: $controller.settings.launchAtLogin)
            Toggle("Live streaming preview", isOn: $controller.settings.livePreviewEnabled)
            VStack(alignment: .leading, spacing: 4) {
                Toggle("App-aware formatting", isOn: $controller.settings.appAwareFormatting)
                Text("Adapts trailing punctuation for chat apps (Slack, Messages) and terminals/IDEs.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Toggle("Smart formatting & filler removal", isOn: $controller.settings.cleanupEnabled)
            Picker("Formatting model", selection: $controller.settings.cleanupModelTier) {
                ForEach(CleanupModelTier.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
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
    private var asrModelStatusRow: some View {
        switch controller.modelState {
        case .loading:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Downloading / loading \(controller.settings.asrModel.displayName)…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .failed(let message):
            HStack(spacing: 8) {
                Text("Model load failed: \(message)")
                    .font(.footnote)
                    .foregroundStyle(.red)
                Button("Retry") { controller.scheduleModelLoad() }
                    .controlSize(.small)
            }
        case .ready:
            if controller.settings.asrModel == .parakeetV3 {
                Text("Multilingual active. Smart formatting is trained on English; works best for English dictation.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var smartFormattingRow: some View {
        switch controller.cleanupModelState {
        case .notInstalled:
            let sizeLabel = controller.settings.cleanupModelTier == .pro ? "≈ 1.1 GB" : "≈ 0.6 GB"
            VStack(alignment: .leading, spacing: 4) {
                Button("Download smart formatting (\(sizeLabel))") {
                    Task { await controller.downloadCleanupModel() }
                }
                Text("Adds quotes, lists, self-corrections, app-aware tone polish, and AI voice editing on-device.")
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

private struct AppsSettingsTab: View {
    @ObservedObject var controller: AppController
    @State private var bundleID = ""
    @State private var style: AppFormattingStyle = .chat

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Akouo detects both native apps and browser tabs (Gmail, Slack, WhatsApp, GitHub) to adapt your tone and formatting automatically.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            GroupBox("Style by App Category") {
                VStack(spacing: 8) {
                    ForEach(AppCategory.allCases, id: \.self) { category in
                        HStack(spacing: 10) {
                            Text(category.displayName)
                                .frame(width: 132, alignment: .leading)
                            Picker("", selection: bindingForStyle(category)) {
                                ForEach(ToneStyle.allCases, id: \.self) { tone in
                                    Text(tone.displayName).tag(tone)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 120)
                            Spacer()
                            Toggle("AI Polish", isOn: bindingForAIPolish(category))
                                .toggleStyle(.checkbox)
                                .font(.caption)
                                .disabled(category == .code || category == .docs)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Divider()

            Text("Custom Per-App Overrides (optional)")
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                TextField("Bundle ID (e.g. com.apple.mail)", text: $bundleID)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addOverride)
                Picker("", selection: $style) {
                    Text("Natural").tag(AppFormattingStyle.natural)
                    Text("Chat").tag(AppFormattingStyle.chat)
                    Text("Code").tag(AppFormattingStyle.code)
                }
                .labelsHidden()
                .frame(width: 96)
                Button("Add", action: addOverride)
                    .disabled(bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            let overrides = controller.settings.appStyleOverrides.sorted { $0.key < $1.key }
            if !overrides.isEmpty {
                List {
                    ForEach(overrides, id: \.key) { id, appStyle in
                        HStack {
                            Text(id)
                                .font(.system(.body, design: .monospaced))
                            Spacer()
                            Text(appStyle.rawValue.capitalized)
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(.secondary.opacity(0.15)))
                            Button {
                                controller.settings.appStyleOverrides.removeValue(forKey: id)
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
            Spacer(minLength: 0)
        }
        .padding(16)
    }

    private func bindingForStyle(_ category: AppCategory) -> Binding<ToneStyle> {
        Binding(
            get: { controller.settings.categoryStyles[category] ?? category.defaultToneStyle },
            set: { controller.settings.categoryStyles[category] = $0 }
        )
    }

    private func bindingForAIPolish(_ category: AppCategory) -> Binding<Bool> {
        Binding(
            get: { controller.settings.categoryAIPolish[category] ?? false },
            set: { controller.settings.categoryAIPolish[category] = $0 }
        )
    }

    private func addOverride() {
        let clean = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        controller.settings.appStyleOverrides[clean] = style
        bundleID = ""
    }
}
