import Foundation

/// What a repo's "How we work" tab shows, as plain values: the notes with when and why, what is noticed and how close
/// it is, and exactly what agents read. The view draws it and holds nothing of its own.
public struct NotesPage: Equatable, Sendable {
    public struct Row: Identifiable, Equatable, Sendable {
        public var id: String
        public var text: String
        /// `Added by heed Dec 1 · seen in 14 sessions`, or `You wrote this one`.
        public var byline: String
        public var audience: Note.Audience
        public var isOn: Bool
        /// The repos it is read in, when it is more than this one.
        public var repos: [String]

        public var audienceLabel: String { audience == .everyAgent ? "All agents" : "Claude only" }
    }

    public struct Noticed: Identifiable, Equatable, Sendable {
        public var id: String
        public var sentence: String
        public var seen: Int
        public var of: Int

        public var progress: String { "\(min(seen, of)) of \(of)" }
        public var fraction: Double { of <= 0 ? 1 : min(1, Double(seen) / Double(of)) }
    }

    public var repo: String
    public var rows: [Row]
    public var noticed: [Noticed]
    /// The lines of `CLAUDE.local.md` as Claude reads it.
    public var reading: [String]
    public var settings: NotesSettings

    /// Rows in the cursor's order: the notes, then what is noticed.
    public var count: Int { rows.count + noticed.count }

    public static func make(
        _ repoNotes: RepoNotes, settings: NotesSettings, importsAgents: Bool, calendar: Calendar = .current
    ) -> NotesPage {
        let rows = repoNotes.active.sorted { $0.addedAt > $1.addedAt }.map { note in
            Row(
                id: note.id, text: note.text, byline: byline(note, calendar: calendar), audience: note.audience,
                isOn: note.isOn, repos: note.repos.filter { $0 != repoNotes.repo }
            )
        }
        let noticed = repoNotes.candidates
            .filter { $0.noteID == nil && !$0.declined }
            .sorted { ($0.closeness(after: settings.afterSessions), $0.lastAt) > (
                $1.closeness(after: settings.afterSessions),
                $1.lastAt
            ) }
            .map { Noticed(id: $0.id, sentence: $0.sentence, seen: $0.sessions.count, of: settings.afterSessions) }
        let on = repoNotes.active.filter(\.isOn)
        let reading = on.isEmpty ? [] : [NotesDelivery.fileName] + (importsAgents ? ["@AGENTS.md"] : [])
            + on.map { "- " + NoteWords.line($0.text, limit: 200) }
        return NotesPage(repo: repoNotes.repo, rows: rows, noticed: noticed, reading: reading, settings: settings)
    }

    /// `Dec 1`.
    public static func day(_ date: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }

    static func byline(_ note: Note, calendar: Calendar) -> String {
        switch note.origin {
        case .you: "You wrote this one"
        case .heed:
            "Added by heed \(day(note.addedAt, calendar: calendar))"
                +
                (note.sessions
                    .isEmpty ? "" : " · seen in \(note.sessions.count) session\(note.sessions.count == 1 ? "" : "s")")
        }
    }

    /// Under "Where it came from" in the edit sheet.
    public static func origin(_ note: Note, calendar: Calendar = .current) -> String {
        let count = note.sessions.count
        guard note.origin == .heed,
              count > 0 else { return "You wrote this on \(day(note.addedAt, calendar: calendar))" }
        return "\(count) session\(count == 1 ? "" : "s"), last on \(day(note.addedAt, calendar: calendar))"
    }

    /// The card in the right rail when heed added a note.
    public static func addedLine(_ note: Note) -> String {
        let count = note.sessions.count
        return count == 0 ? note.text : "\(note.text) · seen in \(count) session\(count == 1 ? "" : "s")"
    }
}

/// Where a session's notes are delivered: each worktree path gets the notes of its own repo, or of all of the session's
/// repos when the two lists do not pair up.
public enum NotesTargets {
    public static func pairs(repos: [String], paths: [String]) -> [(path: String, repos: [String])] {
        paths.enumerated().map { index, path in
            (path, repos.count == paths.count ? [repos[index]] : repos)
        }
    }
}
