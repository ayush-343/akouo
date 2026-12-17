import Foundation

public struct VocabularyEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    /// Optional spoken form produced by ASR (e.g. "a kuo"). When empty, matches `replacement` case-insensitively.
    public var spoken: String
    /// Canonical written form to insert (e.g. "Akouo", "SwiftUI", "kubectl").
    public var replacement: String

    public init(id: UUID = UUID(), spoken: String = "", replacement: String) {
        self.id = id
        self.spoken = spoken
        self.replacement = replacement
    }

    /// The trimmed phrase to search for in transcribed text.
    public var matchPhrase: String {
        let s = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? replacement.trimmingCharacters(in: .whitespacesAndNewlines) : s
    }

    public var cleanReplacement: String {
        replacement.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public enum VocabularyReplacer {
    /// Applies user-defined vocabulary replacements using whole-word, case-insensitive matching
    /// sorted longest-match-first so multi-word phrases win over shorter substrings.
    public static func apply(_ text: String, entries: [VocabularyEntry]) -> String {
        guard !text.isEmpty, !entries.isEmpty else { return text }

        let active = entries
            .map { (phrase: $0.matchPhrase, replacement: $0.cleanReplacement) }
            .filter { !$0.phrase.isEmpty && !$0.replacement.isEmpty }
            .sorted { $0.phrase.count > $1.phrase.count }

        guard !active.isEmpty else { return text }

        var result = text
        for entry in active {
            let escaped = NSRegularExpression.escapedPattern(for: entry.phrase)
            let pattern = "(?<![\\p{L}\\p{N}_])\(escaped)(?![\\p{L}\\p{N}_])"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }
            let escapedReplacement = NSRegularExpression.escapedTemplate(for: entry.replacement)
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: escapedReplacement)
        }
        return result
    }
}
