import Foundation

/// Where the helper's side pane (loose ends) sits in the column under the title bar, and the one rule that keeps a
/// narrow window from being wider than itself: nothing in the column asks for more than the column has. The pane is
/// 44% of the column between 380 and 560 pt, but only while the terminal's island keeps `centerMinimum` beside it; in
/// a column that cannot hold both, the pane takes the column and the terminal waits behind it (`⎋` closes the pane).
public enum SidePaneFit: Equatable, Sendable {
    /// Beside the terminal, `width` points wide.
    case beside(width: Double)
    /// The whole column.
    case fills

    public static let share = 0.44
    public static let minimum = 380.0
    public static let maximum = 560.0
    /// The least the terminal's island keeps next to the pane.
    public static let centerMinimum = 240.0

    public static func layout(column: Double, gap: Double) -> SidePaneFit {
        let wanted = min(max(column * share, minimum), maximum)
        return column - gap - wanted >= centerMinimum ? .beside(width: wanted) : .fills
    }

    /// The pane's own width beside the terminal; nil when it fills the column.
    public var paneWidth: Double? {
        if case let .beside(width) = self { width } else { nil }
    }

    /// The width the pane and the terminal ask of a column together: never more than the column.
    public static func required(column: Double, gap: Double) -> Double {
        switch layout(column: column, gap: gap) {
        case let .beside(width): width + gap + centerMinimum
        case .fills: column
        }
    }
}
