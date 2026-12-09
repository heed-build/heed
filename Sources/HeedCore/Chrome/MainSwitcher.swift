/// The main switcher at the top of the window (the views system, "The shell"): the five views in one order, each a
/// glyph
/// and a label, the shown one raised, and a dot on a view where something needs you. Autopilot is a tab of a repo in
/// Browse, not a view. An item's `id` is the view's `AppView` raw value (Insights is `history`), so the app maps one
/// to the other without a table of its own.
public enum MainSwitcher {
    public struct Item: Hashable, Sendable, Identifiable {
        public var id: String
        public var title: String
        /// An SF Symbol.
        public var glyph: String
    }

    public static let items: [Item] = [
        Item(id: "sessions", title: "Sessions", glyph: "rectangle.grid.1x2"),
        Item(id: "browse", title: "Browse", glyph: "safari"),
        Item(id: "goals", title: "Goals", glyph: "scope"),
        Item(id: "recall", title: "Recall", glyph: "text.book.closed"),
        Item(id: "history", title: HistoryPaneTabs.area, glyph: "chart.bar.xaxis"),
    ]

    public static func item(_ id: String) -> Item? { items.first { $0.id == id } }

    /// Whether `id` wears a dot: something there needs you. `needsYou` counts what waits in each view by id; a view
    /// that
    /// is not counted has nothing to say.
    public static func dot(_ id: String, needsYou: [String: Int]) -> Bool { (needsYou[id] ?? 0) > 0 }

    /// The count a title tab wears beside its name: what is new there (Browse's saved queries with something new). Nil
    /// when there is nothing, so no tab shows a zero.
    public static func badge(_ id: String, new: [String: Int]) -> Int? {
        guard let count = new[id], count > 0 else { return nil }
        return count
    }
}
