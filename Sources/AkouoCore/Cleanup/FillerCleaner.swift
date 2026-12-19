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
        let range = NSRange(text.startIndex..., in: text)
        let matches = regex.matches(in: text, range: range)
        if matches.isEmpty { return text }
        // Rebuild the text, capitalising only the letter that follows a filler removed at a sentence start.
        let ns = text as NSString
        var out = ""
        var cursor = 0
        var pendingCap = false
        func append(_ piece: String) {
            guard pendingCap, let idx = piece.firstIndex(where: { !$0.isWhitespace && $0 != "," }) else { out += piece; return }
            pendingCap = false
            out += piece[..<idx] + piece[idx].uppercased() + piece[piece.index(after: idx)...]
        }
        for m in matches {
            append(ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor)))
            let before = out.trimmingCharacters(in: .whitespaces)
            if before.isEmpty || ".?!".contains(before.last!) { pendingCap = true }
            out += " "
            cursor = m.range.location + m.range.length
        }
        append(ns.substring(from: cursor))
        out = out.replacingOccurrences(of: "[ \\t]{2,}", with: " ", options: .regularExpression)
        out = out.replacingOccurrences(of: "[ \\t]+([.,?!;:])", with: "$1", options: .regularExpression)
        out = out.replacingOccurrences(of: ",[ \\t]*,+", with: ",", options: .regularExpression)
        out = out.trimmingCharacters(in: .whitespaces)
        if !out.contains(where: { $0.isLetter || $0.isNumber }) { return "" }
        return out
    }
}
