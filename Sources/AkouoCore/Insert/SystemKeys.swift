import CoreGraphics
import Carbon.HIToolbox

public struct SystemKeys: KeyPosting {
    public init() {}
    public func postCommandV() {
        postCommand(virtualKey: 9)  // kVK_ANSI_V
    }
    public func postCommandC() {
        postCommand(virtualKey: 8)  // kVK_ANSI_C
    }
    private func postCommand(virtualKey: CGKeyCode) {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: virtualKey, keyDown: down)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }
}

public struct SystemSecureInput: SecureInputChecking {
    public init() {}
    public func isSecureInputEnabled() -> Bool { IsSecureEventInputEnabled() }
}
