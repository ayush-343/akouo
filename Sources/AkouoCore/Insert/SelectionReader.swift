import Foundation

public protocol SelectionReading: Sendable {
    func readSelection() async -> String?
}

/// Captures the currently highlighted text in the frontmost app by posting ⌘C,
/// reading the updated pasteboard, and immediately restoring the user's original clipboard.
public final class SelectionReader: SelectionReading, @unchecked Sendable {
    private let pasteboard: Pasteboarding
    private let keys: KeyPosting
    private let copyWait: Duration

    public init(pasteboard: Pasteboarding, keys: KeyPosting, copyWait: Duration = .milliseconds(90)) {
        self.pasteboard = pasteboard
        self.keys = keys
        self.copyWait = copyWait
    }

    public func readSelection() async -> String? {
        let original = pasteboard.snapshot()
        let before = pasteboard.changeCount
        keys.postCommandC()
        try? await Task.sleep(for: copyWait)
        guard pasteboard.changeCount != before else {
            return nil
        }
        let copied = pasteboard.readString()?.trimmingCharacters(in: .whitespacesAndNewlines)
        pasteboard.restore(original)
        guard let copied, !copied.isEmpty else { return nil }
        return copied
    }
}
