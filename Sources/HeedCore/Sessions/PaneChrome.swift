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
