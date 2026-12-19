import SwiftUI
import AppKit
import AkouoCore

// MARK: - Workspace Navigation

enum WorkspaceSection: String, CaseIterable, Identifiable, Hashable {
    case home
    case dictionary
    case appStyles
    case models
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .dictionary: "Dictionary"
        case .appStyles: "App Styles"
        case .models: "Models"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "waveform"
        case .dictionary: "character.book.closed"
        case .appStyles: "app.badge"
        case .models: "cpu"
        case .settings: "gearshape"
        }
    }
}

// MARK: - Semantic Surfaces & Tokens (Native Light + Dark Mode)

enum AkouoTheme {
    static let windowBackground = Color(nsColor: .windowBackgroundColor)
    static let cardBackground = Color(nsColor: .controlBackgroundColor)
    static let subtleFill = Color.primary.opacity(0.04)
    static let hairline = Color(nsColor: .separatorColor).opacity(0.55)

    static let readyGreen = Color(nsColor: .systemGreen)
    static let warningAmber = Color(nsColor: .systemOrange)
    static let errorRed = Color(nsColor: .systemRed)
    static let accent = Color.accentColor

    static let cardRadius: CGFloat = 12
    static let controlRadius: CGFloat = 8
}

// MARK: - Reusable Native macOS Components

struct AkouoAppGlyph: View {
    var size: CGFloat = 28

    var body: some View {
        if let appIcon = NSApp?.applicationIconImage {
            Image(nsImage: appIcon)
                .resizable()
                .interpolation(.high)
                .antialiased(true)
                .frame(width: size, height: size)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.78)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "waveform")
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
            .shadow(color: Color.accentColor.opacity(0.22), radius: 4, x: 0, y: 2)
        }
    }
}

struct StatusPill: View {
    enum Tone {
        case ready, active, working, warning, error

        var color: Color {
            switch self {
            case .ready: AkouoTheme.readyGreen
            case .active: AkouoTheme.accent
            case .working: AkouoTheme.accent
            case .warning: AkouoTheme.warningAmber
            case .error: AkouoTheme.errorRed
            }
        }
    }

    let text: String
    let tone: Tone
    var showSpinner: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            if showSpinner {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.8)
            } else {
                Circle()
                    .fill(tone.color)
                    .frame(width: 7, height: 7)
            }
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tone == .ready ? Color.primary : tone.color)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(tone.color.opacity(0.11))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(tone.color.opacity(0.24), lineWidth: 0.75)
        )
    }
}

struct KeycapBadge: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(.primary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(AkouoTheme.cardBackground)
                    .shadow(color: .black.opacity(0.08), radius: 1, x: 0, y: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(AkouoTheme.hairline, lineWidth: 0.85)
            )
    }
}

struct SectionCard<Content: View, Trailing: View>: View {
    let title: String?
    let subtitle: String?
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content

    init(
        title: String? = nil,
        subtitle: String? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if title != nil || subtitle != nil {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let title {
                            Text(title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)
                        }
                        if let subtitle {
                            Text(subtitle)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 8)
                    trailing()
                }
                .padding(.horizontal, 2)
            }

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .background(
                RoundedRectangle(cornerRadius: AkouoTheme.cardRadius, style: .continuous)
                    .fill(AkouoTheme.cardBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AkouoTheme.cardRadius, style: .continuous)
                    .strokeBorder(AkouoTheme.hairline, lineWidth: 0.85)
            )
        }
    }
}

struct CardDivider: View {
    var body: some View {
        Divider()
            .opacity(0.6)
            .padding(.leading, 16)
    }
}

struct IconBadge: View {
    let systemImage: String
    let tint: Color
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(tint.opacity(0.13))
            Image(systemName: systemImage)
                .font(.system(size: size * 0.46, weight: .semibold))
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
    }
}

struct CopyConfirmationButton: View {
    let action: () -> Void
    var compact: Bool = false

    @State private var copied = false

    var body: some View {
        Button {
            action()
            withAnimation(.easeOut(duration: 0.16)) { copied = true }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1400))
                withAnimation(.easeOut(duration: 0.2)) { copied = false }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: compact ? 10.5 : 11, weight: .semibold))
                Text(copied ? "Copied" : "Copy")
                    .font(.system(size: compact ? 11 : 11.5, weight: .medium))
            }
            .foregroundStyle(copied ? AkouoTheme.readyGreen : Color.accentColor)
            .padding(.horizontal, compact ? 8 : 10)
            .padding(.vertical, compact ? 4 : 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill((copied ? AkouoTheme.readyGreen : Color.accentColor).opacity(0.10))
            )
        }
        .buttonStyle(.plain)
        .help("Copy dictation to clipboard")
    }
}

struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(.secondary)
                .padding(.bottom, 2)
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.primary)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 16)
    }
}

// MARK: - Domain UI Helpers

extension TriggerKey {
    var displayName: String {
        switch self {
        case .fn: "Fn"
        case .rightOption: "Right Option"
        case .rightCommand: "Right Command"
        }
    }

    var keycapLabel: String {
        switch self {
        case .fn: "Fn"
        case .rightOption: "Right ⌥"
        case .rightCommand: "Right ⌘"
        }
    }
}

extension AppCategory {
    var systemImage: String {
        switch self {
        case .email: "envelope.fill"
        case .workChat: "bubble.left.and.bubble.right.fill"
        case .personalChat: "message.fill"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .docs: "doc.text.fill"
        }
    }

    var tintColor: Color {
        switch self {
        case .email: .orange
        case .workChat: .teal
        case .personalChat: .green
        case .code: .indigo
        case .docs: .blue
        }
    }

    var examplesText: String {
        switch self {
        case .email: "Mail, Gmail, Outlook, Spark"
        case .workChat: "Slack, Teams, Discord, Linear"
        case .personalChat: "Messages, WhatsApp, Telegram"
        case .code: "Xcode, VS Code, Terminal, GitHub"
        case .docs: "Notes, Google Docs, Notion, Pages"
        }
    }
}

extension ASRModelChoice {
    var shortTitle: String {
        switch self {
        case .parakeetV2: "Parakeet TDT 0.6B v2"
        case .parakeetV3: "Parakeet TDT 0.6B v3"
        }
    }

    var subtitleText: String {
        switch self {
        case .parakeetV2: "English · Fastest on Apple Silicon (~600 MB)"
        case .parakeetV3: "25 European languages · Multilingual (~600 MB)"
        }
    }

    var badgeText: String {
        switch self {
        case .parakeetV2: "English"
        case .parakeetV3: "25 Languages"
        }
    }
}

extension CleanupModelTier {
    var shortTitle: String {
        switch self {
        case .fast: "Fast · Qwen3-0.6B"
        case .pro: "Pro · Qwen3-1.7B"
        }
    }

    var subtitleText: String {
        switch self {
        case .fast: "Ultra-low memory (~610 MB, Q8_0). Great for quick filler & list cleanup."
        case .pro: "Best accuracy (~1.1 GB, Q4_K_M). 0.0% over-edit, best smart formatting & tone polish."
        }
    }

    var sizeText: String {
        switch self {
        case .fast: "≈ 610 MB"
        case .pro: "≈ 1.1 GB"
        }
    }
}
