import Foundation

/// The lists that filter with `/` and the facets each offers (design/calm, "Facets by view").
public enum FilterScope: String, CaseIterable, Sendable {
    case sessions, history, ledger, mindmap, browse, worktrees

    public var facets: [FilterFacet] {
        switch self {
        case .sessions:
            [
                .init("state", "State"), .init("repo", "Repo"), .init("kind", "Kind"), .init("agent", "Agent"),
                .init("host", "Host"), .init("goal", "Goal"), .init("pr", "Has a PR"), .init("pinned", "Pinned"),
            ]
        case .history:
            [
                .init("outcome", "Outcome"), .init("kind", "Kind"), .init("repo", "Repo"), .init("host", "Host"),
                .init("day", "Day"),
                .init("component", "Component"),
            ]
        case .ledger:
            [
                .init("outcome", "Outcome"), .init("repo", "Repo"), .init("agent", "Agent"),
                .init("followups", "Has follow-ups"), .init("decisions", "Has decisions"), .init("version", "Version"),
                .init("component", "Component"),
            ]
        case .mindmap: [.init("kind", "Kind"), .init("stage", "Stage"), .init("component", "Component")]
        case .browse:
            [
                .init("type", "Type"), .init("state", "State"), .init("age", "Age"), .init("label", "Label"),
                .init("author", "Author"), .init("assignee", "Assignee"), .init("repo", "Repo"),
                .init("readiness", "Readiness"),
            ]
        case .worktrees:
            [
                .init("repo", "Repo"), .init("host", "Host"), .init("dirty", "Dirty"),
                .init("sync", "Ahead or behind"), .init("pr", "Has a PR"), .init("idle", "Idle for"),
            ]
        }
    }

    /// What the empty field says.
    public var placeholder: String {
        switch self {
        case .sessions: "Filter sessions"
        case .history: "Filter history"
        case .ledger: "Filter the ledger"
        case .mindmap: "Filter the map"
        case .browse: "Filter issues and pull requests"
        case .worktrees: "Filter worktrees"
        }
    }

    /// The query for `text` in this list.
    public func query(_ text: String) -> FacetQuery { FacetQuery(text, facets: facets) }
}

/// A row's values by facet, as `FacetQuery` matches and `FacetCounts` counts them.
public typealias FacetRow = [String: [String]]

/// The wording shared by the rows' facet values.
public enum FacetWords {
    public static let thisMac = "this Mac"

    /// A few quiet words for each field, in the completion list.
    public static func detail(of key: String) -> String {
        switch key {
        case "state": "where it is now"
        case "repo": "a repository"
        case "kind": "what sort it is"
        case "agent": "which agent"
        case "host": "which machine"
        case "goal": "a goal it serves"
        case "pr": "has a pull request"
        case "pinned": "pinned to the top"
        case "outcome": "how it ended"
        case "day": "when it happened"
        case "component": "part of the code"
        case "followups": "has follow-ups"
        case "decisions": "has decisions"
        case "version": "which version"
        case "stage": "how far along"
        case "type": "issue or pull request"
        case "age": "how old"
        case "label": "a label"
        case "author": "who opened it"
        case "assignee": "who has it"
        case "readiness": "ready to merge or not"
        case "dirty": "has changes"
        case "sync": "ahead or behind"
        case "idle": "untouched for"
        case "recent": "touched lately"
        case "review": "changes asked, approved"
        default: ""
        }
    }

    public static func yes(_ on: Bool) -> [String] { [on ? "yes" : "no"] }

    public static func host(_ name: String?) -> String { name ?? thisMac }

    /// `today`, `yesterday`, a weekday inside the last week, else the date.
    public static func day(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let start = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: start, to: today).day ?? 0
        switch days {
        case 0: return "today"
        case 1: return "yesterday"
        case 2 ... 6:
            let formatter = DateFormatter()
            formatter.calendar = calendar
            formatter.dateFormat = "EEEE"
            return formatter.string(from: start).lowercased()
        default:
            let parts = calendar.dateComponents([.year, .month, .day], from: start)
            return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        }
    }

    /// How long ago, in the steps a filter offers.
    public static func age(_ date: Date, now: Date) -> String {
        let days = now.timeIntervalSince(date) / 86400
        if days < 1 { return "today" }
        if days < 7 { return "this week" }
        if days < 30 { return "this month" }
        return "older"
    }

    /// Idle for a day, a week or a fortnight and more.
    public static func idle(days: Int?) -> [String] {
        guard let days else { return [] }
        var out: [String] = []
        if days >= 1 { out.append("1 day") }
        if days >= 7 { out.append("1 week") }
        if days >= 14 { out.append("2 weeks") }
        return out.isEmpty ? ["recent"] : out
    }
}

public extension Session {
    /// A session's facets: its state in the words the list's groups use, repos, kind, agent, host, goal, PR, pin.
    func facetRow(goal: String? = nil) -> FacetRow {
        [
            "state": [state.state.rawValue] + (state.state.needsYou ? ["needs you"] : []),
            "repo": repos.map(\.name),
            "kind": kind.map { [$0.rawValue] } ?? (isChat ? ["chat"] : []),
            "agent": [agent],
            "host": [FacetWords.host(host)],
            "goal": goal.map { [$0] } ?? [],
            "pr": FacetWords.yes(!trackedPRs.isEmpty),
            "pinned": FacetWords.yes(pinned),
        ]
    }
}

public extension HistoryEntry {
    /// `components`: what the work's ledger entry says it affects.
    func facetRow(now: Date, calendar: Calendar = .current, components: [String] = []) -> FacetRow {
        [
            "component": components,
            "outcome": [outcome.rawValue],
            "kind": [session.isChat ? "chat" : "session"],
            "repo": session.repos.map(\.name),
            "host": [FacetWords.host(session.host)],
            "day": [FacetWords.day(closedAt, now: now, calendar: calendar)],
        ]
    }
}

public extension TimelineItem {
    func facetRow(
        outcome: Outcome? = nil, components: [String] = [], now: Date, calendar: Calendar = .current
    ) -> FacetRow {
        [
            "component": components,
            "outcome": outcome.map { [$0.rawValue] } ?? [],
            "kind": [kind.rawValue],
            "repo": repo.map { [String($0.split(separator: "/").last ?? "")] } ?? [],
            "host": [FacetWords.host(host)],
            "day": [FacetWords.day(at, now: now, calendar: calendar)],
        ]
    }
}

public extension LedgerEntry {
    func facetRow(versions: Int = 1) -> FacetRow {
        [
            "outcome": [outcome],
            "repo": repos.map { String($0.split(separator: "/").last ?? "") },
            "agent": [agent],
            "followups": FacetWords.yes(!followUps.isEmpty),
            "decisions": FacetWords.yes(!decisions.isEmpty),
            "version": versions > 1 ? ["rewritten"] : ["first"],
            "component": affects ?? [],
        ]
    }
}

public extension MindNode {
    /// `components`: what the work under it affects (`MindmapTree.components`).
    func facetRow(components: [String] = []) -> FacetRow {
        ["kind": [kind.rawValue], "stage": stage.map { [$0.rawValue] } ?? [], "component": components]
    }
}

public extension BrowseItem {
    func facetRow(read: BrowseRead? = nil, now: Date) -> FacetRow {
        [
            "type": [kind == .issue ? "issue" : "pr"],
            "state": [state.rawValue],
            "age": [FacetWords.age(updatedAt, now: now)],
            "label": labels,
            "author": author.map { [$0] } ?? [],
            "assignee": assignees,
            "repo": [repo.name],
            "readiness": read.map { $0.agentReady >= BrowseRead.readyLine ? ["ready"] : ["not ready"] } ?? ["unread"],
        ]
    }
}

public extension Worktree {
    /// `session`'s agent is not a facet; `pr` is whether a PR is known for its branch, `idleDays` how long it sat.
    func facetRow(hasPR: Bool, idleDays: Int?) -> FacetRow {
        let dirty = (status?.changedFiles ?? 0) + (status?.untrackedFiles ?? 0) > 0
        let sync = (status?.ahead ?? 0) > 0 || (status?.behind ?? 0) > 0
        return [
            "repo": [repo.name],
            "host": [FacetWords.host(location.hostName)],
            "dirty": FacetWords.yes(dirty),
            "sync": FacetWords.yes(sync),
            "pr": FacetWords.yes(hasPR),
            "idle": FacetWords.idle(days: idleDays),
        ]
    }
}
