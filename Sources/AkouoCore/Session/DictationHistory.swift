import Foundation

public struct DictationHistoryItem: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let text: String
    public let timestamp: Date

    public init(id: UUID = UUID(), text: String, timestamp: Date = Date()) {
        self.id = id
        self.text = text
        self.timestamp = timestamp
    }

    /// Single-line truncated preview suitable for menu items.
    public func preview(maxLength: Int = 44) -> String {
        let collapsed = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard collapsed.count > maxLength else { return collapsed }
        return String(collapsed.prefix(max(1, maxLength - 1))) + "…"
    }
}

/// Privacy-first in-memory ring buffer of recent dictations (newest first).
public struct DictationHistory: Codable, Equatable, Sendable {
    public private(set) var items: [DictationHistoryItem] = []
    public let maxItems: Int

    public init(maxItems: Int = 10) {
        self.maxItems = max(1, maxItems)
    }

    public var latest: DictationHistoryItem? { items.first }
    public var isEmpty: Bool { items.isEmpty }

    public mutating func record(_ text: String, at date: Date = Date()) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // Avoid duplicate consecutive entries if the user repeats the exact same phrase.
        if items.first?.text == trimmed {
            items[0] = DictationHistoryItem(id: items[0].id, text: trimmed, timestamp: date)
            return
        }
        items.insert(DictationHistoryItem(text: trimmed, timestamp: date), at: 0)
        if items.count > maxItems {
            items.removeLast(items.count - maxItems)
        }
    }

    public mutating func clear() {
        items.removeAll()
    }
}
