import Foundation

/// One thing that is left on a session's work, as the loose-ends helper lists it: whatever its source (the Mindmap's
/// open items, the ledger's follow-ups, Recall's loose-end cards), each thing once.
public struct SideLooseEnd: Identifiable, Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable, CaseIterable {
        case followUp = "follow-up"
        case reviewThreads = "review threads"
        case redCI = "red CI"
        case savedWork = "saved work"
        case noPR = "no PR"
        case quietPR = "quiet PR"
        case unanswered
        case abandoned
        case later
        case neverTackled = "never tackled"

        /// The kind a Mindmap open item has.
        init(_ kind: MindNode.OpenItem.Kind) {
            switch kind {
            case .followUp: self = .followUp
            case .saved: self = .savedWork
            case .noPR: self = .noPR
            case .stalePR: self = .quietPR
            case .threads: self = .reviewThreads
            case .redCI: self = .redCI
            case .question: self = .unanswered
            case .abandoned: self = .abandoned
            }
        }

        init(_ kind: LooseEnd.Kind) {
            switch kind {
            case .followUp: self = .followUp
            case .reviewThread: self = .reviewThreads
            case .laterNote: self = .later
            }
        }
    }

    /// Where it is kept, so closing it can reach each place.
    public enum Source: Hashable, Sendable {
        /// An open item on a Mindmap node.
        case mindmap(node: String, text: String)
        /// A loose-end card in Recall's store.
        case recall(id: String)
        /// A follow-up in the session's ledger entry.
        case ledger(text: String)
    }

    public var id: String
    public var kind: Kind
    /// What it says, as heed wrote it. Somebody else's words (a review thread) are in `said`, not here.
    public var text: String
    /// What somebody else wrote: fenced wherever it goes to a model.
    public var said: ExternalText?
    /// The PR it is about, `org/repo#number`.
    public var pull: String?
    public var raisedAt: Date?
    public var sources: [Source]

    public init(
        id: String, kind: Kind, text: String, said: ExternalText? = nil, pull: String? = nil, raisedAt: Date? = nil,
        sources: [Source]
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.said = said
        self.pull = pull
        self.raisedAt = raisedAt
        self.sources = sources
    }

    /// What the list shows for it: its text, or what somebody else said.
    public var title: String { said?.display ?? text }

    /// Days since it was raised; nil when that is not known.
    public func days(now: Date) -> Int? {
        raisedAt.map { max(0, Int(now.timeIntervalSince($0) / 86400)) }
    }

    /// `3 days old`, `a week old`; nil when its age is not known or it is new.
    public func ageLine(now: Date) -> String? {
        guard let days = days(now: now), days >= 1 else { return nil }
        if days >= 14 { return "\(days / 7) weeks old" }
        if days >= 7 { return "a week old" }
        return days == 1 ? "a day old" : "\(days) days old"
    }

    /// The key two spellings of one thing share.
    static func key(_ text: String) -> String { CardExtraction.key(text) }
}

/// What the loose-ends helper reads, and in what order: each source once, the oldest and the ones a person wrote
/// down first.
public enum SideLooseEnds {
    /// A loose end this old counts as over a week old.
    public static let weekOld: TimeInterval = 7 * 24 * 3600

    /// Everything left on a session's work.
    /// - Parameters:
    ///   - mind: the open items around the session's work in the Mindmap, each with its node.
    ///   - recall: Recall's open loose ends in the session's org (already through its origin filter).
    ///   - entry: the session's ledger entry; its follow-ups count.
    ///   - session: its id. A Recall card of it belongs to it; one of another session counts when it is about a PR of
    ///     this one, or when it is never tackled: at least a week old and in a component this work touches.
    ///   - pulls: the session's PRs as `org/repo#number`.
    ///   - components: what the work touches, as the ledger names it (`affects`).
    public static func gather(
        mind: [(node: String, item: MindNode.OpenItem)], recall: [LooseEnd], entry: LedgerEntry?, session: String,
        pulls: Set<String>, components: [String], now: Date
    ) -> [SideLooseEnd] {
        var out: [SideLooseEnd] = []
        var byKey: [String: Int] = [:]

        func add(_ end: SideLooseEnd) {
            let key = SideLooseEnd.key(end.text) + "|" + (end.pull ?? "")
            if let at = byKey[key] {
                out[at].sources += end.sources
                out[at].raisedAt = [out[at].raisedAt, end.raisedAt].compactMap(\.self).min()
                if out[at].said == nil { out[at].said = end.said }
                return
            }
            byKey[key] = out.count
            out.append(end)
        }

        for (node, item) in mind where item.resolvedBy == nil {
            add(SideLooseEnd(
                id: id(item.kind.rawValue, item.text), kind: Kind(item.kind), text: item.text,
                pull: pullName(in: item.text, among: pulls), sources: [.mindmap(node: node, text: item.text)]
            ))
        }
        for text in entry?.followUps ?? [] where !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            add(SideLooseEnd(
                id: id("follow-up", text), kind: .followUp, text: text, raisedAt: entry?.summarizedAt,
                sources: [.ledger(text: text)]
            ))
        }
        let mine = Set(components.map(CardExtraction.key))
        for end in recall where end.state == .open {
            let own = end.session == session
            let aboutPull = end.pull.map(pulls.contains) ?? false
            let never = !own && !aboutPull && end.age(now: now) >= weekOld
                && !mine.isDisjoint(with: Set(end.components.map(CardExtraction.key)))
            guard own || aboutPull || never else { continue }
            add(SideLooseEnd(
                id: id(end.kind.rawValue, end.text), kind: never ? .neverTackled : Kind(end.kind),
                text: end.external ? "" : end.text,
                said: end.external ? ExternalText(end.text, source: .thread, author: .unknown) : nil,
                pull: end.pull, raisedAt: end.raisedAt, sources: [.recall(id: end.id)]
            ))
        }
        return out.sorted { left, right in
            switch (left.raisedAt, right.raisedAt) {
            case let (a?, b?) where a != b: a < b
            case (_?, nil): true
            case (nil, _?): false
            default: false
            }
        }
    }

    public typealias Kind = SideLooseEnd.Kind

    /// A stable id: the kind and the words, so one is the same one after the list is read again.
    static func id(_ kind: String, _ text: String) -> String { "le-" + SideLooseEnd.key(kind + text).prefix(40) }

    /// The PR a text names (`name#12`), when it is one of the session's.
    private static func pullName(in text: String, among pulls: Set<String>) -> String? {
        pulls.sorted().first { pull in
            let short = pull.split(separator: "/").last.map(String.init) ?? pull
            return text.contains(short)
        }
    }

    /// How many are over a week old.
    public static func overAWeek(_ ends: [SideLooseEnd], now: Date) -> Int {
        ends.count { ($0.raisedAt.map { now.timeIntervalSince($0) >= weekOld }) ?? false }
    }
}
