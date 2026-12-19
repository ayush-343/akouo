import Foundation
import ApplicationServices

public protocol SelectionReading: Sendable {
    func readSelection() async -> String?
}

/// Captures the currently highlighted text in the frontmost app.
///
/// Prefers the macOS Accessibility API (`kAXSelectedTextAttribute`) for instant, zero-clipboard
/// selection reading without modifier-key interference, and falls back to synthetic ⌘C polling
/// with automatic clipboard restoration for webviews/Electron apps that don't expose AX selection.
public final class SelectionReader: SelectionReading, @unchecked Sendable {
    private let pasteboard: Pasteboarding
    private let keys: KeyPosting
    private let copyWait: Duration
    private let axReader: @Sendable () -> String?

    public init(
        pasteboard: Pasteboarding,
        keys: KeyPosting,
        copyWait: Duration = .milliseconds(180),
        axReader: @escaping @Sendable () -> String? = SelectionReader.readAccessibilitySelection
    ) {
        self.pasteboard = pasteboard
        self.keys = keys
        self.copyWait = copyWait
        self.axReader = axReader
    }

    public func readSelection() async -> String? {
        if let axText = axReader()?.trimmingCharacters(in: .whitespacesAndNewlines), !axText.isEmpty {
            return axText
        }

        let original = pasteboard.snapshot()
        let before = pasteboard.changeCount
        keys.postCommandC()

        let pollInterval = Duration.milliseconds(15)
        let deadline = ContinuousClock.now + copyWait
        while pasteboard.changeCount == before && ContinuousClock.now < deadline {
            try? await Task.sleep(for: pollInterval)
        }

        guard pasteboard.changeCount != before else {
            return nil
        }
        let copied = pasteboard.readString()?.trimmingCharacters(in: .whitespacesAndNewlines)
        pasteboard.restore(original)
        guard let copied, !copied.isEmpty else { return nil }
        return copied
    }

    public static func readAccessibilitySelection() -> String? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        let focusErr = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focusedRef
        )
        guard focusErr == .success, let focusedRef else { return nil }
        let focusedElement = focusedRef as! AXUIElement

        var selectedRef: CFTypeRef?
        let selErr = AXUIElementCopyAttributeValue(
            focusedElement,
            kAXSelectedTextAttribute as CFString,
            &selectedRef
        )
        guard selErr == .success, let selected = selectedRef as? String else { return nil }
        let trimmed = selected.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
