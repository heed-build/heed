import Foundation

/// The measures the Sessions list shares between a group's header and the rows under it, so the two cannot drift.
/// The glyph column is one width, centred on one x: a row's status glyph sits in it and a header's tile fills it,
/// whatever the tile is (org logo, repo glyph, goal flag, special group).
public enum SessionListLayout {
    /// The width of the glyph column, and the side of a group's tile.
    public static let glyphColumn: Double = 20
    public static let tileSize: Double = glyphColumn
    /// Space from a row's or header's edge to the glyph column.
    public static let leadingInset: Double = 10
    /// The gap from the glyph column to the text, so a header's name and a row's title start at one x.
    public static let glyphGap: Double = 4
    /// A header's own surface: just its row. Quiet and Dense.
    public static let headerHeight: Double = 30
    public static let headerHeightDense: Double = 24
    /// The empty space above a group (none above the first): a spacer outside the header's hit and hover area.
    public static let groupGap: Double = 20
    public static let groupGapDense: Double = 12
    public static let firstGroupGap: Double = 2
    public static let firstGroupGapDense: Double = 0
    /// The corner of a header's hover surface, the same as a row's.
    public static let hoverRadius: Double = 10

    public static func gapAbove(first: Bool, dense: Bool) -> Double {
        switch (first, dense) {
        case (true, true): firstGroupGapDense
        case (true, false): firstGroupGap
        case (false, true): groupGapDense
        case (false, false): groupGap
        }
    }
}
