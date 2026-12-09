import Foundation

/// For you: the work that comes to you, as ordinary Browse queries over what is checked out. Each entry is one or more
/// GitHub searches (GitHub's search has no OR across these qualifiers, so what waits on you is three searches merged),
/// run through the same gate, the same list and the same reader as any other query. There are no rules and no
/// summaries: an entry says what it asks, and a row says why it is there.
public enum BrowseForYou {
    public enum Kind: String, CaseIterable, Hashable, Sendable, Codable, Identifiable {
        /// A review requested of you, changes requested on your PR, an issue or PR assigned to you.
        case waiting
        /// Anything that involves you or asks your review, changed since you looked.
        case new
        case reviewRequested
        case assigned
        case mentioned
        case mine

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .waiting: "Waiting on you"
            case .new: "New since you looked"
            case .reviewRequested: "Review requested"
            case .assigned: "Assigned to you"
            case .mentioned: "Mentioned"
            case .mine: "My PRs"
            }
        }

        /// The rail's mark, from the same fixed set as a saved query's.
        public var glyph: BrowseGlyph {
            switch self {
            case .waiting: .flag
            case .new: .bolt
            case .reviewRequested: .pull
            case .assigned: .sprout
            case .mentioned: .star
            case .mine: .pull
            }
        }

        /// A word `browse.foryou` takes, and the key the stored query carries.
        public var word: String {
            switch self {
            case .waiting: "waiting"
            case .new: "new"
            case .reviewRequested: "review"
            case .assigned: "assigned"
            case .mentioned: "mentioned"
            case .mine: "mine"
            }
        }

        public init?(word: String) {
            guard let kind = Self.allCases.first(where: { $0.word == word.lowercased() }) else { return nil }
            self = kind
        }

        /// Whether the entry has a dot while something is in it: what waits on you and what is new.
        public var dots: Bool { self == .waiting || self == .new }
    }

    /// The raw token a For you query carries, so it is its own query (its own freshness, its own place in "last
    /// used") and is read back as one after a restart. It is never sent to GitHub: the searches come from `searches`.
    public static let markerPrefix = "foryou:"

    public static func marker(_ kind: Kind) -> BrowseToken { .raw(markerPrefix + kind.word) }

    /// The query Browse shows for an entry: the marker alone, so every state is kept (what merged or closed since you
    /// looked is news too). `showOlder` lifts the age cap.
    public static func query(_ kind: Kind, showOlder: Bool = false) -> BrowseQuery {
        BrowseQuery(scope: nil, tokens: [marker(kind)], showOlder: showOlder)
    }

    /// The entry a query is, from its marker; nil for any other query.
    public static func kind(of query: BrowseQuery) -> Kind? {
        for case let .raw(text) in query.tokens where text.hasPrefix(markerPrefix) {
            return Kind(word: String(text.dropFirst(markerPrefix.count)))
        }
        return nil
    }

    /// Whether a token is the marker: it is not a filter the user chose.
    public static func isMarker(_ token: BrowseToken) -> Bool {
        if case let .raw(text) = token { text.hasPrefix(markerPrefix) } else { false }
    }

    /// The searches an entry makes, inside the checked-out scope like every Browse query. The filters added on top of
    /// the entry (`/`, Show older) go into each of them, and so does the age cap.
    public static func searches(_ kind: Kind, over query: BrowseQuery) -> [BrowseQuery] {
        let added = query.tokens.filter { !isMarker($0) }
        // What waits on you is open; what is new to you may have merged or closed since.
        let lead: [BrowseToken] = kind == .new ? [] : [.state(.open)]
        func search(_ tokens: [BrowseToken]) -> BrowseQuery {
            BrowseQuery(scope: query.scope, tokens: lead + tokens + added, showOlder: query.showOlder)
        }
        let reviewRequested = search([.type(.pulls), .raw("review-requested:@me")])
        switch kind {
        case .waiting:
            return [
                reviewRequested, search([.assignee("@me")]),
                search([.type(.pulls), .author("@me"), .raw("review:changes_requested")]),
            ]
        // Review requests are not part of `involves`, so they are their own search.
        case .new: return [search([.raw("involves:@me")]), search([.type(.pulls), .raw("review-requested:@me")])]
        case .reviewRequested: return [reviewRequested]
        case .assigned: return [search([.assignee("@me")])]
        case .mentioned: return [search([.raw("mentions:@me")])]
        case .mine: return [search([.type(.pulls), .author("@me")])]
        }
    }

    /// Whether an item of the entry's answer belongs in its list: all do, except that "new since you looked" keeps only
    /// what changed after you looked.
    public static func keeps(_ kind: Kind, _ item: BrowseItem, viewer: String?, seen: BrowseSeen) -> Bool {
        kind == .new ? seen.isNew(item, viewer: viewer) : true
    }

    /// Why an item is in your list, as short chips, from what the item says and who you are.
    /// `viewerTeams` are the teams you are in, as `org/team`: a review asked of one of them is asked of you.
    public static func reasons(
        for item: BrowseItem, kind: Kind, viewer: String?, viewerTeams: Set<String> = []
    ) -> [String] {
        let me = viewer?.lowercased()
        let mine = me != nil && item.author?.lowercased() == me
        var reasons: [String] = []
        if let me, item.requestedReviewers?.contains(where: { $0.lowercased() == me }) == true {
            reasons.append("review requested")
        } else if item.requestedReviewers?.contains(where: { viewerTeams.contains($0.lowercased()) }) == true {
            reasons.append("review requested of your team")
        }
        if mine, item.kind == .pull { reasons.append("your PR") }
        if mine, item.review == .changesRequested { reasons.append("changes requested") }
        if mine, item.checks == .failing { reasons.append("CI failed") }
        if let me, item.assignees.contains(where: { $0.lowercased() == me }) { reasons.append("assigned") }
        if kind == .mentioned, !mine { reasons.append("mentioned") }
        if item.state == .merged { reasons.append("merged") } else if item.state == .closed { reasons.append("closed") }
        return reasons
    }
}

/// Which threads you have looked at: a time per thread, and the day Browse first looked at all (the baseline), so the
/// first run does not call everything new. Kept in `browse.sqlite`. A thread is new when it changed after you last
/// looked (or after the baseline) and the last thing on it is not yours: your own comment, or your own review, never
/// makes a thread new again.
public struct BrowseSeen: Equatable, Sendable {
    public var baseline: Date
    public var marks: [String: Date]

    public init(baseline: Date = .distantFuture, marks: [String: Date] = [:]) {
        self.baseline = baseline
        self.marks = marks
    }

    public func isNew(_ item: BrowseItem, viewer: String?) -> Bool {
        let since = marks[item.id] ?? baseline
        guard item.updatedAt > since else { return false }
        if let viewer, let actor = item.lastActor, actor.caseInsensitiveCompare(viewer) == .orderedSame { return false }
        return true
    }

    /// The threads of `items` that are new, for "done with everything new".
    public func new(in items: [BrowseItem], viewer: String?) -> [BrowseItem] {
        items.filter { isNew($0, viewer: viewer) }
    }
}
