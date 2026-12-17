import Foundation

/// Keys written for the session on screen that, pressed from another view, would act on the session Sessions last
/// selected, which nothing on the current view shows. What each does where it is pressed: say what it is for and stop.
public enum SessionKeyGuard {
    public enum Decision: Equatable, Sendable {
        /// The command as it always was.
        case run
        /// Say this, and do nothing else.
        case say(String)
        /// Do nothing and say nothing: a key that moves a focus this view does not have.
        case ignore
    }

    /// Commands that act on the selected session, with no other meaning in any view. `m`, `zz`, `gA`, `gd`, `gl`,
    /// `gI` and `gU`. (`ctrl-o` closes a reader or goes back: it works anywhere.)
    public static let sessionCommands: Set<String> = [
        "session.pin", "session.park", "agent.switch", "overlay.diff", "links.pick", "issue.add", "pr.track",
        "session.handover",
    ]

    /// Chrome that exists only in Sessions: the inspector, the session list and its titles.
    public static let sessionChrome: Set<String> = ["inspector.toggle", "sidebar.toggle", "sidebar.titles"]

    /// Moves between a session's panes, where only Sessions has panes (`h`, `l`, ctrl-w h/l/j/k).
    public static let paneMoves: Set<String> = ["pane.left", "pane.right", "pane.up", "pane.down"]

    /// The views that show a session: Sessions, and the trace drawn under its tab.
    static let sessionViews: Set<String> = ["sessions", "trace"]

    /// Whether `decide` has anything to say about this command: every key press asks, so the rest costs one lookup.
    public static func watches(_ command: String) -> Bool {
        sessionCommands.contains(command) || sessionChrome.contains(command) || paneMoves.contains(command)
    }

    /// `view` is the `AppView` raw value. `key` is what the command's key reads as ("m"); `sessionsKey` is the key that
    /// goes to Sessions ("gs"). `overlayOpen`: the diff or another overlay is up, which a key closes wherever it is.
    /// `targeted`: a click named the thing to act on (a right-click on a session), so no hidden selection is read.
    public static func decide(
        command: String, view: String, key: String?, sessionsKey: String?, overlayOpen: Bool = false,
        targeted: Bool = false
    ) -> Decision {
        guard !targeted, !sessionViews.contains(view) else { return .run }
        if paneMoves.contains(command) {
            // Browse's rail, list and reader have no focus to move: a key moved a hidden session's panes instead.
            return view == "browse" ? .ignore : .run
        }
        if command == "overlay.diff", overlayOpen { return .run }
        let guarded = sessionCommands.contains(command) || sessionChrome.contains(command)
        guard guarded else { return .run }
        let word = key ?? command
        let goTo = sessionsKey.map { ": \($0)" } ?? ""
        if sessionChrome.contains(command) { return .say("\(word) is for Sessions' own chrome\(goTo)") }
        return .say("\(word) works on a session\(goTo)")
    }
}
