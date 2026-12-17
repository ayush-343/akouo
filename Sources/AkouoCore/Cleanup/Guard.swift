import Foundation

/// Word-preservation guard: the contract every cleanup output must pass.
///
/// Ported line-by-line from `training/akouo_train/guard.py`. Both implementations
/// run `shared/guard_cases.json`.
public enum Guard {
    public static let maxCorrectionWords = 12

    public static let fillers: Set<String> = [
        "um", "uh", "uhm", "umm", "er", "erm", "ah", "hmm",
    ]

    public static let correctionCues: [String] = [
        "actually", "no", "i mean", "sorry", "wait",
        "or rather", "scratch that", "make that", "make it",
    ]

    public static let listCueWords: Set<String> = [
        "first", "second", "third", "fourth", "fifth", "sixth",
        "one", "two", "three", "four", "five", "six",
        "number", "item", "next", "then", "finally", "lastly", "and",
    ]

    private static let numberingWords: Set<String> = ["number", "item"]

    private static let cueTokens: [[String]] = correctionCues
        .map { $0.split(separator: " ").map(String.init) }
        .sorted { $0.count > $1.count }

    // Line-start list marker (applied per `\n`-separated line to match Python re.MULTILINE `^`).
    private static let lineMarkerRegex = try! NSRegularExpression(
        pattern: #"^[ \t]*(?:\d+[.)]|[-*•])[ \t]+"#
    )

    // Unicode word tokens with optional inner straight apostrophes, matching Python `[^\W_]+(?:'[^\W_]+)*`.
    private static let wordRegex = try! NSRegularExpression(
        pattern: #"[^\W_]+(?:'[^\W_]+)*"#
    )

    private static let thinkRegex = try! NSRegularExpression(
        pattern: #"</?think"#,
        options: [.caseInsensitive]
    )

    public static func words(_ text: String) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
        let stripped = stripLineMarkers(normalized)
        let lowered = stripped.lowercased()
        let ns = lowered as NSString
        let matches = wordRegex.matches(in: lowered, range: NSRange(location: 0, length: ns.length))
        return matches.map { ns.substring(with: $0.range) }
    }

    public static func hasListLayout(_ text: String) -> Bool {
        for line in text.components(separatedBy: "\n") {
            let ns = line as NSString
            if lineMarkerRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) != nil {
                return true
            }
        }
        return false
    }

    private static func stripLineMarkers(_ text: String) -> String {
        text.components(separatedBy: "\n").map { line in
            let ns = line as NSString
            let range = NSRange(location: 0, length: ns.length)
            return lineMarkerRegex.stringByReplacingMatches(in: line, range: range, withTemplate: "")
        }.joined(separator: "\n")
    }

    private static func isAllDigits(_ word: String) -> Bool {
        !word.isEmpty && word.unicodeScalars.allSatisfy { CharacterSet.decimalDigits.contains($0) }
    }

    private static func isListRun(_ run: ArraySlice<String>) -> Bool {
        let start = run.startIndex
        for idx in run.indices {
            let w = run[idx]
            if fillers.contains(w) || listCueWords.contains(w) {
                continue
            }
            if isAllDigits(w), idx > start, numberingWords.contains(run[idx - 1]) {
                continue
            }
            return false
        }
        return true
    }

    private static func cueSpans(_ run: ArraySlice<String>) -> [(Int, Int)] {
        let items = Array(run)
        var spans: [(Int, Int)] = []
        var i = 0
        while i < items.count {
            var matched = false
            for cue in cueTokens {
                if i + cue.count <= items.count && Array(items[i..<(i + cue.count)]) == cue {
                    spans.append((i, i + cue.count))
                    i += cue.count
                    matched = true
                    break
                }
            }
            if !matched {
                i += 1
            }
        }
        return spans
    }

    private static func isCorrection(_ run: ArraySlice<String>) -> Bool {
        if run.count > maxCorrectionWords {
            return false
        }
        let spans = cueSpans(run)
        guard let firstSpan = spans.first else {
            return false
        }
        let items = Array(run)
        let wrongSpan = items[0..<firstSpan.0]
        if wrongSpan.allSatisfy({ fillers.contains($0) }) {
            return false
        }
        var end = items.count
        while end > 0 && fillers.contains(items[end - 1]) {
            end -= 1
        }
        return spans.contains { $0.1 == end }
    }

    public static func check(input: String, output: String) -> Bool {
        let outNS = output as NSString
        if thinkRegex.firstMatch(in: output, range: NSRange(location: 0, length: outNS.length)) != nil {
            return false
        }
        let a = words(input)
        let b = words(output)
        if b.isEmpty {
            return a.allSatisfy { fillers.contains($0) }
        }
        let layout = hasListLayout(output)
        let n = a.count
        let m = b.count

        // free[i][j]: a[..<i] aligned to b[..<j], next step may skip or match.
        // held[i][j]: a skipped run just ended at i; next step must match (or end),
        // so every skipped run is maximal and classified as a whole.
        var free = Array(repeating: Array(repeating: false, count: m + 1), count: n + 1)
        var held = Array(repeating: Array(repeating: false, count: m + 1), count: n + 1)
        free[0][0] = true

        for i in 0...n {
            for j in 0...m {
                if !(free[i][j] || held[i][j]) {
                    continue
                }
                if i < n && j < m && a[i] == b[j] {
                    free[i + 1][j + 1] = true
                }
                if !free[i][j] {
                    continue
                }
                if i < n {
                    for k in (i + 1)...n {
                        let run = a[i..<k]
                        let onlyDroppable = layout
                            ? isListRun(run)
                            : run.allSatisfy { fillers.contains($0) }
                        let stutter = j > 0 && run.allSatisfy { $0 == b[j - 1] || fillers.contains($0) }
                        if onlyDroppable || stutter || (k < n && j < m && isCorrection(run)) {
                            held[k][j] = true
                        } else if run.count >= maxCorrectionWords {
                            break
                        }
                    }
                }
            }
        }
        return free[n][m] || held[n][m]
    }
}
