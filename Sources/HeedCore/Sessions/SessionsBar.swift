import Foundation

/// The words and rules of the Sessions rail's bottom bar (design round 2, filters option A): the rail title while a
/// filter narrows it, the filter button's badge, the two count buttons' tooltips and when they drop their numbers.
public enum SessionsBar {
    /// Under this rail width the two count buttons show their glyph alone (the narrow rail is 260 pt, a third of a
    /// small window); the
    /// tooltip keeps the numbers.
    public static let countsMinWidth: Double = 300

    public static func showsCounts(width: Double) -> Bool { width >= countsMinWidth }

    /// The rail title's count: `15`, or `4 of 15` while a filter narrows the list.
    public static func titleCount(matches: Int, total: Int, filtered: Bool) -> String {
        filtered ? "\(matches) of \(total)" : "\(total)"
    }

    /// The title's subtitle: `filtered` while a filter narrows the list, else what waits and works.
    public static func subtitle(filtered: Bool, waiting: Int, working: Int) -> String? {
        filtered ? "filtered" : SessionsView.countSubtitle(waiting: waiting, working: working)
    }

    /// The number on the Filter button: how many filters narrow the list; nil (no badge) at none.
    public static func badge(active: Int) -> Int? { active > 0 ? active : nil }

    /// What the Filter button's tooltip says.
    public static func filterHover(active: Int) -> String {
        active == 0 ? "Filter sessions" : "Filter sessions: \(active) active"
    }

    public static func reposTooltip(count: Int, key: String) -> String {
        let said = "\(count) \(count == 1 ? "repo" : "repos") · open \(count == 1 ? "it" : "them") in Browse"
        return key.isEmpty ? said : "\(said) (\(key))"
    }

    public static func worktreesTooltip(count: Int, key: String) -> String {
        let said = "\(count) \(count == 1 ? "worktree" : "worktrees") · every worktree, grouped by repo"
        return key.isEmpty ? said : "\(said) (\(key))"
    }

    /// The buttons' accessibility labels, which keep the numbers when the label is hidden.
    public static func reposLabel(count: Int) -> String { "\(count) \(count == 1 ? "repo" : "repos")" }
    public static func worktreesLabel(count: Int) -> String { "\(count) \(count == 1 ? "worktree" : "worktrees")" }

    /// The order the Filter menu lists the states in: what waits on you first, then what works, then what is over.
    public static let stateOrder = ["needs you", "asking", "blocked", "working", "idle", "limited", "done", "exited"]

    /// The menu's SHOW ONLY rows: the states the sessions hold, in `stateOrder` (a state it does not know last), at
    /// most nine so each has a number key.
    public static func stateRows(_ values: [(value: String, count: Int)]) -> [(value: String, count: Int)] {
        func rank(_ value: String) -> Int { stateOrder.firstIndex(of: value.lowercased()) ?? stateOrder.count }
        return Array(values.sorted { rank($0.value) < rank($1.value) }.prefix(9))
    }
}
