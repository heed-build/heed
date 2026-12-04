import Foundation

public enum LooseEndState: String, Codable, Hashable, Sendable {
    case open, tackled, dropped
}

/// Something said would be done and was not yet: a ledger follow-up, a review thread left open, a "later" you wrote.
public struct LooseEnd: Identifiable, Hashable, Sendable {
    public enum Kind: String, Codable, Hashable, Sendable {
        case followUp = "follow-up"
        case reviewThread = "review thread"
        case laterNote = "later"
    }

    public var id: String
    public var kind: Kind
    public var text: String
    public var components: [String]
    public var session: String?
    /// The PR it is about, `org/repo#number`, when it has one.
    public var pull: String?
    public var raisedAt: Date
    public var state: LooseEndState
    public var closedAt: Date?
    /// The session that tackled it.
    public var closedBy: String?
    public var origin: RecallOrigin
    /// Somebody else wrote it (a review thread): whoever reads it back fences it.
    public var external: Bool

    public func age(now: Date) -> TimeInterval { max(0, now.timeIntervalSince(raisedAt)) }
}

/// A loose end and what has happened around it since: the Never tackled lens.
public struct NeverTackled: Hashable, Sendable {
    public var end: LooseEnd
    public var days: Int
    /// Sessions and merged PRs that touched its components since it was raised.
    public var sessionsSince: Int
    public var pullsSince: Int
}

/// An open review thread of a PR.
public struct OpenThread: Hashable, Sendable {
    public var id: String
    public var pull: String
    public var text: String
    public var at: Date

    public init(id: String, pull: String, text: String, at: Date) {
        self.id = id
        self.pull = pull
        self.text = text
        self.at = at
    }
}

/// What a loose end is looked for in, and matched against. Pure.
public enum RecallLooseEnds {
    /// What a later session says of itself, for deciding whether it addressed a loose end.
    public struct Record: Hashable, Sendable {
        public var session: String
        public var at: Date
        public var text: String
        public var components: Set<String>
        public var pulls: Set<String>

        public init(session: String, at: Date, text: String, components: Set<String>, pulls: Set<String>) {
            self.session = session
            self.at = at
            self.text = text
            self.components = components
            self.pulls = pulls
        }

        public init(_ entry: LedgerEntry, at: Date) {
            self.init(
                session: entry.id, at: at,
                text: ([entry.title, entry.what, entry.how].compactMap(\.self) + entry.decisions)
                    .joined(separator: " "),
                components: Set((entry.affects ?? []).map(CardExtraction.key)),
                pulls: Set(entry.pulls.map(\.description))
            )
        }
    }

    /// Phrases of yours that put something off. Only your own words are read: text others wrote never makes one.
    static let laterPhrases = [
        "later", "come back to", "get back to", "get to that", "follow up", "follow-up", "another time",
        "not now", "next time", "todo", "to do later", "park this", "park that", "for now",
    ]

    /// The sentences of `yourMessages` that put something off.
    public static func laterNotes(in yourMessages: [String]) -> [String] {
        var out: [String] = []
        for message in yourMessages {
            let sentences = message.split(whereSeparator: { ".!?\n".contains($0) })
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.count >= 12 }
            for sentence in sentences {
                let lower = sentence.lowercased()
                if laterPhrases.contains(where: { lower.contains($0) }),
                   !out.contains(sentence) { out.append(sentence) }
            }
        }
        return out
    }

    /// Every word of `text` that carries meaning.
    static func words(_ text: String) -> Set<String> {
        let stop: Set<String> = [
            "the", "a", "an", "and", "or", "to", "of", "in", "on", "for", "with", "is", "are", "be", "we", "it", "this",
            "that", "should", "need", "needs", "later", "also", "add", "do", "so", "as", "at", "by", "from", "not",
            "now",
        ]
        return Set(text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
            .filter { $0.count > 2 && !stop.contains($0) }.map(stem))
    }

    private static func stem(_ word: String) -> String {
        for suffix in ["ing", "ed", "es", "s"] where word.hasSuffix(suffix) && word.count > suffix.count + 3 {
            return String(word.dropLast(suffix.count))
        }
        return word
    }

    /// Whether `record` closes the loose end: it came later, from another session, and either links the PR the loose
    /// end
    /// is about, or covers most of what the loose end says in a component the loose end names (without a component, it
    /// must cover nearly all of it).
    public static func addresses(
        text: String, components: Set<String>, pull: String?, raisedAt: Date, session: String?, by record: Record
    ) -> Bool {
        guard record.session != session, record.at > raisedAt else { return false }
        if let pull, record.pulls.contains(pull) { return true }
        let wanted = words(text)
        guard wanted.count >= 2 else { return false }
        let covered = Double(wanted.intersection(words(record.text)).count) / Double(wanted.count)
        if components.isEmpty { return covered >= 0.8 }
        return !components.isDisjoint(with: record.components) && covered >= 0.6
    }

    /// A loose end's id: the same words in the same session are one.
    static func id(kind: LooseEnd.Kind, text: String, scope: String) -> String {
        CardExtraction.id(text: kind.rawValue + text, scope: scope).replacingOccurrences(of: "card-", with: "end-")
    }
}
