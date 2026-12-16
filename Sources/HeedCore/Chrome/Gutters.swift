import Foundation

/// The one gutter the window is laid out in. Islands (sections, wells, cards with an edge) sit `gap` points from each
/// other, from the window's edges and from the top bar's switcher; a page does not add its own inset beside an island
/// on top of it. Pure numbers, so the rule is tested and the app only applies them.
public enum Gutters {
    /// Island to island, island to window edge, switcher to island, switcher to the window's top.
    public static let gap: Double = 10
    /// The switcher's height: the capsule that holds the view tabs, 32 point items with 3 points round them
    /// (`SegmentedMetrics`).
    public static let switcherHeight: Double = 38
    /// The top bar's height: the switcher with a gap above and below it. The islands start where the bar ends.
    public static let barHeight: Double = switcherHeight + 2 * gap

    /// The visible space above the switcher when it is centred in the bar.
    public static var aboveSwitcher: Double { (barHeight - switcherHeight) / 2 }
    /// The visible space between the switcher and the first island.
    public static var belowSwitcher: Double { barHeight - switcherHeight - aboveSwitcher }

    // The foot of the window (design round 2): the islands end 56 points above its bottom edge, and the status strip
    // is centred in that gap, plain text on the canvas.
    /// Islands to the strip, the strip's height, and the strip to the window's bottom edge.
    public static let islandsToStrip: Double = 12
    public static let stripHeight: Double = 32
    public static let stripToBottom: Double = 12
    /// What the foot takes from the window: the gap, the strip and the gap under it.
    public static var footHeight: Double { islandsToStrip + stripHeight + stripToBottom }
}
