import Foundation

public protocol TextRewriting: Sendable {
    func rewrite(selection: String, instruction: String) async -> String?
}

/// Instant deterministic rewriter for structural, formatting, and casing commands.
/// Runs before the local LLM so deterministic edits (bullets ↔ paragraph, numbered lists,
/// Markdown bold/italic, casing, filler cleanup) are instant and never hijacked by the
/// cleanup-tuned model.
public struct RuleTextRewriter: TextRewriting {
    private let filler = FillerCleaner()

    public init() {}

    public func rewrite(selection: String, instruction: String) async -> String? {
        let trimmedSelection = selection.trimmingCharacters(in: .whitespacesAndNewlines)
        let cmd = normalizeCommand(instruction)
        guard !cmd.isEmpty, !trimmedSelection.isEmpty else { return nil }

        // 1. Strip formatting / unbold / unitalicize
        if matchesAny(cmd, [
            "remove bold", "unbold", "no bold", "remove italic", "unitalic",
            "remove formatting", "clear formatting", "strip markdown", "plain text"
        ]) {
            return stripMarkdownFormatting(selection)
        }

        // 2. Convert bullets / list / lines into a paragraph (MUST precede bullet check!)
        if cmd.contains("paragraph")
            || matchesAny(cmd, [
                "remove bullet", "no bullet", "unbullet", "strip bullet",
                "remove the bullet", "remove list", "join lines", "combine lines"
            ])
        {
            return toParagraph(selection)
        }

        // 3. Numbered list (MUST precede generic list/bullet check!)
        if matchesAny(cmd, [
            "numbered list", "number list", "numbered point", "make it numbered",
            "turn into number", "add numbers", "number these", "number them"
        ]) {
            return toNumberedList(selection)
        }

        // 4. Bullet points
        if matchesAny(cmd, [
            "bullet", "bulleted", "make it a list", "turn into a list",
            "into a list", "as a list", "list format"
        ]) {
            return toBullets(selection)
        }

        // 5. Bold (whole selection or specific word/phrase in Markdown **...**)
        if cmd.contains("bold") {
            return applyEmphasis(to: selection, command: cmd, marker: "**", keyword: "bold")
        }

        // 6. Italic (whole selection or specific word/phrase in Markdown *...*)
        if cmd.contains("italic") {
            return applyEmphasis(to: selection, command: cmd, marker: "*", keyword: "italic")
        }

        // 7. Case transforms
        if matchesAny(cmd, ["uppercase", "upper case", "all caps", "capitalize everything"]) {
            return selection.uppercased()
        }
        if matchesAny(cmd, ["lowercase", "lower case"]) {
            return selection.lowercased()
        }
        if cmd.contains("title case") {
            return selection.capitalized
        }
        if cmd.contains("sentence case") {
            return toSentenceCase(selection)
        }

        // 8. Filler cleanup
        if matchesAny(cmd, ["remove filler", "clean up", "cleanup"]) {
            let cleaned = await filler.clean(selection)
            return cleaned.isEmpty ? nil : cleaned
        }

        return nil
    }

    // MARK: - Helpers

    private func normalizeCommand(_ instruction: String) -> String {
        instruction
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    private func matchesAny(_ cmd: String, _ needles: [String]) -> Bool {
        needles.contains { cmd.contains($0) }
    }

    private func stripListMarker(_ line: String) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        // Strip leading bullets (- , * , • , – , — ) or numbered markers (1. , 1) , (1) ).
        let pattern = #"^(?:[-*•–—]\s+|\(?\d+[.)]\s+)"#
        return trimmed.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func splitListMarker(_ line: String) -> (prefix: String, body: String) {
        let ns = line as NSString
        let range = NSRange(location: 0, length: ns.length)
        if let regex = try? NSRegularExpression(pattern: #"^(\s*(?:[-*•–—]\s+|\(?\d+[.)]\s+))(.*)$"#),
           let match = regex.firstMatch(in: line, range: range),
           match.numberOfRanges == 3 {
            return (ns.substring(with: match.range(at: 1)), ns.substring(with: match.range(at: 2)))
        }
        return ("", line)
    }

    private func extractItems(_ text: String) -> [String] {
        let rawLines = text.components(separatedBy: .newlines)
            .map { stripListMarker($0) }
            .filter { !$0.isEmpty }
        if rawLines.count > 1 {
            return rawLines
        }
        let parts = text
            .components(separatedBy: CharacterSet(charactersIn: ";."))
            .map { stripListMarker($0) }
            .filter { !$0.isEmpty }
        return parts.count > 1 ? parts : rawLines
    }

    private func toBullets(_ text: String) -> String {
        let items = extractItems(text)
        return items.map { "- \($0)" }.joined(separator: "\n")
    }

    private func toNumberedList(_ text: String) -> String {
        let items = extractItems(text)
        return items.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
    }

    private func toParagraph(_ text: String) -> String {
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return text }

        let cleaned = lines.map { stripListMarker($0) }.filter { !$0.isEmpty }
        guard cleaned.count > 1 else {
            return cleaned.first ?? text
        }

        // If the first line is a lead-in header ending with ":" and the following items are short phrases,
        // join them smoothly as a single sentence (e.g. "Groceries: milk, eggs, and bread.").
        if let first = cleaned.first, first.hasSuffix(":") {
            let tail = Array(cleaned.dropFirst())
            let allShortFragments = tail.allSatisfy { item in
                !item.contains(".") && !item.contains("!") && !item.contains("?")
                    && item.split(separator: " ").count <= 6
            }
            if allShortFragments {
                let joinedTail = joinPhraseList(tail)
                return "\(first) \(joinedTail)."
            }
        }

        let sentences = cleaned.map { item -> String in
            var s = item
            if let firstChar = s.first, firstChar.isLowercase {
                s = firstChar.uppercased() + s.dropFirst()
            }
            if let last = s.last, !".!?:;".contains(last) {
                s.append(".")
            }
            return s
        }
        return sentences.joined(separator: " ")
    }

    private func joinPhraseList(_ items: [String]) -> String {
        let cleanItems = items.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,; ")) }
        switch cleanItems.count {
        case 0: return ""
        case 1: return cleanItems[0]
        case 2: return "\(cleanItems[0]) and \(cleanItems[1])"
        default:
            let head = cleanItems.dropLast().joined(separator: ", ")
            return "\(head), and \(cleanItems.last!)"
        }
    }

    private func applyEmphasis(to selection: String, command: String, marker: String, keyword: String) -> String? {
        if let targets = extractEmphasisTargets(from: command, keyword: keyword), !targets.isEmpty {
            return wrapSpecificTargets(in: selection, targets: targets, marker: marker)
        }
        return wrapWholeSelection(selection, marker: marker)
    }

    private func extractEmphasisTargets(from command: String, keyword: String) -> [String]? {
        let keyPattern = keyword == "italic" ? #"(?:italicize|italicise|italics|italic)"# : #"bold"#
        let patterns: [String] = [
            // "make the word(s) X bold", "make X bold"
            #"(?:make|turn|set)\s+(?:the\s+)?(?:words?|phrases?|terms?)?\s*["“']?(.+?)["”']?\s+(?:in\s+|into\s+)?"# + keyPattern + #"$"#,
            // "put X in bold"
            #"put\s+(?:the\s+)?(?:words?|phrases?|terms?)?\s*["“']?(.+?)["”']?\s+in\s+"# + keyPattern + #"$"#,
            // "bold the word(s) X", "bold X", "italicize X"
            keyPattern + #"\s+(?:the\s+)?(?:words?|phrases?|terms?)?\s*["“']?(.+?)["”']?$"#,
        ]

        let genericPronouns: Set<String> = [
            "this", "it", "that", "them", "these", "those", "all", "everything",
            "all of it", "all of this", "all of them", "the text", "this text",
            "the selection", "selected text", "the whole thing", "the entire thing",
            "the paragraph", "the sentence", "the line", "the lines", "the bullets",
            "the bullet points", "the list", "please", "it please", "this please", "them please"
        ]

        let ns = command as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: command, range: fullRange),
                  match.numberOfRanges >= 2 else { continue }
            var raw = ns.substring(with: match.range(at: 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”.,!?"))
            raw = raw.replacingOccurrences(of: #"\s+please$"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty else { continue }
            if genericPronouns.contains(raw) {
                return nil // Whole-selection emphasis
            }
            return [raw]
        }
        return nil
    }

    private func wrapSpecificTargets(in selection: String, targets: [String], marker: String) -> String? {
        // First try matching the full extracted phrase; if not found and it contains " and " or ",",
        // split into individual target words/phrases.
        var expanded: [String] = []
        for target in targets {
            if selection.range(of: target, options: .caseInsensitive) != nil {
                expanded.append(target)
            } else {
                let parts = target
                    .replacingOccurrences(of: " and ", with: ",")
                    .components(separatedBy: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”")) }
                    .filter { !$0.isEmpty }
                expanded.append(contentsOf: parts)
            }
        }

        var result = selection
        var didChange = false
        let escapedMarker = NSRegularExpression.escapedPattern(for: marker)

        for target in expanded {
            let escaped = NSRegularExpression.escapedPattern(for: target)
            // Match whole-word target when not already wrapped in the same marker.
            let pattern = #"(?<!"# + escapedMarker + #")\b("# + escaped + #")\b(?!"# + escapedMarker + #")"#
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let range = NSRange(location: 0, length: (result as NSString).length)
            let matches = regex.matches(in: result, range: range)
            guard !matches.isEmpty else { continue }
            // Replace from back to front to keep ranges valid and preserve original casing.
            var mutable = result as NSString
            for match in matches.reversed() {
                let matchedText = mutable.substring(with: match.range(at: 1))
                mutable = mutable.replacingCharacters(in: match.range(at: 1), with: "\(marker)\(matchedText)\(marker)") as NSString
            }
            result = mutable as String
            didChange = true
        }
        return didChange ? result : nil
    }

    private func wrapWholeSelection(_ selection: String, marker: String) -> String {
        let lines = selection.components(separatedBy: .newlines)
        if lines.count > 1 {
            return lines.map { line in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return line }
                let (prefix, body) = splitListMarker(line)
                let cleanBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleanBody.isEmpty else { return line }
                if cleanBody.hasPrefix(marker) && cleanBody.hasSuffix(marker) && cleanBody.count >= marker.count * 2 {
                    return line
                }
                return "\(prefix)\(marker)\(cleanBody)\(marker)"
            }.joined(separator: "\n")
        }
        let trimmed = selection.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix(marker) && trimmed.hasSuffix(marker) && trimmed.count >= marker.count * 2 {
            return selection
        }
        return "\(marker)\(trimmed)\(marker)"
    }

    private func stripMarkdownFormatting(_ text: String) -> String {
        var out = text
        let patterns = [
            #"\*\*(.+?)\*\*"#,
            #"__(.+?)__"#,
            #"(?<!\*)\*(?!\*)(.+?)(?<!\*)\*(?!\*)"#,
            #"`(.+?)`"#,
        ]
        for pattern in patterns {
            out = out.replacingOccurrences(of: pattern, with: "$1", options: .regularExpression)
        }
        return out
    }

    private func toSentenceCase(_ text: String) -> String {
        let lowered = text.lowercased()
        var result = ""
        var capitalizeNext = true
        for ch in lowered {
            if capitalizeNext && ch.isLetter {
                result.append(contentsOf: ch.uppercased())
                capitalizeNext = false
            } else {
                result.append(ch)
                if ch == "." || ch == "!" || ch == "?" || ch == "\n" {
                    capitalizeNext = true
                }
            }
        }
        return result
    }
}
