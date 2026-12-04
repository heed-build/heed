import Foundation

/// One piece of remembered text, before it is indexed: what it is, which session and repos it is about, and the
/// words. It carries no origin: the index works that out from the repos, so a caller cannot forget it or set it.
public struct RecallDocument: Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Hashable, Sendable {
        case ledgerVersion = "ledger"
        case timeline
        case pull
        case issue
        case personaTalk = "persona"
        case helperTalk = "helper"
        /// A decision card, or a loose end (`RecallIndex+Cards`).
        case card
        case looseEnd = "loose-end"
    }

    /// Stable per piece of text, so indexing it again replaces it: `ledger:<session>@<time>`, `pull:org/name#12`.
    public var id: String
    public var kind: Kind
    public var session: String?
    /// The `org/name` of each repo the text is about; none for a chat outside a repo.
    public var repos: [String]
    public var title: String
    public var body: String
    public var at: Date
    /// Somebody else wrote it (PR and issue text): whoever reads it back fences it as external text.
    public var external: Bool

    public init(
        id: String, kind: Kind, session: String? = nil, repos: [String] = [], title: String, body: String = "",
        at: Date, external: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.session = session
        self.repos = repos
        self.title = title
        self.body = body
        self.at = at
        self.external = external
    }
}

/// How each source of memory becomes documents. Pure: nothing here reads a file or the network.
public enum RecallDocuments {
    /// A ledger version: its title and everything it says (what, why, how, affects, decisions, follow-ups).
    public static func of(_ version: LedgerVersion) -> RecallDocument {
        let entry = version.entry
        var parts: [String] = []
        if entry.isStructured {
            parts += [entry.what, entry.why, entry.how].compactMap(\.self)
        } else if let summary = entry.summary {
            parts.append(summary)
        }
        parts += (entry.affects ?? []).map { "Affects: \($0)" }
        parts += entry.decisions.map { "Decision: \($0)" }
        parts += entry.followUps.map { "Follow-up: \($0)" }
        return RecallDocument(
            id: "ledger:\(version.id)", kind: .ledgerVersion, session: version.session, repos: entry.repos,
            title: entry.title, body: parts.filter { !$0.isEmpty }.joined(separator: "\n"), at: version.writtenAt
        )
    }

    /// A timeline line. Its repo is the one it is about; the line under it is what happened.
    public static func of(_ item: TimelineItem) -> RecallDocument {
        RecallDocument(
            id: "timeline:\(item.id)", kind: .timeline, session: item.session, repos: item.repo.map { [$0] } ?? [],
            title: item.lead.isEmpty ? item.name : "\(item.lead) \(item.name)",
            body: [item.detail, item.badge].filter { !$0.isEmpty }.joined(separator: " "), at: item.at
        )
    }

    /// A PR's title and description, as its author wrote them.
    public static func of(_ detail: PullDetail) -> RecallDocument {
        RecallDocument(
            id: "pull:\(detail.ref.description)", kind: .pull, repos: [detail.ref.repo.slug],
            title: detail.title.display, body: detail.body.display, at: detail.fetchedAt, external: true
        )
    }

    public static func of(_ issue: Issue) -> RecallDocument {
        RecallDocument(
            id: "issue:\(issue.id)", kind: .issue, repos: [issue.repo.slug], title: issue.titleText.display,
            body: issue.bodyText.display, at: issue.updatedAt, external: true
        )
    }

    /// What you and a persona or a helper said to each other in a session. Your own words and the model's, not
    /// external text.
    public static func talk(
        _ kind: RecallDocument.Kind, id: String, session: String, repos: [String], title: String, text: String,
        at: Date
    ) -> RecallDocument {
        precondition(kind == .personaTalk || kind == .helperTalk, "a talk is a persona's or a helper's")
        return RecallDocument(
            id: "\(kind.rawValue):\(id)", kind: kind, session: session, repos: repos, title: title, body: text, at: at
        )
    }
}
