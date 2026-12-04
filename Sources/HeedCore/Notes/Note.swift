import Foundation

/// `[notes]`: whether heed adds "How we work here" notes by itself, and after how many sessions.
public struct NotesSettings: Equatable, Sendable {
    /// Heed adds a note once a pattern was seen in `afterSessions` sessions (`[notes] auto_add`). Off: patterns stay
    /// noticed, and you add them.
    public var autoAdd = true
    /// How many different sessions show a pattern before it becomes a note (`[notes] after_sessions`).
    public var afterSessions = 3

    public static let sessionRange = 2 ... 20

    public init(autoAdd: Bool = true, afterSessions: Int = 3) {
        self.autoAdd = autoAdd
        self.afterSessions = afterSessions
    }
}

/// One line of "How we work here": how this repo's work is done, in your words. Context for an agent, never a
/// permission.
public struct Note: Identifiable, Hashable, Sendable, Codable {
    public enum Audience: String, Sendable, Codable, CaseIterable {
        /// Every agent heed starts reads it.
        case everyAgent = "every_agent"
        /// Only Claude reads it (it lands in `CLAUDE.local.md` and nowhere else).
        case claudeOnly = "claude_only"
    }

    public enum Origin: String, Sendable, Codable {
        /// Heed saw the pattern and added the note.
        case heed
        /// You wrote it.
        case you
    }

    public var id: String
    public var text: String
    /// The repos (`org/name`) whose agents read it.
    public var repos: [String]
    public var audience: Audience
    public var origin: Origin
    public var addedAt: Date
    /// The sessions the pattern was seen in; empty for a note you wrote.
    public var sessions: [String]
    /// What was seen, as a short line for the "why" under the note.
    public var why: String
    /// Set when you removed it: kept, so heed does not add the same pattern again.
    public var removedAt: Date?
    /// Set when you switched it off: the note stays on the page, and no agent reads it.
    public var pausedAt: Date?

    public var isActive: Bool { removedAt == nil }
    /// Whether agents read it: not removed, not switched off.
    public var isOn: Bool { removedAt == nil && pausedAt == nil }

    public init(
        id: String = UUID().uuidString, text: String, repos: [String], audience: Audience = .everyAgent,
        origin: Origin, addedAt: Date, sessions: [String] = [], why: String = "", removedAt: Date? = nil,
        pausedAt: Date? = nil
    ) {
        self.pausedAt = pausedAt
        self.id = id
        self.text = text
        self.repos = repos
        self.audience = audience
        self.origin = origin
        self.addedAt = addedAt
        self.sessions = sessions
        self.why = why
        self.removedAt = removedAt
    }
}

/// A pattern heed has noticed and not yet turned into a note (or never will, once you removed the note).
public struct NoteCandidate: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var kind: NoteSignal.Kind
    public var repo: String
    /// The words the pattern is matched on, sorted.
    public var tokens: [String]
    /// For an answer, the normalised answer; empty otherwise.
    public var answer: String
    /// The note it would become.
    public var sentence: String
    public var sessions: [String]
    public var firstAt: Date
    public var lastAt: Date
    /// The note this became, once it did.
    public var noteID: String?
    /// You removed that note: never add it again.
    public var declined = false

    /// How close it is to becoming a note, 0 ... 1.
    public func closeness(after: Int) -> Double { min(1, Double(sessions.count) / Double(max(after, 1))) }
}
