import Foundation

/// How the Goals page lays itself out at a given width (design round 2, finding 10: at 760 pt the lead column wrapped
/// one character per line). Pure, so the thresholds are tested rather than discovered in a render.
public enum GoalsLayout {
    /// The window width under which the goal list rail draws shut (its glyphs), so the page keeps its room.
    public static let shutBelow = 900.0
    /// The page width (the content island's) under which a two-column page falls to one: the lead's chat takes the
    /// whole width and its side rail goes under it.
    public static let singleColumnBelow = 940.0
    /// The side rail's width in two columns.
    public static let railWidth = 340.0
    /// The narrowest a chat column may be before the page goes to one column: the page width less the rail and the gap.
    public static let minChatWidth = 420.0

    public enum Columns: Equatable, Sendable { case two, one }

    public static func columns(pageWidth: Double) -> Columns {
        pageWidth < singleColumnBelow || pageWidth - railWidth - 16 < minChatWidth ? .one : .two
    }

    public static func railShut(windowWidth: Double) -> Bool { windowWidth < shutBelow }
}
