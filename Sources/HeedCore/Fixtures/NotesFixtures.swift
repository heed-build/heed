import Foundation

/// "How we work here" in the fake world, for the shots, the tutor and tests: the docs-toolkit repo's four notes and one
/// pattern still being noticed. Invented sentences; days are relative to `Clock.now`.
public enum NotesFixtures {
    static func days(_ value: Double) -> Date { Clock.now.addingTimeInterval(-value * 86400) }

    public static let repo = "acme/docs-toolkit"

    public static func sessions(_ count: Int) -> [String] { (1 ... count).map { "fixture-session-\($0)" } }

    public static var docsToolkit: RepoNotes {
        var notes = RepoNotes(repo: repo)
        notes.notes = [
            Note(
                id: "note-tests", text: "Run the tests before pushing.", repos: [repo], origin: .heed,
                addedAt: days(12),
                sessions: sessions(14), why: "You typed this in 14 sessions."
            ),
            Note(
                id: "note-squash", text: "Squash merge when checks are green.", repos: [repo], origin: .heed,
                addedAt: days(19), sessions: sessions(9), why: "You gave this answer in 9 sessions."
            ),
            Note(
                id: "note-lockfile", text: "Install packages from the lockfile.", repos: [repo], origin: .heed,
                addedAt: days(31), sessions: sessions(6), why: "You made this point in reviews in 6 sessions."
            ),
            Note(
                id: "note-fixture", text: "Write a fixture before redirect work.", repos: [repo, "acme/ingest"],
                audience: .claudeOnly, origin: .you, addedAt: days(40)
            ),
        ]
        notes.candidates = [
            NoteCandidate(
                id: "noticed-format", kind: .prompt, repo: repo, tokens: ["commit", "dotnet", "format"], answer: "",
                sentence: "Run dotnet format before committing.", sessions: sessions(2), firstAt: days(5),
                lastAt: days(1)
            ),
        ]
        return notes
    }

    /// The note heed just added, for the right rail's card.
    public static var justAdded: Note {
        Note(
            id: "note-just", text: "Run the tests before pushing", repos: [repo], origin: .heed, addedAt: Clock.now,
            sessions: sessions(3), why: "You typed this in 3 sessions."
        )
    }
}
