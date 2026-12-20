import Foundation

/// The words and rules of the Sessions rail's bottom bar (design round 2, filters option A): the rail title while a
/// filter narrows it, the filter button's badge, the two count buttons' tooltips and when they drop their numbers.
public enum SessionsBar {
    /// Under this rail width the two count buttons show their glyph alone (the narrow rail is 260 pt, a third of a
    /// small window); the
    /// tooltip keeps the numbers.
    public static let countsMinWidth: Double = 300

    public static func showsCounts(width: Double) -> Bool { width >= countsMinWidth }

    /// The right cluster's geometry (owner: "the icons on the repo pill should always right align"). Each count
    /// button is `[count][icon]`: the icon sits in a fixed slot at the button's trailing edge and the count in a
    /// fixed, trailing-aligned slot before it (tabular digits, room for four characters), so a `1`, a `580` and a
    /// `1.2K` never move an icon, and a narrow rail (icons only) keeps each icon where the wide one has it.
    public enum Cluster {
        /// The icon button's square (`IconButtonSpec` regular) and the glyph drawn in it.
        public static let iconSlot = 28.0
        public static let glyphSize = 13.0
        /// The count's slot: four tabular characters at 12 pt (`1.2K`, `580`), aligned to the icon.
        public static let countSlot = 30.0
        /// The space between the two buttons.
        public static let buttonGap = 2.0
        public static let buttonCount = 2

        /// A count button's width when counts show; a narrow rail keeps the same footprint (an empty count slot
        /// before the icon button), so its icons stay at the same x.
        public static var cellWidth: Double { countSlot + iconSlot }

        /// The bar's trailing padding: the glyph's right edge (the slot's centre-aligned glyph) lands on the rail's
        /// content edge, `RailGrid.contentEdge` from the island.
        public static var trailingPad: Double { RailGrid.contentEdge - (iconSlot - glyphSize) / 2 }

        /// The right edge of each button's icon slot, from the island's left edge, in a rail `width` wide: repos
        /// first, worktrees last. It depends on neither the counts' width nor whether they show.
        public static func iconSlotRightEdges(width: Double) -> [Double] {
            let last = width - trailingPad
            return (0 ..< buttonCount).map { index in
                last - Double(buttonCount - 1 - index) * (cellWidth + buttonGap)
            }
        }

        /// The glyph column of the last button: its right edge, from the island's left edge.
        public static func glyphRightEdge(width: Double) -> Double {
            (iconSlotRightEdges(width: width).last ?? 0) - (iconSlot - glyphSize) / 2
        }

        /// The cluster's left edge, which the left cluster must stay clear of.
        public static func clusterLeft(width: Double) -> Double {
            (iconSlotRightEdges(width: width).first ?? 0) - cellWidth
        }
    }

    /// A count in at most four characters: `1`, `580`, `1.2K`, `12K`.
    public static func countText(_ count: Int) -> String {
        guard count >= 1000 else { return "\(count)" }
        if count >= 10000 { return "\(min(count / 1000, 999))K" }
        let tenths = count / 100
        return tenths % 10 == 0 ? "\(tenths / 10)K" : "\(tenths / 10).\(tenths % 10)K"
    }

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
