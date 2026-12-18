import Foundation

public enum AppCategory: String, CaseIterable, Codable, Hashable, Sendable {
    case email
    case workChat
    case personalChat
    case code
    case docs

    public var displayName: String {
        switch self {
        case .email: "Email"
        case .workChat: "Work Messaging"
        case .personalChat: "Personal Messaging"
        case .code: "Code & Terminal"
        case .docs: "Docs & General"
        }
    }

    public var defaultToneStyle: ToneStyle {
        switch self {
        case .email: .formal
        case .workChat: .casual
        case .personalChat: .veryCasual
        case .code: .code
        case .docs: .natural
        }
    }
}

public enum ToneStyle: String, CaseIterable, Codable, Hashable, Sendable {
    /// Full capitalization, full punctuation, structured email greeting/sign-off layout.
    case formal
    /// Standard clean prose and punctuation.
    case natural
    /// Normal capitalization, drops lone trailing period on short single sentences.
    case casual
    /// Rapid texting feel: lowercase leading word (preserving "I" & acronyms), drops lone trailing period.
    case veryCasual
    /// Technical/CLI mode: drops lone trailing period on single-line inputs, preserves technical casing.
    case code

    public var displayName: String {
        switch self {
        case .formal: "Formal"
        case .natural: "Natural"
        case .casual: "Casual"
        case .veryCasual: "Very Casual"
        case .code: "Code"
        }
    }

    /// Maps legacy `AppFormattingStyle` values cleanly.
    public init(legacy: AppFormattingStyle) {
        switch legacy {
        case .natural: self = .natural
        case .chat: self = .casual
        case .code: self = .code
        }
    }
}

/// Legacy v1.0 style enum kept for backward-compatible `AppSettings` decoding.
public enum AppFormattingStyle: String, CaseIterable, Codable, Sendable {
    case natural
    case chat
    case code
}

public struct ResolvedAppStyle: Equatable, Sendable {
    public let category: AppCategory
    public let tone: ToneStyle
    public let aiPolish: Bool

    public init(category: AppCategory, tone: ToneStyle, aiPolish: Bool = false) {
        self.category = category
        self.tone = tone
        self.aiPolish = aiPolish
    }

    public var badgeLabel: String {
        switch (category, tone) {
        case (.email, .formal): "Email"
        case (.code, .code): "Code"
        case (_, .veryCasual): "Very Casual"
        case (_, .casual): "Casual"
        case (_, .formal): "Formal"
        case (_, .code): "Code"
        case (_, .natural): "Natural"
        }
    }
}

public enum AppContextFormatter {
    public static let browserBundleIDs: Set<String> = [
        "com.google.Chrome",
        "com.google.Chrome.canary",
        "com.apple.Safari",
        "com.apple.SafariTechnologyPreview",
        "company.thebrowser.Browser",      // Arc
        "com.brave.Browser",               // Brave
        "com.microsoft.edgemac",           // Edge
        "org.mozilla.firefox",             // Firefox
        "com.vivaldi.Vivaldi",             // Vivaldi
        "com.operasoftware.Opera",         // Opera
        "app.zen-browser.zen"              // Zen Browser
    ]

    public static let emailBundleIDs: Set<String> = [
        "com.apple.mail",
        "com.microsoft.Outlook",
        "com.superhuman.electron",
        "com.readdle.smartemail-Mac",      // Spark
        "com.readdle.SparkDesktop",        // Spark Desktop
        "com.mimestream.Mimestream",       // Mimestream
        "com.postbox-inc.postboxapp",
        "org.mozilla.thunderbird"
    ]

    public static let workChatBundleIDs: Set<String> = [
        "com.tinyspeck.slackmacgap",       // Slack
        "com.hnc.Discord",                 // Discord
        "com.microsoft.teams2",            // Microsoft Teams
        "com.linear",                      // Linear
        "com.loom.desktop"
    ]

    public static let personalChatBundleIDs: Set<String> = [
        "com.apple.MobileSMS",             // Messages
        "net.whatsapp.WhatsApp",           // WhatsApp
        "ru.keepcoder.Telegram",           // Telegram
        "org.whispersystems.signal-desktop" // Signal
    ]

    public static let codeBundleIDs: Set<String> = [
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "com.mitchellh.ghostty",
        "dev.warp.Warp-Stable",
        "net.kovidgoyal.kitty",
        "org.alacritty",
        "com.microsoft.VSCode",
        "com.todesktop.230313mzl4w4u92",   // Cursor
        "com.apple.dt.Xcode",
        "dev.zed.Zed",
        "com.jetbrains.intellij",
        "com.jetbrains.pycharm",
        "com.sublimetext.4"
    ]

    // Legacy aliases preserved for existing tests/callers.
    public static var chatBundleIDs: Set<String> { workChatBundleIDs.union(personalChatBundleIDs) }

    public static func category(for context: ActiveAppContext) -> AppCategory {
        guard let id = context.bundleID, !id.isEmpty else { return .docs }

        if browserBundleIDs.contains(id) {
            return categoryFromWindowTitle(context.windowTitle)
        }
        if emailBundleIDs.contains(id) { return .email }
        if workChatBundleIDs.contains(id) { return .workChat }
        if personalChatBundleIDs.contains(id) { return .personalChat }
        if codeBundleIDs.contains(id) { return .code }
        return .docs
    }

    public static func categoryFromWindowTitle(_ title: String?) -> AppCategory {
        guard let raw = title?.lowercased(), !raw.isEmpty else { return .docs }

        let emailSignals = ["gmail", "outlook", "proton mail", "fastmail", "superhuman", "yahoo mail", "icloud mail", "linkedin"]
        if emailSignals.contains(where: { raw.contains($0) }) { return .email }

        let workSignals = ["slack", "discord", "microsoft teams", "linear"]
        if workSignals.contains(where: { raw.contains($0) }) { return .workChat }

        let personalSignals = ["whatsapp", "messenger", "telegram", "instagram", "messages"]
        if personalSignals.contains(where: { raw.contains($0) }) { return .personalChat }

        let codeSignals = ["github", "gitlab", "pull request", "codesandbox", "stackblitz", "replit"]
        if codeSignals.contains(where: { raw.contains($0) }) { return .code }

        return .docs
    }

    public static func resolve(
        context: ActiveAppContext,
        categoryStyles: [AppCategory: ToneStyle] = [:],
        categoryAIPolish: [AppCategory: Bool] = [:],
        bundleOverrides: [String: AppFormattingStyle] = [:]
    ) -> ResolvedAppStyle {
        let cat = category(for: context)
        if let id = context.bundleID, let override = bundleOverrides[id] {
            return ResolvedAppStyle(
                category: cat,
                tone: ToneStyle(legacy: override),
                aiPolish: categoryAIPolish[cat] ?? false
            )
        }
        let tone = categoryStyles[cat] ?? cat.defaultToneStyle
        let polish = categoryAIPolish[cat] ?? false
        return ResolvedAppStyle(category: cat, tone: tone, aiPolish: polish)
    }

    /// Legacy v1.0 helper preserved for backward compatibility.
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

    /// Legacy v1.0 helper preserved for backward compatibility.
    public static func format(_ text: String, style: AppFormattingStyle) -> String {
        format(text, tone: ToneStyle(legacy: style))
    }

    /// Deterministic style formatting layer (word-preserving, sub-millisecond).
    public static func format(
        _ text: String,
        tone: ToneStyle,
        protectedTerms: Set<String> = []
    ) -> String {
        guard !text.isEmpty else { return text }
        switch tone {
        case .natural:
            return text
        case .formal:
            return formatFormalEmail(text)
        case .casual, .code:
            return stripLoneTrailingPeriod(text)
        case .veryCasual:
            let noDot = stripLoneTrailingPeriod(text)
            return lowercaseLeadingWord(noDot, protectedTerms: protectedTerms)
        }
    }

    /// Formats spoken email greetings ("Hi Sarah, can we..." -> "Hi Sarah,\n\nCan we...")
    /// and trailing sign-offs ("...tomorrow. Thanks, Ayush" -> "...tomorrow.\n\nThanks,\nAyush")
    /// without altering any words.
    private static func formatFormalEmail(_ text: String) -> String {
        var result = text
        // Only apply greeting split on single-paragraph text that isn't already formatted as a list/email.
        if !result.contains("\n") {
            let greetingPattern = #"^((?:Hi|Hello|Hey|Dear)\s+[A-Z][\p{L}'-]+(?:\s+[A-Z][\p{L}'-]+)?),\s+(.+)$"#
            if let regex = try? NSRegularExpression(pattern: greetingPattern),
               let m = regex.firstMatch(in: result, range: NSRange(result.startIndex..., in: result)),
               let gRange = Range(m.range(at: 1), in: result),
               let bRange = Range(m.range(at: 2), in: result) {
                let greeting = String(result[gRange])
                var body = String(result[bRange])
                if let first = body.first, first.isLowercase {
                    body = first.uppercased() + body.dropFirst()
                }
                result = "\(greeting),\n\n\(body)"
            }
        }
        return result
    }

    /// Strips a single trailing period on a single-sentence, single-line utterance
    /// while preserving ellipses ("..."), dotted abbreviations ("U.S.", "Ph.D.", "e.g."),
    /// questions ("?"), exclamations ("!"), multi-sentence prose, and multi-line lists.
    private static func stripLoneTrailingPeriod(_ text: String) -> String {
        guard !text.contains("\n") else { return text }
        guard text.hasSuffix("."), !text.hasSuffix("..") else { return text }
        if text.range(of: #"\.[\p{L}]\.$"#, options: .regularExpression) != nil {
            return text
        }
        let body = text.dropLast()
        if body.contains(". ") || body.contains("? ") || body.contains("! ") {
            return text
        }
        return String(body)
    }

    /// Lowercases the very first word for `veryCasual` texting style while keeping "I",
    /// contractions ("I'm"), ALL-CAPS acronyms ("API"), and user-defined vocabulary intact.
    private static func lowercaseLeadingWord(_ text: String, protectedTerms: Set<String>) -> String {
        guard !text.contains("\n") else { return text }
        guard let wordRange = text.range(of: #"^[\p{L}']+"#, options: .regularExpression) else { return text }
        let word = String(text[wordRange])
        if word == "I" || word.hasPrefix("I'") { return text }
        // Preserve ALL-CAPS or camelCase technical terms (e.g. "API", "SwiftUI", "macOS").
        if word.count > 1 && word.dropFirst().contains(where: \.isUppercase) { return text }
        if protectedTerms.contains(word.lowercased()) { return text }
        guard let first = text.first, first.isUppercase else { return text }
        return first.lowercased() + text.dropFirst()
    }
}
