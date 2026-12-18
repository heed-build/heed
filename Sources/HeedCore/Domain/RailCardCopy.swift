import Foundation

/// The titles of the right rail's advisory cards. Each title is the summary: it says what happened and carries the key
/// fact, so the card reads at a glance. Kept apart from the views so the words are tested, including the counts.
public enum RailCardCopy {
    public static let undoesTitle = "This change undoes a decision"

    /// "Heed added a note from 3 sessions"; a note you wrote yourself has no sessions.
    public static func noteTitle(sessions: Int) -> String {
        sessions <= 0 ? "Heed added a note for you" : "Heed added a note from \(sessions) session\(sessions == 1 ? "" : "s")"
    }

    public static let dismissUndoesTitle = "Dismiss: hide this for this session"
    public static let dismissNoteTitle = "Dismiss: hide this for this session"
}
