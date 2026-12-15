import Foundation

/// What deleting an archived goal takes with it, counted before it happens so the confirmation can name every part.
/// Deleting is the second step after archiving and cannot be undone. Sessions, chats and PRs that were on the goal are
/// taken off it and stay as unassigned work; the goal's plan items, GOAL.md versions, sources, swarm runs and mirror
/// state go. The GitHub issues a mirror made are never touched: heed does not delete on GitHub.
public struct GoalDeletion: Hashable, Sendable {
    public var title: String
    public var archived: Bool
    /// Sessions, chats, PRs and runs on the goal: taken off it, kept as unassigned work.
    public var detached = 0
    /// The goal's plan items, with their evidence.
    public var items = 0
    /// GOAL.md versions.
    public var versions = 0
    /// Item sources (the GitHub queries items come from).
    public var sources = 0
    /// Swarm runs, and the plan versions they made.
    public var swarms = 0
    public var planVersions = 0
    /// The goal's meta issue on GitHub (`org/repo#12`) and how many sub-issues its items have: both stay where they
    /// are.
    public var issue: String?
    public var subIssues = 0

    public init(
        title: String, archived: Bool = true, detached: Int = 0, items: Int = 0, versions: Int = 0, sources: Int = 0,
        swarms: Int = 0, planVersions: Int = 0, issue: String? = nil, subIssues: Int = 0
    ) {
        self.title = title
        self.archived = archived
        self.detached = detached
        self.items = items
        self.versions = versions
        self.sources = sources
        self.swarms = swarms
        self.planVersions = planVersions
        self.issue = issue
        self.subIssues = subIssues
    }

    /// Only an archived goal is deleted; any other is told to be archived first.
    public var allowed: Bool { archived }

    /// What heed says for a goal that is not archived.
    public var archiveFirst: String { "\(title) is not archived: archive it first (a), then delete it" }

    /// What the dialog says goes, for good.
    public var goes: [String] {
        var gone = ["its GOAL.md"]
        if versions > 1 { gone.append("\(versions) versions") }
        if items > 0 { gone.append(Self.count(items, "plan item", "plan items")) }
        if sources > 0 { gone.append(Self.count(sources, "source", "sources")) }
        if swarms > 0 {
            gone.append(Self.count(swarms, "swarm run", "swarm runs")
                + (planVersions > 0 ? " with \(Self.count(planVersions, "plan version", "plan versions"))" : ""))
        }
        return ["deletes " + gone.joined(separator: ", ") + ": this cannot be undone"]
    }

    /// What the dialog says stays: the work that was on it, and its GitHub issues.
    public var kept: [String] {
        var kept: [String] = []
        if detached > 0 {
            kept.append(Self.count(detached, "session, chat or PR comes", "sessions, chats and PRs come")
                + " off the goal and stays as unassigned work")
        }
        if let issue {
            kept.append("GitHub issue \(issue)"
                + (subIssues > 0 ? " and \(Self.count(subIssues, "sub-issue", "sub-issues"))" : "")
                + ": heed never deletes on GitHub; close them there if you want them gone")
        }
        return kept
    }

    static func count(_ n: Int, _ one: String, _ many: String) -> String { n == 1 ? "1 \(one)" : "\(n) \(many)" }
}

public extension GoalOps {
    /// The goal's footprint, for the confirmation.
    func deletion(of id: String) throws -> GoalDeletion {
        guard let goal = try store.goal(id) else { throw GoalOpError.unknownGoal(id) }
        return try store.deletion(of: goal)
    }

    /// `goal.delete`: an archived goal and everything kept about it, for good: its rows, its files and its folder.
    /// Whatever was on it is taken off first and stays as unassigned work; nothing is written to GitHub. Checks the
    /// store, not what the caller saw.
    @discardableResult
    func delete(goal id: String) throws -> GoalDeletion {
        guard let goal = try store.goal(id) else { throw GoalOpError.unknownGoal(id) }
        guard goal.status == .archived else { throw GoalOpError.notArchived(goal.title) }
        let facts = try store.deletion(of: goal)
        try store.erase(goal: id)
        memoryPersonas[id] = nil
        if files.writes { try? FileManager.default.removeItem(at: files.folder(id)) }
        return facts
    }
}

extension GoalStore {
    func deletion(of goal: HeedGoal) throws -> GoalDeletion {
        func count(_ sql: String) throws -> Int { try database.scalar(sql, [.text(goal.id)])?.int ?? 0 }
        let issue = goal.tracker.flatMap { tracker in tracker.metaIssue.map { "\(tracker.repo)#\($0)" } }
        return try GoalDeletion(
            title: goal.title, archived: goal.status == .archived,
            detached: count("SELECT COUNT(*) FROM goal_links WHERE goal = ?"),
            items: count("SELECT COUNT(*) FROM goal_items WHERE goal = ?"),
            versions: count("SELECT COUNT(*) FROM goal_versions WHERE goal = ?"),
            sources: sources()[goal.id]?.sources.count ?? 0,
            swarms: count("SELECT COUNT(*) FROM goal_swarms WHERE goal = ?"),
            planVersions: count("SELECT COUNT(*) FROM goal_plans WHERE goal = ?"),
            issue: issue,
            subIssues: count("SELECT COUNT(*) FROM goal_items WHERE goal = ? AND issue_number IS NOT NULL")
        )
    }

    /// An archived goal and every row kept about it, in one transaction. Its links go with it: what was on it is
    /// unassigned afterwards. The triggers on plan versions and steering rows refuse the delete unless the goal is
    /// archived, so the rule holds even if a caller forgets it.
    func erase(goal id: String) throws {
        try database.transaction {
            let key = [SQLiteValue.text(id)]
            let status = try database.scalar("SELECT status FROM goals WHERE id = ?", key)?.text
            guard status == HeedGoal.Status.archived.rawValue else { throw GoalOpError.notArchived(id) }
            for table in ["goal_steering", "goal_plans", "goal_swarms"] {
                try database.run("DELETE FROM \(table) WHERE goal = ?", key)
            }
            for table in [
                "goal_versions", "goal_links", "goal_items", "goal_evidence", "goal_edits", "goal_reviews",
                "goal_evaluations", "goal_attach_decisions", "goal_mirrors", "goal_sources", "goal_wizards",
            ] {
                try database.run("DELETE FROM \(table) WHERE goal = ?", key)
            }
            try database.run("DELETE FROM goals WHERE id = ?", key)
        }
    }
}
