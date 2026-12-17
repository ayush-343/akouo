import Foundation

public protocol TextRewriting: Sendable {
    func rewrite(selection: String, instruction: String) async -> String?
}

/// Instant deterministic fallback rewriter for common commands when no local LLM is installed.
public struct RuleTextRewriter: TextRewriting {
    private let filler = FillerCleaner()

    public init() {}

    public func rewrite(selection: String, instruction: String) async -> String? {
        let cmd = instruction.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty, !selection.isEmpty else { return nil }

        if cmd.contains("uppercase") || cmd.contains("all caps") || cmd.contains("capitalize everything") {
            return selection.uppercased()
        }
        if cmd.contains("lowercase") || cmd.contains("lower case") {
            return selection.lowercased()
        }
        if cmd.contains("title case") {
            return selection.capitalized
        }
        if cmd.contains("bullet") || cmd.contains("bulleted") || cmd.contains("make it a list") || cmd.contains("turn into a list") {
            return toBullets(selection)
        }
        if cmd.contains("remove filler") || cmd.contains("clean up") || cmd.contains("cleanup") {
            let cleaned = await filler.clean(selection)
            return cleaned.isEmpty ? nil : cleaned
        }
        return nil
    }

    private func toBullets(_ text: String) -> String {
        let rawLines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let items: [String]
        if rawLines.count > 1 {
            items = rawLines
        } else {
            let parts = text
                .components(separatedBy: CharacterSet(charactersIn: ";."))
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            items = parts.count > 1 ? parts : rawLines
        }
        return items.map { line in
            line.hasPrefix("- ") || line.hasPrefix("• ") ? line : "- \(line)"
        }.joined(separator: "\n")
    }
}
