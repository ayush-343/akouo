import AppKit
import ApplicationServices
import Foundation

public struct ActiveAppContext: Equatable, Sendable {
    public let bundleID: String?
    public let appName: String?
    public let windowTitle: String?

    public init(bundleID: String?, appName: String? = nil, windowTitle: String? = nil) {
        self.bundleID = bundleID
        self.appName = appName
        self.windowTitle = windowTitle
    }
}

public enum AppContextDetector {
    /// Captures the frontmost app's bundle ID, display name, and focused window title
    /// via Accessibility (`AXUIElement`) in <1 ms with zero extra permission prompts.
    @MainActor
    public static func current() -> ActiveAppContext {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return ActiveAppContext(bundleID: nil, appName: nil, windowTitle: nil)
        }
        let title = focusedWindowTitle(pid: app.processIdentifier)
        return ActiveAppContext(
            bundleID: app.bundleIdentifier,
            appName: app.localizedName,
            windowTitle: title
        )
    }

    private static func focusedWindowTitle(pid: pid_t) -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let appElement = AXUIElementCreateApplication(pid)
        var focusedWindow: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedWindow) == .success,
              let windowRef = focusedWindow else {
            return nil
        }
        let windowElement = windowRef as! AXUIElement
        var titleValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(windowElement, kAXTitleAttribute as CFString, &titleValue) == .success,
              let title = titleValue as? String else {
            return nil
        }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
