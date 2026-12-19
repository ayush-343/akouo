import Foundation

public enum CleanupDecision: Equatable, Sendable {
    /// No formatting, correction, list, quote, or filler cues -> skip completely (0 ms).
    case skip
    /// Only filler words present (no correction, list, or quote cues) -> deterministic FillerCleaner (~0.1 ms, 0% over-edit).
    case fillersOnly
    /// Structural formatting, quote, list, or self-correction cues present -> run local LLM.
    case needsModel
}

/// Cheap pre-filter that classifies dictated text into skip, deterministic filler-only, or LLM cleanup.
public enum CleanupGate {
    private static let correctionCueTokens: [[String]] = Guard.correctionCues
        .map { $0.split(separator: " ").map(String.init) }

    private static let singleListCues: Set<String> = ["first", "second"]

    private static let phraseListCues: [[String]] = [
        ["number", "one"],
        ["item", "one"],
        ["and", "finally"],
        ["grocery", "list"],
        ["shopping", "list"],
        ["packing", "list"],
        ["to", "do", "list"],
        ["todo", "list"],
        ["things", "to", "do"],
        ["need", "to", "buy"],
        ["need", "to", "get"],
        ["pick", "up"],
    ]

    private static let multiListCues: Set<String> = [
        "first", "second", "third", "fourth", "fifth", "sixth",
        "one", "two", "three", "four", "five", "six",
        "next", "then", "finally", "lastly",
    ]

    private static let singleMentionCues: Set<String> = [
        "type", "say", "says", "said", "called",
        "told", "asked", "whispered", "replied",
        "wrote", "read", "reads", "subject",
        "titled", "labeled", "labelled", "enter", "named",
    ]

    private static let phraseMentionCues: [[String]] = [
        ["the", "word"],
        ["the", "phrase"],
        ["reply", "with"],
        ["set", "it", "to"],
    ]

    private static let commaListRegex = try! NSRegularExpression(
        pattern: #",\s*[^,]+(?:,|\s+(?:and|or)\b)"#,
        options: [.caseInsensitive]
    )

    public static func needsModel(_ text: String) -> Bool {
        classify(text) != .skip
    }

    public static func classify(_ text: String) -> CleanupDecision {
        let tokens = Guard.words(text)
        if tokens.isEmpty { return .skip }

        // 1. Structural cues that require the LLM (corrections, lists, quotes).
        if containsAnyPhrase(tokens, phrases: correctionCueTokens) {
            return .needsModel
        }
        if tokens.contains(where: { singleListCues.contains($0) }) {
            return .needsModel
        }
        if containsAnyPhrase(tokens, phrases: phraseListCues) {
            return .needsModel
        }
        let matchedListCues = Set(tokens.filter { multiListCues.contains($0) })
        if matchedListCues.count >= 2 {
            return .needsModel
        }
        let ns = text as NSString
        if commaListRegex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) != nil {
            return .needsModel
        }
        if tokens.contains(where: { singleMentionCues.contains($0) }) {
            return .needsModel
        }
        if containsAnyPhrase(tokens, phrases: phraseMentionCues) {
            return .needsModel
        }

        // 2. Pure filler words with no structural cues -> fast deterministic path.
        if tokens.contains(where: { Guard.fillers.contains($0) }) {
            return .fillersOnly
        }

        return .skip
    }

    private static func containsAnyPhrase(_ tokens: [String], phrases: [[String]]) -> Bool {
        for phrase in phrases {
            let count = phrase.count
            guard count > 0, tokens.count >= count else { continue }
            for i in 0...(tokens.count - count) {
                var allMatch = true
                for j in 0..<count where tokens[i + j] != phrase[j] {
                    allMatch = false
                    break
                }
                if allMatch { return true }
            }
        }
        return false
    }
}
