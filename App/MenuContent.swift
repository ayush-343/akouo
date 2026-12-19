import SwiftUI
import AkouoCore

struct MenuContent: View {
    @ObservedObject var controller: AppController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 12)

            if controller.permissions.needsOnboarding {
                Divider().opacity(0.5)
                Button {
                    dismiss()
                    controller.showOnboarding()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(AkouoTheme.warningAmber)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Permissions Needed")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text("Finish setup to enable dictation")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(AkouoTheme.warningAmber.opacity(0.08))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Divider().opacity(0.5)

            quickTogglesSection
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

            Divider().opacity(0.5)

            recentSection
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

            Divider().opacity(0.5)

            footerActions
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
        }
        .frame(width: 320)
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            AkouoAppGlyph(size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text("Akouo")
                    .font(.system(size: 13.5, weight: .semibold))
                Text(statusSubtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            statusBadge
        }
    }

    private var statusBadge: some View {
        Group {
            if controller.modelState == .loading {
                StatusPill(text: "Loading", tone: .working, showSpinner: true)
            } else if case .failed = controller.modelState {
                StatusPill(text: "Error", tone: .error)
            } else if !controller.tapActive {
                StatusPill(text: "Setup", tone: .warning)
            } else {
                switch controller.phase {
                case .recording(let handsFree):
                    StatusPill(text: handsFree ? "Locked" : "Listening", tone: .active)
                case .processing:
                    StatusPill(text: "Working", tone: .working, showSpinner: true)
                default:
                    KeycapBadge(label: controller.settings.trigger.keycapLabel)
                }
            }
        }
    }

    private var statusSubtitle: String {
        if controller.modelState == .loading { return "Loading \(controller.settings.asrModel.shortTitle)…" }
        if case .failed = controller.modelState { return "Speech model failed to load" }
        if !controller.tapActive { return "Accessibility permission needed" }
        switch controller.phase {
        case .recording(let handsFree):
            return handsFree ? "Listening (hands-free)…" : "Listening…"
        case .processing:
            return controller.isVoiceEditing ? "Rewriting selection…" : "Transcribing locally…"
        default:
            return "Ready — hold \(controller.settings.trigger.displayName) to dictate"
        }
    }

    private var quickTogglesSection: some View {
        VStack(spacing: 8) {
            HStack {
                Label("Smart Formatting", systemImage: "sparkles")
                    .font(.system(size: 12.5))
                Spacer()
                Toggle("", isOn: $controller.settings.cleanupEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }
            HStack {
                Label("Live Preview", systemImage: "text.bubble")
                    .font(.system(size: 12.5))
                Spacer()
                Toggle("", isOn: $controller.settings.livePreviewEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }
        }
    }

    @ViewBuilder
    private var recentSection: some View {
        if controller.history.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "waveform")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text("No recent dictations")
                        .font(.system(size: 12, weight: .medium))
                    Text("Hold \(controller.settings.trigger.displayName) and speak anywhere.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.vertical, 4)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Recent Dictations")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear") {
                        controller.clearHistory()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }

                VStack(spacing: 6) {
                    ForEach(controller.history.items.prefix(3)) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Text(item.preview(maxLength: 78))
                                .font(.system(size: 12))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            CopyConfirmationButton(action: {
                                controller.copyHistoryItem(item)
                            }, compact: true)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(AkouoTheme.subtleFill)
                        )
                    }
                }
            }
        }
    }

    private var footerActions: some View {
        VStack(spacing: 2) {
            PopoverActionRow(title: "Open Akouo Workspace…", systemImage: "macwindow") {
                dismiss()
                controller.showMainWindow(section: .home)
            }
            PopoverActionRow(title: "Settings…", systemImage: "gearshape", shortcut: "⌘,") {
                dismiss()
                controller.showMainWindow(section: .settings)
            }
            if let updater = controller.updater {
                PopoverActionRow(title: "Check for Updates…", systemImage: "arrow.triangle.2.circlepath") {
                    dismiss()
                    updater.checkForUpdates(nil)
                }
            }
            PopoverActionRow(title: "About Akouo", systemImage: "info.circle") {
                dismiss()
                controller.showAbout()
            }
            Divider()
                .opacity(0.5)
                .padding(.vertical, 4)
                .padding(.horizontal, 6)
            PopoverActionRow(title: "Quit Akouo", systemImage: "power", shortcut: "⌘Q") {
                NSApplication.shared.terminate(nil)
            }
        }
    }
}

private struct PopoverActionRow: View {
    let title: String
    let systemImage: String
    var shortcut: String? = nil
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(hovered ? .white : .secondary)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(hovered ? .white : .primary)
                Spacer()
                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(hovered ? .white.opacity(0.85) : .secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(hovered ? Color.accentColor : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}
