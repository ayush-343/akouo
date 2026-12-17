import Foundation

public enum AppFormattingStyle: String, CaseIterable, Codable, Sendable {
    /// Full punctuation and capitalization (Mail, Notes, Docs, browsers, general apps).
    case natural
    /// Casual messaging (Slack, Messages, Discord, etc.): drops lone trailing period on single sentences.
    case chat
    /// Developer & terminal apps (Terminal, VS Code, Xcode, etc.): drops lone trailing period on single-line inputs.
    case code
}

public enum AppContextFormatter {
    public static let chatBundleIDs: Set<String> = [
        "com.tinyspeck.slackmacgap",       // Slack
        "com.apple.MobileSMS",             // Messages
        "com.hnc.Discord",                 // Discord
        "net.whatsapp.WhatsApp",           // WhatsApp
        "ru.keepcoder.Telegram",           // Telegram
        "com.microsoft.teams2",            // Microsoft Teams
        "org.whispersystems.signal-desktop" // Signal
    ]

    public static let codeBundleIDs: Set<String> = [
        "com.apple.Terminal",              // Terminal
        "com.googlecode.iterm2",           // iTerm2
        "com.mitchellh.ghostty",           // Ghostty
        "dev.warp.Warp-Stable",            // Warp
        "net.kovidgoyal.kitty",            // Kitty
        "org.alacritty",                   // Alacritty
        "com.microsoft.VSCode",            // VS Code
        "com.todesktop.230313mzl4w4u92",   // Cursor
        "com.apple.dt.Xcode",              // Xcode
        "dev.zed.Zed"                      // Zed
    ]

    public static func style(
        forBundleID bundleID: String?,
        overrides: [String: AppFormattingStyle] = [:]
    ) -> AppFormattingStyle {
        guard let id = bundleID, !id.isEmpty else { return .natural }
        if let custom = overrides[id] { return custom }
        if chatBundleIDs.contains(id) { return .chat }
        if codeBundleIDs.contains(id) { return .code }
        return .natural
    }

    public static func format(_ text: String, style: AppFormattingStyle) -> String {
        guard !text.isEmpty else { return text }
        switch style {
        case .natural:
            return text
        case .chat, .code:
            return stripLoneTrailingPeriod(text)
        }
    }

    /// Strips a single trailing period on a single-sentence, single-line utterance
    /// while preserving ellipses ("..."), dotted abbreviations ("U.S.", "Ph.D.", "e.g."),
    /// questions ("?"), exclamations ("!"), multi-sentence prose, and multi-line lists.
    private static func stripLoneTrailingPeriod(_ text: String) -> String {
        guard !text.contains("\n") else { return text }
        guard text.hasSuffix("."), !text.hasSuffix("..") else { return text }
        // Preserve dotted abbreviations ending in ".X." (e.g. "U.S.", "Ph.D.", "e.g.").
        if text.range(of: #"\.[\p{L}]\.$"#, options: .regularExpression) != nil {
            return text
        }
        let body = text.dropLast()
        // Keep the trailing period if there are earlier sentences in the same utterance.
        if body.contains(". ") || body.contains("? ") || body.contains("! ") {
            return text
        }
        return String(body)
    }
}
