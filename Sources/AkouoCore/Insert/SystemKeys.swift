import CoreGraphics
import Carbon.HIToolbox

public struct SystemKeys: KeyPosting {
    /// Magic tag stamped onto Akouo's synthetic ⌘C / ⌘V events so `HotkeyMonitor` ignores them
    /// instead of treating them as a user chord that cancels Voice Edit.
    public static let syntheticEventTag: Int64 = 0x414B4F55 // "AKOU"

    public init() {}
    public func postCommandV() {
        postCommand(virtualKey: 9)  // kVK_ANSI_V
    }
    public func postCommandC() {
        postCommand(virtualKey: 8)  // kVK_ANSI_C
    }
    private func postCommand(virtualKey: CGKeyCode) {
        // Use a private event source so physically held modifiers (e.g. Fn / Right Option
        // held during Voice Edit) do not merge into ⌘C / ⌘V.
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: down)
            event?.flags = .maskCommand
            event?.setIntegerValueField(.eventSourceUserData, value: Self.syntheticEventTag)
            event?.post(tap: .cghidEventTap)
        }
    }
}

public struct SystemSecureInput: SecureInputChecking {
    public init() {}
    public func isSecureInputEnabled() -> Bool { IsSecureEventInputEnabled() }
}
