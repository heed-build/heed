import Foundation

/// The one inset system of the Sessions rail. Every surface inside the rail island (the filter field, the pill row, a
/// group header's hover surface, a row's selected or hover well, a child row's tint, a divider) spans the same
/// columns: `inset` in from each edge of the island. Everything a surface holds (text, glyphs, chevrons, key caps)
/// sits `contentPad` inside the surface, so the content edge is `contentEdge` from the island on both sides. The
/// numbers live here and nowhere else; `RailGridTests` scans the rail's sources for a bare padding that is not one of
/// them.
public enum RailGrid {
    /// The island's margin to every surface in the rail, left and right.
    public static let inset = CalmSpace.m
    /// A surface's padding to its content.
    public static let contentPad = CalmSpace.m
    /// The island edge to the content: where a title, a glyph column and a chevron start and end.
    public static var contentEdge: Double { inset + contentPad }

    /// No surface rounds tighter than this.
    public static let minRadius = 4.0

    /// The radius of a surface `inset` in from an island rounded by `island`: concentric, never below `minRadius`.
    public static func radius(island: Double = CalmRadius.island, inset: Double = RailGrid.inset) -> Double {
        max(CalmRadius.inner(island, gap: inset), minRadius)
    }

    /// The corner of every well, field and hover surface in the rail.
    public static var wellRadius: Double { radius() }

    /// A row's relative number: its column and the gap after it, so the glyph column starts `numberSlot` later where
    /// numbers show. A group header leaves the same slot empty, so the tiles and the glyphs share one x.
    public static let numberWidth = 22.0
    public static let numberGap = CalmSpace.l - CalmSpace.hairline
    public static var numberSlot: Double { numberWidth + numberGap }

    /// A leading rule (a host's colour, a chat's grey) lives inside the surface's own padding, never in the gutter
    /// outside it.
    public static let ruleInset = CalmSpace.hairline
    public static let ruleWidth = 3.0

    /// Where a child row's text starts inside its surface: under the parent's title (glyph column and its gap).
    public static func childLeading(glyphColumn: Double, glyphGap: Double) -> Double {
        contentPad + glyphColumn + glyphGap
    }

    /// The x, from the island's left edge, of the surface's left edge, of its content, and of its content's right edge,
    /// in an island `width` wide.
    public static func surface(width: Double) -> ClosedRange<Double> { inset ... (width - inset) }
    public static func content(width: Double) -> ClosedRange<Double> { contentEdge ... (width - contentEdge) }
}
