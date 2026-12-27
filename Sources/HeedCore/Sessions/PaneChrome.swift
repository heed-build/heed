/// Where a session's tab and pane controls live. With one tab there is no tab bar: the focused pane's header carries
/// split right, split below and new tab (and zoom once there is more than one pane to zoom into). With several tabs
/// the bar appears, with `+` right after the last tab and the split and zoom controls right-aligned; closing back to
/// one tab hides it again. The keys do not change with any of this.
public enum PaneChrome {
    public struct Tool: Equatable, Sendable {
        public var command: String
        public var title: String
        public var enabled: Bool

        public init(command: String, title: String, enabled: Bool = true) {
            self.command = command
            self.title = title
            self.enabled = enabled
        }
    }

    /// The `+` after the last tab.
    public static let newTab = Tool(command: "tab.new", title: "New tab")

    /// The ring around a terminal pane: the input ring while INSERT sends keys to it, a quiet hairline on the focused
    /// pane otherwise, none on any other.
    public enum Ring: Equatable, Sendable { case none, quiet, input }

    /// Drawn in a margin of this width the pane keeps on every side (an AppKit terminal paints over a SwiftUI overlay,
    /// so the ring has its own space and the terminal never covers it).
    public static let ringWidth = 1.5

    public static func ring(paneFocused: Bool, insert: Bool) -> Ring {
        guard paneFocused else { return .none }
        return insert ? .input : .quiet
    }

    /// A pane's header, as every pane of a tab measures it. Focus is not an input: the focused pane's controls fit in
    /// the row the others have, so moving the focus between split panes moves nothing (the focused pane's header was
    /// once 40 points and the others' 34, and the content under them jumped by 6 on every focus change).
    public static let headerHeightWithTools = 40.0
    public static let headerHeightWithBar = 34.0

    /// The row's height: the same for every pane of the tab. With no tab bar the focused pane's header holds the tab's
    /// controls, so every header has room for them; with the bar they live in it and the row is the slimmer one.
    public static func headerHeight(tabCount: Int) -> Double {
        showsTabBar(tabCount: tabCount) ? headerHeightWithBar : headerHeightWithTools
    }

    /// The margin a pane keeps on every side. In the flat page (Zen) there is no ring at all, so no margin either:
    /// either way it is the same for every pane.
    public static func inset(flat: Bool) -> Double { flat ? 0 : ringWidth }

    /// The corners of a pane that are round: the section's own corners, and none in Zen, where the terminal is a plain
    /// rectangle on the flat field (no island, so no radius for the clip to follow).
    public static func roundedEdges(_ edges: PaneEdges, flat: Bool) -> PaneEdges { flat ? [] : edges }

    /// The ring as drawn: Zen draws none (the flat page has no borders; the focused pane is told by its header's ink).
    public static func ring(paneFocused: Bool, insert: Bool, flat: Bool) -> Ring {
        flat ? .none : ring(paneFocused: paneFocused, insert: insert)
    }

    /// Whether a pane has a header row. Zen with one pane is the terminal alone; otherwise every pane has one, so a
    /// pane never lacks the row its neighbour has.
    public static func showsHeader(flat: Bool, paneCount: Int) -> Bool { !(flat && paneCount == 1) }

    /// What a pane's chrome measures, for a pane with or without focus: always one answer (`PaneChromeTests`).
    public struct Metrics: Equatable, Sendable {
        public var inset: Double
        public var headerHeight: Double
        public var showsHeader: Bool
    }

    public static func metrics(paneFocused _: Bool, tabCount: Int, paneCount: Int, flat: Bool) -> Metrics {
        Metrics(
            inset: inset(flat: flat), headerHeight: headerHeight(tabCount: tabCount),
            showsHeader: showsHeader(flat: flat, paneCount: paneCount)
        )
    }

    public static func showsTabBar(tabCount: Int) -> Bool { tabCount > 1 }

    /// The controls in the focused pane's header: only while there is no tab bar.
    public static func headerTools(tabCount: Int, paneCount: Int) -> [Tool] {
        guard !showsTabBar(tabCount: tabCount) else { return [] }
        var tools = [
            Tool(command: "pane.split.right", title: "Split right", enabled: true),
            Tool(command: "pane.split.below", title: "Split below", enabled: true),
        ]
        if paneCount > 1 { tools.append(Tool(command: "pane.zoom", title: "Zoom", enabled: true)) }
        tools.append(Tool(command: "tab.new", title: "New tab", enabled: true))
        return tools
    }

    /// The controls on the right of the tab bar (`+` sits beside the tabs instead). Zoom is there always, and dim while
    /// the tab holds one pane.
    public static func barTools(tabCount: Int, paneCount: Int) -> [Tool] {
        guard showsTabBar(tabCount: tabCount) else { return [] }
        return [
            Tool(command: "pane.split.right", title: "Split right", enabled: true),
            Tool(command: "pane.split.below", title: "Split below", enabled: true),
            Tool(command: "pane.zoom", title: "Zoom", enabled: paneCount > 1),
        ]
    }
}
