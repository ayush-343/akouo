import SwiftUI
import AVFoundation
import AkouoCore

// MARK: - Unified Main Window

struct MainWindowView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 196, ideal: 214, max: 240)
        } detail: {
            detailContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AkouoTheme.windowBackground)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 760, idealWidth: 920, minHeight: 540, idealHeight: 640)
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                AkouoAppGlyph(size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Akouo")
                        .font(.system(size: 14, weight: .semibold))
                    Text("On-Device Dictation")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)

            List(WorkspaceSection.allCases, selection: $controller.selectedSection) { section in
                HStack(spacing: 9) {
                    Image(systemName: section.systemImage)
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 18)
                    Text(section.title)
                        .font(.system(size: 13))
                    Spacer()
                    if let badge = sidebarBadge(for: section) {
                        Text(badge)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 3)
                .tag(section)
            }
            .listStyle(.sidebar)

            Divider()
                .opacity(0.5)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(AkouoTheme.readyGreen)
                    Text("100% On-Device")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                }
                Text("No cloud. History lives only in RAM.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    controller.showAbout()
                } label: {
                    Text("About Akouo")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
            .padding(14)
        }
    }

    private func sidebarBadge(for section: WorkspaceSection) -> String? {
        switch section {
        case .home:
            controller.history.isEmpty ? nil : "\(controller.history.items.count)"
        case .dictionary:
            controller.settings.vocabulary.isEmpty ? nil : "\(controller.settings.vocabulary.count)"
        case .models:
            controller.modelState == .ready ? nil : "…"
        default:
            nil
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch controller.selectedSection {
        case .home:
            HomeWorkspaceView(controller: controller)
        case .dictionary:
            DictionaryWorkspaceView(controller: controller)
        case .appStyles:
            AppStylesWorkspaceView(controller: controller)
        case .models:
            ModelsWorkspaceView(controller: controller)
        case .settings:
            GeneralSettingsWorkspaceView(controller: controller)
        }
    }
}

/// Backward-compatible alias if any caller still references `SettingsView`.
typealias SettingsView = MainWindowView

// MARK: - 1. Home Workspace

private struct HomeWorkspaceView: View {
    @ObservedObject var controller: AppController
    @State private var searchQuery = ""
    @State private var scratchpadText = ""

    private var filteredItems: [DictationHistoryItem] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return controller.history.items }
        return controller.history.items.filter { $0.text.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerRow

                if controller.permissions.needsOnboarding {
                    permissionsBanner
                }

                statusAndQuickControlsCard

                recentDictationsSection

                tryDictationCard
            }
            .padding(24)
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Home")
                    .font(.system(size: 22, weight: .semibold))
                Text("Hold \(controller.settings.trigger.displayName) anywhere to dictate straight at your cursor.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            statusPill
        }
    }

    private var statusPill: some View {
        Group {
            if controller.modelState == .loading {
                StatusPill(text: "Loading speech model…", tone: .working, showSpinner: true)
            } else if case .failed = controller.modelState {
                StatusPill(text: "Model failed to load", tone: .error)
            } else if !controller.tapActive {
                StatusPill(text: "Accessibility needed", tone: .warning)
            } else {
                switch controller.phase {
                case .recording(let handsFree):
                    StatusPill(text: handsFree ? "Listening (hands-free)…" : "Listening…", tone: .active)
                case .processing:
                    StatusPill(text: controller.isVoiceEditing ? "Editing…" : "Transcribing…", tone: .working, showSpinner: true)
                default:
                    HStack(spacing: 8) {
                        StatusPill(text: "Ready", tone: .ready)
                        KeycapBadge(label: controller.settings.trigger.keycapLabel)
                    }
                }
            }
        }
    }

    private var permissionsBanner: some View {
        HStack(spacing: 12) {
            IconBadge(systemImage: "exclamationmark.shield.fill", tint: AkouoTheme.warningAmber, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("Permissions required to dictate")
                    .font(.system(size: 13, weight: .semibold))
                Text("Akouo needs Microphone and Accessibility access to hear your hotkey and paste text.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Complete Setup") {
                controller.showOnboarding()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: AkouoTheme.cardRadius, style: .continuous)
                .fill(AkouoTheme.warningAmber.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AkouoTheme.cardRadius, style: .continuous)
                .strokeBorder(AkouoTheme.warningAmber.opacity(0.3), lineWidth: 1)
        )
    }

    private var statusAndQuickControlsCard: some View {
        SectionCard(
            title: "Status & Quick Controls",
            subtitle: "Active on-device pipeline and everyday toggles"
        ) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    IconBadge(systemImage: "waveform.circle.fill", tint: .accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Speech Recognition")
                            .font(.system(size: 13, weight: .medium))
                        Text(controller.settings.asrModel.shortTitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    asrStatusLabel
                    Button("Manage") {
                        controller.selectedSection = .models
                    }
                    .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                CardDivider()

                HStack(spacing: 12) {
                    IconBadge(systemImage: "sparkles", tint: .indigo)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Smart Formatting")
                            .font(.system(size: 13, weight: .medium))
                        Text(cleanupStatusSummary)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if case .notInstalled = controller.cleanupModelState {
                        Button("Download (\(controller.settings.cleanupModelTier.sizeText))") {
                            Task { await controller.downloadCleanupModel() }
                        }
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                    } else {
                        Toggle("", isOn: $controller.settings.cleanupEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                CardDivider()

                HStack(spacing: 12) {
                    IconBadge(systemImage: "text.bubble.fill", tint: .teal)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Live Streaming Preview")
                            .font(.system(size: 13, weight: .medium))
                        Text("Show words above the floating indicator as you speak")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: $controller.settings.livePreviewEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                CardDivider()

                HStack(spacing: 12) {
                    IconBadge(systemImage: "app.badge.checkmark.fill", tint: .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("App-Aware Formatting")
                            .font(.system(size: 13, weight: .medium))
                        Text("Adapt tone for Mail, Slack, Messages, terminals, and browser tabs")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: $controller.settings.appAwareFormatting)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                CardDivider()

                HStack(spacing: 16) {
                    HStack(spacing: 6) {
                        Text("Dictate")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        KeycapBadge(label: controller.settings.trigger.keycapLabel)
                    }
                    HStack(spacing: 6) {
                        Text("Hands-Free")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        KeycapBadge(label: "2× \(controller.settings.trigger.keycapLabel)")
                    }
                    if controller.settings.voiceEditBetaEnabled, let voiceEdit = controller.settings.voiceEditTrigger {
                        HStack(spacing: 6) {
                            Text("Voice Edit")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Text("BETA")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(AkouoTheme.warningAmber)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(AkouoTheme.warningAmber.opacity(0.14)))
                            KeycapBadge(label: voiceEdit.keycapLabel)
                        }
                    }
                    Spacer()
                    Button("Change Keys…") {
                        controller.selectedSection = .settings
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(AkouoTheme.subtleFill)
            }
        }
    }

    @ViewBuilder
    private var asrStatusLabel: some View {
        switch controller.modelState {
        case .loading:
            HStack(spacing: 5) {
                ProgressView().controlSize(.mini)
                Text("Loading…")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        case .ready:
            Text("Ready")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(AkouoTheme.readyGreen)
        case .failed:
            Text("Failed")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(AkouoTheme.errorRed)
        }
    }

    private var cleanupStatusSummary: String {
        switch controller.cleanupModelState {
        case .notInstalled:
            "Optional local LLM (\(controller.settings.cleanupModelTier.shortTitle)) not downloaded"
        case .downloading(let progress):
            "Downloading \(controller.settings.cleanupModelTier.shortTitle)… \(Int(progress * 100))%"
        case .loading:
            "Loading \(controller.settings.cleanupModelTier.shortTitle)…"
        case .ready(let manifest):
            "\(controller.settings.cleanupModelTier.shortTitle) · \(manifest.version) (\(manifest.quant))"
        case .failed(let msg):
            "Unavailable: \(msg)"
        }
    }

    private var recentDictationsSection: some View {
        SectionCard(
            title: "Recent Dictations",
            subtitle: "Kept strictly in memory — cleared automatically when Akouo quits",
            trailing: {
                if !controller.history.isEmpty {
                    HStack(spacing: 10) {
                        if controller.history.items.count >= 3 {
                            TextField("Filter…", text: $searchQuery)
                                .textFieldStyle(.roundedBorder)
                                .controlSize(.small)
                                .frame(width: 150)
                        }
                        Button("Clear", role: .destructive) {
                            controller.clearHistory()
                            searchQuery = ""
                        }
                        .controlSize(.small)
                        .buttonStyle(.borderless)
                    }
                }
            }
        ) {
            if controller.history.isEmpty {
                EmptyStateView(
                    systemImage: "mic.badge.plus",
                    title: "No dictations in this session yet",
                    message: "Hold \(controller.settings.trigger.displayName) anywhere on your Mac and speak. Your recent dictations will appear here for one-click copying."
                )
            } else if filteredItems.isEmpty {
                EmptyStateView(
                    systemImage: "magnifyingglass",
                    title: "No matching dictations",
                    message: "Try a different search term or clear the filter."
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(filteredItems.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { CardDivider() }
                        HStack(alignment: .top, spacing: 14) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.text)
                                    .font(.system(size: 13))
                                    .foregroundStyle(.primary)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 8) {
                                    Text(item.timestamp.formatted(date: .omitted, time: .shortened))
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                    Text("·")
                                        .foregroundStyle(.tertiary)
                                    Text("\(wordCount(item.text)) words")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 10)
                            CopyConfirmationButton {
                                controller.copyHistoryItem(item)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }
            }
        }
    }

    private var tryDictationCard: some View {
        SectionCard(
            title: "Quick Sandbox",
            subtitle: "Click inside the box, hold \(controller.settings.trigger.displayName), and test dictation right here"
        ) {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Hold \(controller.settings.trigger.displayName) and speak to test…", text: $scratchpadText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .lineLimit(2...5)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(AkouoTheme.subtleFill)
                    )
                if !scratchpadText.isEmpty {
                    HStack {
                        Spacer()
                        Button("Clear") { scratchpadText = "" }
                            .controlSize(.small)
                            .buttonStyle(.borderless)
                        CopyConfirmationButton(action: {
                            let pb = NSPasteboard.general
                            pb.clearContents()
                            pb.setString(scratchpadText, forType: .string)
                        }, compact: true)
                    }
                }
            }
            .padding(14)
        }
    }

    private func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }
}

// MARK: - 2. Dictionary Workspace

private struct DictionaryWorkspaceView: View {
    @ObservedObject var controller: AppController
    @State private var spoken = ""
    @State private var replacement = ""
    @State private var filter = ""

    private var filteredEntries: [VocabularyEntry] {
        let q = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return controller.settings.vocabulary }
        return controller.settings.vocabulary.filter {
            $0.spoken.localizedCaseInsensitiveContains(q) || $0.replacement.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Personal Dictionary")
                        .font(.system(size: 22, weight: .semibold))
                    Text("Add names, acronyms, or technical terms so Akouo always spells and capitalizes them the way you want.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                SectionCard(
                    title: "Add Custom Term",
                    subtitle: "Leave \"Spoken\" blank to enforce exact capitalization (e.g. SwiftUI, macOS, GGUF)."
                ) {
                    HStack(spacing: 10) {
                        TextField("Spoken (optional, e.g. a kuo)", text: $spoken)
                            .textFieldStyle(.roundedBorder)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        TextField("Replace with (e.g. Akouo)", text: $replacement)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(addEntry)
                        Button("Add Term", action: addEntry)
                            .buttonStyle(.borderedProminent)
                            .disabled(replacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(14)
                }

                SectionCard(
                    title: "Saved Terms (\(controller.settings.vocabulary.count))",
                    trailing: {
                        if controller.settings.vocabulary.count >= 4 {
                            TextField("Search terms…", text: $filter)
                                .textFieldStyle(.roundedBorder)
                                .controlSize(.small)
                                .frame(width: 170)
                        }
                    }
                ) {
                    if controller.settings.vocabulary.isEmpty {
                        EmptyStateView(
                            systemImage: "character.book.closed",
                            title: "No custom terms yet",
                            message: "Add people's names, product names, or technical terms above so they are always transcribed accurately."
                        )
                    } else if filteredEntries.isEmpty {
                        EmptyStateView(
                            systemImage: "magnifyingglass",
                            title: "No matching terms",
                            message: "Try a different search query."
                        )
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(filteredEntries.enumerated()), id: \.element.id) { idx, entry in
                                if idx > 0 { CardDivider() }
                                HStack(spacing: 10) {
                                    let cleanSpoken = entry.spoken.trimmingCharacters(in: .whitespacesAndNewlines)
                                    if !cleanSpoken.isEmpty {
                                        Text(cleanSpoken)
                                            .font(.system(size: 13))
                                            .foregroundStyle(.secondary)
                                        Image(systemName: "arrow.right")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(.tertiary)
                                    } else {
                                        Text("Exact case")
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(AkouoTheme.subtleFill))
                                    }
                                    Text(entry.replacement)
                                        .font(.system(size: 13, weight: .semibold))
                                    Spacer()
                                    Button {
                                        controller.settings.vocabulary.removeAll { $0.id == entry.id }
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12))
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.borderless)
                                    .help("Remove term")
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 11)
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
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

// MARK: - 3. App Styles Workspace

private struct AppStylesWorkspaceView: View {
    @ObservedObject var controller: AppController
    @State private var bundleID = ""
    @State private var style: AppFormattingStyle = .chat

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("App Styles")
                        .font(.system(size: 22, weight: .semibold))
                    Text("Akouo detects both native macOS apps and active browser tabs (Gmail, Slack, WhatsApp, GitHub) to adapt tone automatically.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                SectionCard {
                    HStack(spacing: 12) {
                        IconBadge(systemImage: "wand.and.stars", tint: .accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enable App-Aware Formatting")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Automatically switch punctuation, casing, and optional AI tone polish per app.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: $controller.settings.appAwareFormatting)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                }

                SectionCard(
                    title: "Style by App Category",
                    subtitle: "Choose the tone and whether local AI Polish runs for each category"
                ) {
                    VStack(spacing: 0) {
                        ForEach(Array(AppCategory.allCases.enumerated()), id: \.element) { idx, category in
                            if idx > 0 { CardDivider() }
                            HStack(spacing: 12) {
                                IconBadge(systemImage: category.systemImage, tint: category.tintColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(category.displayName)
                                        .font(.system(size: 13, weight: .medium))
                                    Text(category.examplesText)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Picker("", selection: bindingForStyle(category)) {
                                    ForEach(ToneStyle.allCases, id: \.self) { tone in
                                        Text(tone.displayName).tag(tone)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 124)

                                Toggle("AI Polish", isOn: bindingForAIPolish(category))
                                    .toggleStyle(.checkbox)
                                    .font(.system(size: 12))
                                    .disabled(category == .code)
                                    .frame(width: 82, alignment: .leading)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                        }
                    }
                    .opacity(controller.settings.appAwareFormatting ? 1 : 0.55)
                    .disabled(!controller.settings.appAwareFormatting)
                }

                SectionCard(
                    title: "Custom Per-App Overrides",
                    subtitle: "Override the detected category for any specific macOS bundle identifier"
                ) {
                    VStack(spacing: 0) {
                        HStack(spacing: 10) {
                            TextField("Bundle ID (e.g. com.apple.mail)", text: $bundleID)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit(addOverride)
                            Picker("", selection: $style) {
                                Text("Natural").tag(AppFormattingStyle.natural)
                                Text("Chat").tag(AppFormattingStyle.chat)
                                Text("Code").tag(AppFormattingStyle.code)
                            }
                            .labelsHidden()
                            .frame(width: 104)
                            Button("Add", action: addOverride)
                                .buttonStyle(.borderedProminent)
                                .disabled(bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        .padding(14)

                        let overrides = controller.settings.appStyleOverrides.sorted { $0.key < $1.key }
                        if !overrides.isEmpty {
                            ForEach(overrides, id: \.key) { id, appStyle in
                                CardDivider()
                                HStack {
                                    Text(id)
                                        .font(.system(size: 12.5, design: .monospaced))
                                    Spacer()
                                    Text(appStyle.rawValue.capitalized)
                                        .font(.system(size: 11, weight: .medium))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(AkouoTheme.subtleFill))
                                    Button {
                                        controller.settings.appStyleOverrides.removeValue(forKey: id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12))
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.borderless)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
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

// MARK: - 4. On-Device Models Workspace

private struct ModelsWorkspaceView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("On-Device Models")
                        .font(.system(size: 22, weight: .semibold))
                    Text("Every model is open-weight, SHA-256 verified, and runs 100% locally on Apple Silicon.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                SectionCard(
                    title: "Speech Recognition (ASR)",
                    subtitle: "CoreML via FluidAudio · Automatically downloaded on first selection"
                ) {
                    VStack(spacing: 0) {
                        ForEach(Array(ASRModelChoice.allCases.enumerated()), id: \.element) { idx, choice in
                            if idx > 0 { CardDivider() }
                            let isSelected = controller.settings.asrModel == choice
                            Button {
                                controller.settings.asrModel = choice
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 16))
                                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 8) {
                                            Text(choice.shortTitle)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.primary)
                                            Text(choice.badgeText)
                                                .font(.system(size: 10.5, weight: .medium))
                                                .foregroundStyle(.secondary)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(Capsule().fill(AkouoTheme.subtleFill))
                                        }
                                        Text(choice.subtitleText)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if isSelected {
                                        asrSelectedBadge
                                    }
                                }
                                .contentShape(Rectangle())
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                            }
                            .buttonStyle(.plain)
                        }

                        if case .failed(let message) = controller.modelState {
                            CardDivider()
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(AkouoTheme.errorRed)
                                Text("Model load failed: \(message)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(AkouoTheme.errorRed)
                                Spacer()
                                Button("Retry") { controller.scheduleModelLoad() }
                                    .controlSize(.small)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                        } else if controller.modelState == .ready && controller.settings.asrModel == .parakeetV3 {
                            CardDivider()
                            HStack(spacing: 8) {
                                Image(systemName: "info.circle")
                                    .foregroundStyle(.secondary)
                                Text("Multilingual ASR is active. Smart formatting is trained primarily on English and works best for English dictation.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(AkouoTheme.subtleFill)
                        }
                    }
                }

                SectionCard(
                    title: "Smart Formatting (Local LLM)",
                    subtitle: "Fine-tuned Qwen3 GGUF running on llama.cpp Metal with deterministic Safety Guard"
                ) {
                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            IconBadge(systemImage: "sparkles", tint: .indigo)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Smart Formatting & Filler Removal")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("Cleans filler words, formats lists & quotes, and applies self-corrections on-device.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: $controller.settings.cleanupEnabled)
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)

                        ForEach(CleanupModelTier.allCases, id: \.self) { tier in
                            CardDivider()
                            let isSelected = controller.settings.cleanupModelTier == tier
                            Button {
                                controller.settings.cleanupModelTier = tier
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 16))
                                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 8) {
                                            Text(tier.shortTitle)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.primary)
                                            if tier == .pro {
                                                Text("Recommended")
                                                    .font(.system(size: 10.5, weight: .semibold))
                                                    .foregroundStyle(Color.accentColor)
                                                    .padding(.horizontal, 7)
                                                    .padding(.vertical, 2)
                                                    .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                                            }
                                        }
                                        Text(tier.subtitleText)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(tier.sizeText)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                            }
                            .buttonStyle(.plain)
                        }

                        CardDivider()
                        cleanupActionFooter
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                            .background(AkouoTheme.subtleFill)
                    }
                }
            }
            .padding(24)
        }
    }

    @ViewBuilder
    private var asrSelectedBadge: some View {
        switch controller.modelState {
        case .loading:
            StatusPill(text: "Loading…", tone: .working, showSpinner: true)
        case .ready:
            StatusPill(text: "Active", tone: .ready)
        case .failed:
            StatusPill(text: "Error", tone: .error)
        }
    }

    @ViewBuilder
    private var cleanupActionFooter: some View {
        switch controller.cleanupModelState {
        case .notInstalled:
            HStack {
                Text("\(controller.settings.cleanupModelTier.shortTitle) is not installed yet.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Download (\(controller.settings.cleanupModelTier.sizeText))") {
                    Task { await controller.downloadCleanupModel() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
        case .downloading(let progress):
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Downloading \(controller.settings.cleanupModelTier.shortTitle)…")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text("\(Int(progress * 100))%")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: progress)
            }
        case .loading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading \(controller.settings.cleanupModelTier.shortTitle) into Metal…")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
            }
        case .ready(let manifest):
            HStack {
                StatusPill(text: "Ready · \(manifest.version) (\(manifest.quant))", tone: .ready)
                Spacer()
                Button("Remove Model", role: .destructive) {
                    Task { await controller.removeCleanupModel() }
                }
                .controlSize(.small)
            }
        case .failed(let message):
            HStack(spacing: 10) {
                Text("Download / load failed: \(message)")
                    .font(.system(size: 12))
                    .foregroundStyle(AkouoTheme.errorRed)
                    .lineLimit(2)
                Spacer()
                Button("Retry Download") {
                    Task { await controller.downloadCleanupModel() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
    }
}

// MARK: - 5. General Settings Workspace

private struct GeneralSettingsWorkspaceView: View {
    @ObservedObject var controller: AppController
    private let mics = AVCaptureDevice.DiscoverySession(
        deviceTypes: [.microphone, .external],
        mediaType: .audio,
        position: .unspecified
    ).devices

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Settings")
                        .font(.system(size: 22, weight: .semibold))
                    Text("Configure hotkeys, microphone input, haptics, and local audio privacy.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                SectionCard(title: "Hotkeys & Audio Input") {
                    VStack(spacing: 0) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Dictation key")
                                    .font(.system(size: 13, weight: .medium))
                                Text("Hold to dictate, or double-tap for hands-free mode.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Picker("", selection: $controller.settings.trigger) {
                                ForEach(TriggerKey.allCases, id: \.self) { Text($0.displayName).tag($0) }
                            }
                            .labelsHidden()
                            .frame(width: 170)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)

                        CardDivider()

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Microphone")
                                    .font(.system(size: 13, weight: .medium))
                                Text("Select a dedicated input or follow macOS default.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Picker("", selection: $controller.settings.micDeviceUID) {
                                Text("System default").tag(String?.none)
                                ForEach(mics, id: \.uniqueID) { Text($0.localizedName).tag(String?.some($0.uniqueID)) }
                            }
                            .labelsHidden()
                            .frame(width: 210)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }

                SectionCard(title: "Behavior & Feedback") {
                    VStack(spacing: 0) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Launch at login")
                                    .font(.system(size: 13, weight: .medium))
                                Text("Start Akouo automatically in the menu bar when you sign in.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: $controller.settings.launchAtLogin)
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)

                        CardDivider()

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Trackpad haptic feedback")
                                        .font(.system(size: 13, weight: .medium))
                                    Text("Subtle Force Touch feedback when starting, locking, finishing, or cancelling.")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Toggle("", isOn: $controller.settings.hapticFeedbackEnabled)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            if controller.settings.hapticFeedbackEnabled {
                                HStack(spacing: 12) {
                                    Text("Strength")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                    Slider(
                                        value: $controller.settings.hapticIntensity,
                                        in: 0.2...1.0,
                                        step: 0.1,
                                        onEditingChanged: { editing in
                                            if !editing { controller.testHaptic() }
                                        }
                                    )
                                    Text("\(Int((controller.settings.hapticIntensity * 100).rounded()))%")
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 36, alignment: .trailing)
                                    Button("Test") {
                                        controller.testHaptic()
                                    }
                                    .controlSize(.small)
                                }
                                .padding(.top, 2)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }

                SectionCard(
                    title: "Labs (Beta)",
                    subtitle: "Experimental features in active testing — opt in to try them early"
                ) {
                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            IconBadge(systemImage: "flask.fill", tint: AkouoTheme.warningAmber)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 7) {
                                    Text("Voice Edit")
                                        .font(.system(size: 13, weight: .semibold))
                                    Text("BETA")
                                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                        .foregroundStyle(AkouoTheme.warningAmber)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(AkouoTheme.warningAmber.opacity(0.14)))
                                }
                                Text("Highlight text, hold a key, and speak an editing command (e.g. \"turn into a paragraph\", \"bold urgent\", \"numbered list\").")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: $controller.settings.voiceEditBetaEnabled)
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)

                        if controller.settings.voiceEditBetaEnabled {
                            CardDivider()

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Voice Edit key")
                                        .font(.system(size: 13, weight: .medium))
                                    Text("Hold this key while text is selected to speak a command.")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Picker("", selection: $controller.settings.voiceEditTrigger) {
                                    Text("Off").tag(TriggerKey?.none)
                                    ForEach(TriggerKey.allCases.filter { $0 != controller.settings.trigger }, id: \.self) {
                                        Text($0.displayName).tag(TriggerKey?.some($0))
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 170)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)

                            CardDivider()

                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "info.circle")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 1)
                                Text("Structural edits (bullets ↔ paragraph, numbered lists, Markdown bold/italic, case) run deterministically. Open-ended tone & rewrite commands are experimental while powered by the cleanup-tuned model.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(AkouoTheme.subtleFill)
                        }
                    }
                }

                SectionCard(title: "Privacy & Audio") {
                    VStack(spacing: 0) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Keep audio recordings")
                                    .font(.system(size: 13, weight: .medium))
                                Text("Off by default — audio is discarded immediately after local transcription.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: $controller.settings.keepAudio)
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)

                        CardDivider()

                        HStack {
                            Button("Open Recordings Folder") {
                                try? FileManager.default.createDirectory(at: WAVWriter.recordingsFolder, withIntermediateDirectories: true)
                                NSWorkspace.shared.open(WAVWriter.recordingsFolder)
                            }
                            .controlSize(.regular)

                            Spacer()

                            Button("Permissions & Setup…") {
                                controller.showOnboarding()
                            }
                            .controlSize(.regular)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }
            }
            .padding(24)
        }
    }
}
