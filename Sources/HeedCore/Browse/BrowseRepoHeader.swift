import Foundation

/// The tabs of a repo in Browse: its issues and pull requests (GitHub's), its worktrees (this Mac's and the hosts';
/// the old Repos view), Autopilot (what heed does on its own there; at the all-checkouts scope, the Where matrix) and
/// How we work (the notes heed keeps for the repo's agents).
public enum BrowseTab: String, CaseIterable, Hashable, Sendable {
    case issues
    case worktrees
    case autopilot
    case notes

    public var title: String {
        switch self {
        case .issues: "Issues & PRs"
        case .worktrees: "Worktrees"
        case .autopilot: "Autopilot"
        case .notes: "How we work"
        }
    }

    /// The next tab: what ⇥ switches to, round to the first.
    public var other: BrowseTab {
        switch self {
        case .issues: .worktrees
        case .worktrees: .autopilot
        case .autopilot: .notes
        case .notes: .issues
        }
    }
}

public extension RepoFilter {
    /// The worktrees of the picked repo, or of the picked org's repos (an org, its own repos or an org view), or all of
    /// them: what the Worktrees tab lists for the scope Browse is on. A repo wins over an org.
    static func rows(_ rows: [Worktree], repo: Repo?, org: String?) -> [Worktree] {
        if let repo { return Self.rows(rows, repo: repo) }
        guard let org else { return rows }
        return rows.filter { $0.repo.org.caseInsensitiveCompare(org) == .orderedSame }
    }

    /// What a Browse scope narrows the Worktrees tab to: its repo, or its org, nothing for All checkouts or a Project
    /// (a Project holds items, not worktrees).
    static func pick(for scope: BrowseScope?) -> (repo: Repo?, org: String?) {
        switch scope {
        case let .repo(repo)?: (repo, nil)
        case let .org(org)?, let .ownRepos(org)?: (nil, org)
        case let .view(view)?: (nil, view.owner)
        case .project?, nil: (nil, nil)
        }
    }
}

/// Which repos of the rail have a session that needs you: an amber raised hand beside them. Display only.
public enum BrowseRailNeeds {
    /// The lowercase slugs of the repos with a session whose agent is blocked or asking, wherever it runs.
    public static func repos(sessions: [Session]) -> Set<String> {
        var found = Set<String>()
        for session in sessions where session.state.state == .blocked || session.state.state == .asking {
            for repo in session.repos {
                found.insert(repo.slug.lowercased())
            }
        }
        return found
    }
}

public extension BrowseQuery {
    /// Whether every row of the list is in one repo, so a row need not name it: the query is on a repo's scope. A query
    /// with a place of its own, or no scope, lists several repos and keeps the pill.
    var listsOneRepo: Bool {
        if case .repo = scope { return !tokens.contains { if case .repo = $0 { true } else { false } } }
        return false
    }
}
