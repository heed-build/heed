import Foundation
import HeedCore
import Observation

/// What the app holds for "How we work here": each repo's notes as last read, the tab's cursor, the edit sheet, and the
/// notes heed just added (the rail's card). The notes themselves live in `NotesBook`; this is what the views read.
@MainActor @Observable
final class NotesModel {
    /// The edit sheet. A new note (`noteID` nil) or one being changed.
    struct Sheet: Equatable {
        var noteID: String?
        var repo: String
        var box: EditableText
        var repos: [String]
        var audience: Note.Audience
        /// Keys type into the sentence (INSERT); off, they pick the audience and the repos.
        var typing = true
        /// The other repos of the org are listed to add, each with the digit that toggles it.
        var expanded = false
        var others: [String] = []
        /// `14 sessions, last on Dec 1`.
        var origin: String?
    }

    /// A note heed added, for the right rail's card until you act on it or dismiss it.
    struct Added: Identifiable, Equatable {
        let id: String
        let repo: String
        let line: String
        /// The note's own words, and how many sessions showed the pattern (0 for a note you wrote).
        var text = ""
        var sessions = 0
        let at: Date

        /// What the card says; a dismissal holds only while it is the same (it was seen in one more session: new card).
        var fingerprint: String { RailCardDismissals.fingerprint(id, line) }
    }

    @ObservationIgnored let book: NotesBook
    /// Each repo's notes as last read; the page is made from them.
    private(set) var cache: [String: RepoNotes] = [:]
    /// Whether the notes of a repo start with `@AGENTS.md` where heed creates the file.
    private(set) var importsAgents: [String: Bool] = [:]
    /// The cursor on the tab: the notes, then what is noticed.
    var cursor = 0
    var sheet: Sheet?
    private(set) var added: [Added] = []
    /// What other agents are told at launch, by repo.
    @ObservationIgnored var briefs: [String: String] = [:]
    /// What heed typed to a session (a prefix of each), so a prompt it sent is never taken for yours.
    @ObservationIgnored private var heedTyped: [String: [String]] = [:]
    @ObservationIgnored private var skipNext: [String: Int] = [:]

    init(book: NotesBook = NotesBook()) { self.book = book }

    // MARK: Cache

    func keep(_ notes: RepoNotes, importsAgents: Bool? = nil) {
        cache[notes.repo] = notes
        if let importsAgents { self.importsAgents[notes.repo] = importsAgents }
    }

    func notes(of repo: String) -> RepoNotes? { cache[repo] }

    // MARK: The rail's card

    func announce(_ notes: [Note], in repo: String) {
        for note in notes where !added.contains(where: { $0.id == note.id }) {
            added.append(Added(
                id: note.id, repo: repo, line: NotesPage.addedLine(note), text: note.text,
                sessions: note.sessions.count,
                at: note.addedAt
            ))
        }
        if added.count > 5 { added.removeFirst(added.count - 5) }
    }

    func dismiss(_ id: String) { added.removeAll { $0.id == id } }

    /// The note to show in the card for a session in `repos`: the newest one added in the last two days.
    func card(for repos: [String], now: Date, hiding hidden: (Added) -> Bool = { _ in false }) -> Added? {
        added.last { repos.contains($0.repo) && now.timeIntervalSince($0.at) < 2 * 86400 && !hidden($0) }
    }

    // MARK: What heed typed

    private static let prefixLength = 60

    private static func prefix(_ text: String) -> String {
        String(text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(prefixLength))
    }

    func heedTyped(_ text: String, session: String) {
        var list = heedTyped[session] ?? []
        list.append(Self.prefix(text))
        heedTyped[session] = Array(list.suffix(40))
    }

    /// The next prompt a session's agent reports is heed's (a handoff or a promotion's first message), whatever it
    /// says.
    func skipNextPrompt(session: String) { skipNext[session, default: 0] += 1 }

    /// Whether the prompt a hook reported is one heed typed or sent.
    func isHeeds(_ prompt: String, session: String) -> Bool {
        if let skip = skipNext[session], skip > 0 {
            skipNext[session] = skip - 1
            return true
        }
        let key = Self.prefix(prompt)
        return heedTyped[session]?.contains(key) == true
    }
}
