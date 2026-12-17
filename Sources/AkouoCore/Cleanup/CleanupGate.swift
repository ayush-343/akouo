import Foundation

/// Cheap pre-filter that skips invoking the LLM when the dictated text has no
/// filler, correction cue, list cue, or quote/mention cue.
public enum CleanupGate {
    private static let correctionCueTokens: [[String]] = Guard.correctionCues
        .map { $0.split(separator: " ").map(String.init) }

    private static let singleListCues: Set<String> = ["first", "second"]

    private static let phraseListCues: [[String]] = [
        ["number", "one"],
        ["item", "one"],
        ["and", "finally"],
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
        let tokens = Guard.words(text)
        if tokens.isEmpty { return false }

        // 1. Any filler word.
        if tokens.contains(where: { Guard.fillers.contains($0) }) {
            return true
        }

        // 2. Any correction cue phrase.
        if containsAnyPhrase(tokens, phrases: correctionCueTokens) {
            return true
        }

        // 3. List cues: explicit markers, two+ distinct ordinal/number cues, or 3+ comma-separated items.
        if tokens.contains(where: { singleListCues.contains($0) }) {
            return true
        }
        if containsAnyPhrase(tokens, phrases: phraseListCues) {
            return true
        }
        let matchedListCues = Set(tokens.filter { multiListCues.contains($0) })
        if matchedListCues.count >= 2 {
            return true
        }
        let ns = text as NSString
        if commaListRegex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) != nil {
            return true
        }

        // 4. Quote / mention cues.
        if tokens.contains(where: { singleMentionCues.contains($0) }) {
            return true
        }
        if containsAnyPhrase(tokens, phrases: phraseMentionCues) {
            return true
        }

        return false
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
