import Foundation

/// The timeline popout: a spine of what happened to a session (it started, each version of its summary was written, a
/// PR merged) and, for the version picked, What, Why, Affects and How with what changed since the version before it
/// marked. Pure. Board `rail-timeline`.
public enum RailTimeline {
    public enum Kind: Equatable, Sendable {
        case started
        case version(Int)
        case pull(PullRef)
        case merged(PullRef)
        case closed(PullRef)
    }

    public struct Event: Equatable, Sendable, Identifiable {
        public var id: String
        public var at: Date
        public var kind: Kind
        public var title: String
        public var detail: String?
        /// Which of what, why, how and affects this version changed: `+ What`, `+ Affects 2`.
        public var chips: [String]

        public var version: Int? {
            if case let .version(index) = kind { index } else { nil }
        }
    }

    /// The spine, oldest first. `versions` are the ledger's, oldest first; `pulls` the PRs the session tracks as heed
    /// last read them (a merged or closed one is an event at its last update).
    public static func spine(session: Session, versions: [LedgerVersion], pulls: [PullRequest]) -> [Event] {
        var events = [Event(
            id: "started", at: session.createdAt, kind: .started, title: "Session started",
            detail: startedDetail(session),
            chips: []
        )]
        var previous: LedgerEntry?
        for (index, version) in versions.enumerated() {
            let change = LedgerVersioning.change(from: previous, to: version.entry)
            events.append(Event(
                id: "v\(index)", at: version.writtenAt, kind: .version(index),
                title: versionTitle(index: index, version: version),
                detail: version.entry.what ?? version.entry.title, chips: chips(change, first: index == 0)
            ))
            previous = version.entry
        }
        for pull in pulls {
            switch pull.state {
            case .merged:
                events.append(Event(
                    id: "m\(pull.ref)", at: pull.updatedAt, kind: .merged(pull.ref), title: "Merged",
                    detail: "\(pull.ref.repo.name) #\(pull.ref.number) · \(pull.title)", chips: []
                ))
            case .closed:
                events.append(Event(
                    id: "c\(pull.ref)", at: pull.updatedAt, kind: .closed(pull.ref), title: "Closed",
                    detail: "\(pull.ref.repo.name) #\(pull.ref.number) · \(pull.title)", chips: []
                ))
            case .open: break
            }
        }
        return events.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map(\.element)
    }

    private static func startedDetail(_ session: Session) -> String? {
        let prompt = session.prompt.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let trimmed = PromptExcerpt.line(prompt.trimmingCharacters(in: .whitespaces))
        guard !trimmed.isEmpty else { return nil }
        return trimmed.count > 90 ? String(trimmed.prefix(89)) + "…" : trimmed
    }

    /// `v2 · PR merged`, `v1 · first plan`.
    static func versionTitle(index: Int, version: LedgerVersion) -> String {
        let trigger = version.trigger.flatMap { $0.isEmpty ? nil : $0 }
        return "v\(index + 1) · " + (index == 0 && trigger == nil ? "first version" : trigger ?? "written")
    }

    private static func chips(_ change: LedgerVersionChange, first: Bool) -> [String] {
        if first { return [] }
        var out: [String] = []
        if change.titleTo != nil { out.append("Title") }
        if change.summaryChanged { out.append("Summary") }
        if change.whatChanged { out.append("What changed") }
        if change.whyChanged { out.append("Why changed") }
        if change.howChanged { out.append("How changed") }
        let affects = change.affectsAdded.count + change.affectsRemoved.count
        if affects > 0 { out.append("Affects \(affects)") }
        return out
    }

    /// The picked version in full.
    public struct Detail: Equatable, Sendable {
        public var label: String
        public var writtenAt: Date
        public var trigger: String?
        public var what: String?
        public var why: String?
        public var how: String?
        public var legacy: String?
        /// The components, each marked when this version added it.
        public var affects: [(name: String, added: Bool)]
        /// `Changed from v1: "…"`: the What it replaced, when What changed.
        public var whatWas: String?
        public var whyChanged: Bool
        public var howChanged: Bool
        public var removed: [String]
        public var isFirst: Bool
        public var previousLabel: String?

        public static func == (lhs: Detail, rhs: Detail) -> Bool {
            lhs.label == rhs.label && lhs.writtenAt == rhs.writtenAt && lhs.what == rhs.what && lhs.why == rhs.why
                && lhs.how == rhs.how && lhs.legacy == rhs.legacy && lhs.affects.map(\.name) == rhs.affects.map(\.name)
                && lhs.affects.map(\.added) == rhs.affects.map(\.added) && lhs.whatWas == rhs.whatWas
                && lhs.whyChanged == rhs.whyChanged && lhs.howChanged == rhs.howChanged && lhs.removed == rhs.removed
        }
    }

    /// The version at `index` (clamped) of `versions`; nil with none.
    public static func detail(of versions: [LedgerVersion], at index: Int) -> Detail? {
        guard !versions.isEmpty else { return nil }
        let at = min(max(index, 0), versions.count - 1)
        let version = versions[at]
        let before = at > 0 ? versions[at - 1].entry : nil
        let change = LedgerVersioning.change(from: before, to: version.entry)
        func text(_ value: String?) -> String? {
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
            return value
        }
        let entry = version.entry
        return Detail(
            label: versionTitle(index: at, version: version), writtenAt: version.writtenAt, trigger: version.trigger,
            what: text(entry.what), why: text(entry.why), how: text(entry.how),
            legacy: text(entry.what) == nil ? text(entry.summary) : nil,
            affects: (entry.affects ?? []).map { ($0, change.affectsAdded.contains($0)) },
            whatWas: change.whatChanged ? text(before?.what ?? before?.summary) : nil,
            whyChanged: change.whyChanged, howChanged: change.howChanged, removed: change.affectsRemoved,
            isFirst: before == nil, previousLabel: at > 0 ? "v\(at)" : nil
        )
    }

    /// The version the picked spine event shows: a version event its own; any other the latest at or before it.
    public static func version(for event: Event, in events: [Event]) -> Int? {
        if let own = event.version { return own }
        guard let index = events.firstIndex(where: { $0.id == event.id }) else { return nil }
        return events[...index].compactMap(\.version).last ?? events.compactMap(\.version).first
    }

    /// The version `delta` from `index`, stopping at the ends.
    public static func step(_ index: Int, by delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(index + delta, 0), count - 1)
    }
}

public extension RailTimeline.Detail {
    /// The version as plain text, for Copy as text: its label, then What, Why, Affects and How.
    var text: String {
        var lines = [label]
        if let what { lines += ["", "What", what] }
        if let whatWas { lines.append("Changed from \(previousLabel ?? "the version before"): \"\(whatWas)\"") }
        if let why { lines += ["", "Why", why] }
        if !affects.isEmpty {
            lines += ["", "Affects", affects.map { $0.added ? "+ \($0.name)" : $0.name }.joined(separator: ", ")]
        }
        if let how { lines += ["", "How", how] }
        if what == nil, let legacy { lines += ["", legacy] }
        return lines.joined(separator: "\n")
    }
}
