import Foundation

/// Where Browse's rail puts its groups and how tall the clamped one may be. Repos lead and fill the scrolling area
/// (it is the navigation, and has the many rows); Queries is clamped at the foot over Autopilot, so the order, top to
/// bottom, is Repos, Queries, Autopilot, and the keys' focus follows it. Six queries clamped under the repos would
/// eat a short window, so Queries folds (the state is kept) and its rows are capped at a share of the rail.
public enum BrowseRailLayout {
    /// The groups, in the order they are drawn and the keys move through them.
    public static let groupOrder = ["repos", "queries", "autopilot"]

    /// The rail's height from which Queries is open when nobody chose; below it, folded.
    public static let tallRail: Double = 900

    /// The most of the rail the Queries rows may take: past it they scroll inside.
    public static let queriesShare: Double = 0.4

    /// The key of "the user opened Queries": a fold chosen on purpose, as the other way is the group's own key.
    static let openedKey = RailCollapse.groupKey(rail: "browse", group: "queries.open")

    /// The height the Queries rows may take in a rail `railHeight` tall (0, not measured yet, lets them be whole).
    public static func queriesMaxHeight(railHeight: Double) -> Double? {
        railHeight > 0 ? (railHeight * queriesShare).rounded(.down) : nil
    }
}

public extension RailCollapse {
    /// Whether the Queries group is folded: what the user chose, else folded in a rail shorter than `tallRail`.
    /// An unmeasured rail (0) is taken as tall.
    func queriesFolded(railHeight: Double) -> Bool {
        if isGroupFolded(rail: "browse", group: "queries") { return true }
        if isCollapsed(BrowseRailLayout.openedKey) { return false }
        return railHeight > 0 && railHeight < BrowseRailLayout.tallRail
    }

    /// The header's click: it folds an open Queries and opens a folded one, and either is a choice that stays.
    mutating func toggleQueries(railHeight: Double) {
        let fold = !queriesFolded(railHeight: railHeight)
        set(Self.groupKey(rail: "browse", group: "queries"), collapsed: fold)
        set(BrowseRailLayout.openedKey, collapsed: !fold)
    }
}
