import CoreGraphics
import Carbon.HIToolbox

public struct SystemKeys: KeyPosting {
    public init() {}
    public func postCommandV() {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: down)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }
}

public struct SystemSecureInput: SecureInputChecking {
    public init() {}
    public func isSecureInputEnabled() -> Bool { IsSecureEventInputEnabled() }
}
