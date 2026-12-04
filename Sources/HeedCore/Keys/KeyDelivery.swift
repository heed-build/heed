/// Who may receive a key the app did not use itself. The key router swallows every key the mode engine does not hand
/// to a terminal, but a few paths let a key continue to whatever has the keyboard (a text field that owns it, a ⌘
/// shortcut the menu answers). A terminal must never be at the end of one of those outside INSERT: the status card
/// says NORMAL, so a typed `o` is a command, not text for the agent.
public enum KeyDelivery {
    /// What holds the window's first responder.
    public enum Responder: Equatable, Sendable {
        case terminal
        case textField
        case other
    }

    /// True when a key the app left unused may go on to `responder`. Only INSERT sends keys to a terminal.
    public static func mayReach(_ responder: Responder, mode: Mode) -> Bool {
        responder != .terminal || mode == .insert
    }

    /// The router's answer for a key the app left unused: pass it on, or swallow it because the mode and the
    /// keyboard's holder disagree. `disagrees` is true for the second, so the app can say so.
    public static func resolve(_ responder: Responder, mode: Mode) -> (passes: Bool, disagrees: Bool) {
        let passes = mayReach(responder, mode: mode)
        return (passes, !passes)
    }

    /// True when the terminal holding the keyboard should let go: it is the first responder and the mode is not INSERT.
    public static func shouldRelease(_ responder: Responder, mode: Mode) -> Bool {
        responder == .terminal && mode != .insert
    }
}
