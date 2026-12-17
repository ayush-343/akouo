import Foundation

public struct FillerCleaner: Cleaner {
    private let fillers: Set<String>

    public init(fillers: Set<String> = ["um", "uh", "uhm", "umm", "er", "erm", "ah", "hmm"]) {
        self.fillers = fillers
    }

    public func clean(_ text: String) async -> String {
        let alternation = fillers.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        // Whole word, not part of a hyphenated word; swallow adjacent commas on both sides.
        let pattern = "(?:,\\s*)?(?<![\\p{L}\\p{N}'-])(?:\(alternation))(?![\\p{L}\\p{N}'-])(?:\\s*,)?"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        var out = regex.stringByReplacingMatches(
            in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
        out = out.replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression)
        out = out.replacingOccurrences(of: "\\s+([.?!])", with: "$1", options: .regularExpression)
        out = out.trimmingCharacters(in: .whitespaces)
        if !out.contains(where: { $0.isLetter || $0.isNumber }) { return "" }
        return capitalizeSentenceStarts(out)
    }

    private func capitalizeSentenceStarts(_ s: String) -> String {
        var result = ""
        var capitalizeNext = true
        for ch in s {
            if capitalizeNext, ch.isLetter {
                result += ch.uppercased()
                capitalizeNext = false
            } else {
                result.append(ch)
                if ".?!".contains(ch) { capitalizeNext = true }
                else if !ch.isWhitespace { capitalizeNext = false }
            }
        }
        return result
    }
}
