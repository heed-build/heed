import Foundation

/// The one gutter the window is laid out in. Islands (sections, wells, cards with an edge) sit `gap` points from each
/// other, from the window's edges and from the top bar's switcher; a page does not add its own inset beside an island
/// on top of it. Pure numbers, so the rule is tested and the app only applies them.
public enum Gutters {
    /// Island to island, island to window edge, switcher to island, switcher to the window's top.
    public static let gap: Double = 10
    /// The switcher's height: a pill that holds its tabs.
    public static let switcherHeight: Double = 30
    /// The top bar's height: the switcher with a gap above and below it. The islands start where the bar ends.
    public static let barHeight: Double = switcherHeight + 2 * gap

    /// The visible space above the switcher when it is centred in the bar.
    public static var aboveSwitcher: Double { (barHeight - switcherHeight) / 2 }
    /// The visible space between the switcher and the first island.
    public static var belowSwitcher: Double { barHeight - switcherHeight - aboveSwitcher }
}
