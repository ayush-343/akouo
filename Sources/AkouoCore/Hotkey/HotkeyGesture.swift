import Foundation

/// Raw input from the global hotkey (Fn) and the Escape key.
public enum HotkeyEvent: Equatable {
    case down(at: TimeInterval)
    case up(at: TimeInterval)
    case escape
    /// Another key was pressed while the trigger is held (a shortcut such as Fn+Delete).
    case chord
}

/// What the dictation session should do in response to a hotkey event.
public enum HotkeyAction: Equatable {
    case arm
    case finish
    case discard
    case startHandsFree
    case cancel
}

/// Turns raw Fn down/up events into dictation actions.
///
/// Hold-to-talk: a press of at least `minHold` finishes the recording; a shorter
/// press discards it. Two short presses in quick succession start hands-free
/// recording, which ends on the next press.
public struct HotkeyGesture {
    private enum State {
        case idle
        /// Key is held; recording was armed at `downAt`.
        case held(downAt: TimeInterval)
        /// Recording continues without the key held; the next press finishes it.
        case handsFree
        /// Recording has ended or was cancelled; swallow the pending key-up.
        case ignoringUp
    }

    private let minHold: TimeInterval
    private let doubleTapWindow: TimeInterval
    private var state: State = .idle
    /// Time of the key-up that discarded the last short tap, for double-tap detection.
    private var lastDiscardUp: TimeInterval?

    public init(minHold: TimeInterval = 0.25, doubleTapWindow: TimeInterval = 0.30) {
        self.minHold = minHold
        self.doubleTapWindow = doubleTapWindow
    }

    /// Returns the gesture to idle, e.g. when the session stopped without a hotkey action.
    public mutating func reset() {
        state = .idle
        lastDiscardUp = nil
    }

    public mutating func handle(_ event: HotkeyEvent) -> HotkeyAction? {
        switch (state, event) {
        case (.idle, .down(let at)):
            state = .held(downAt: at)
            return .arm

        case (.held(let downAt), .up(let at)):
            if at - downAt >= minHold {
                state = .idle
                lastDiscardUp = nil
                return .finish
            }
            if let previousUp = lastDiscardUp, downAt - previousUp <= doubleTapWindow {
                state = .handsFree
                lastDiscardUp = nil
                return .startHandsFree
            }
            state = .idle
            lastDiscardUp = at
            return .discard

        case (.handsFree, .down):
            state = .ignoringUp
            return .finish

        case (.ignoringUp, .down(let at)):
            state = .held(downAt: at)
            return .arm

        case (.ignoringUp, .up):
            state = .idle
            return nil

        case (.held, .escape), (.held, .chord):
            state = .ignoringUp
            lastDiscardUp = nil
            return .cancel

        case (.handsFree, .escape):
            state = .idle
            lastDiscardUp = nil
            return .cancel

        default:
            return nil
        }
    }
}
