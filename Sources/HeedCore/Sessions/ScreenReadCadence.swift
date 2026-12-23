import Foundation

/// How often a session's pane is read to guess its state from the screen. The reader ticks once a second; a session
/// the user is looking at, or one that is working (whose end, a question or a limit is what the guess is for), is read
/// every tick. An idle session that is not on screen changes rarely and nobody is watching it, so it is read every
/// `hiddenEvery` ticks: its guess is a few seconds late, nothing else changes. Each hidden session has its own phase
/// (`offset`), so they do not all fall due on the same tick.
public enum ScreenReadCadence {
    /// Ticks (seconds) between reads of a session that is neither on screen nor working.
    public static let hiddenEvery = 5

    public static func isDue(tick: Int, offset: Int, onScreen: Bool, working: Bool) -> Bool {
        if onScreen || working { return true }
        return (tick &+ offset) % hiddenEvery == 0
    }

    /// A stable phase for a session id (not `hashValue`, which differs per launch).
    public static func offset(for id: String) -> Int {
        id.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0xFFFF }
    }
}
