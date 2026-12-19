import Foundation

/// The tree under a session row: one 1 pt hairline that starts under the parent row's state glyph (centred under it,
/// `gap` below it), runs down past every child and turns into each child's kind glyph. It never starts at the repo
/// tile or below the parent's second line, whichever density or grouping draws the row, because it is computed from
/// the glyph frames themselves, not from the row's height. Pure, so the joins are tested apart from the view.
public enum RailTree {
    /// The gap between the parent's glyph and the top of the line.
    public static let gap = 2.0
    public static let lineWidth = 1.0
    /// The corner where the line turns into the last child.
    public static let elbowRadius = 5.0

    /// A rectangle in the coordinates of the rows' common container.
    public struct Frame: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public var width: Double
        public var height: Double

        public init(x: Double, y: Double, width: Double, height: Double) {
            self.x = x
            self.y = y
            self.width = width
            self.height = height
        }

        public var minX: Double { x }
        public var maxX: Double { x + width }
        public var minY: Double { y }
        public var maxY: Double { y + height }
        public var midX: Double { x + width / 2 }
        public var midY: Double { y + height / 2 }
    }

    /// A horizontal run from the vertical line to a child glyph's left edge, at the glyph's centre.
    public struct Branch: Equatable, Sendable {
        public var y: Double
        public var fromX: Double
        public var toX: Double
        /// The last child's branch turns out of the line with a corner; the others leave it with a tee.
        public var curved: Bool
    }

    public struct Connector: Equatable, Sendable {
        /// The vertical line's x (the parent glyph's centre), where it starts and where it ends: the last child's
        /// glyph centre.
        public var x: Double
        public var top: Double
        public var bottom: Double
        public var branches: [Branch]
    }

    /// The connector from the parent's glyph to its children's glyphs (top to bottom); nil with no children.
    public static func connector(parent: Frame, children: [Frame]) -> Connector? {
        guard let last = children.last else { return nil }
        let x = parent.midX
        let branches = children.map {
            Branch(y: $0.midY, fromX: x, toX: $0.minX, curved: $0 == last)
        }
        return Connector(x: x, top: parent.maxY + gap, bottom: last.midY, branches: branches)
    }

    // MARK: Where the glyphs sit

    /// The state glyph's side in a parent row, and a child's kind glyph.
    public static let glyphSize = 12.0
    /// A row's height at its first line: the parent's state glyph is centred on it.
    public static func parentGlyphCentreY(dense: Bool) -> Double { dense ? 14 : 19 }

    /// A parent row's state glyph, from the island's left edge and the row's top: its column starts after the surface's
    /// inset and padding (and the relative number's slot while numbers show), and the glyph is centred in the column.
    public static func parentGlyph(dense: Bool, keysAlways: Bool, rowTop: Double = 0) -> Frame {
        let column = RailGrid.contentEdge + (keysAlways ? RailGrid.numberSlot : 0)
        return Frame(
            x: column + (SessionListLayout.glyphColumn - glyphSize) / 2,
            y: rowTop + parentGlyphCentreY(dense: dense) - glyphSize / 2, width: glyphSize, height: glyphSize
        )
    }

    /// A child row's height: one line, Quiet and Dense (Dense only tightens it).
    public static func childHeight(dense: Bool) -> Double { dense ? 22 : 26 }

    /// A child's kind glyph, in a child row that starts at `rowTop`: it starts under the parent's title.
    public static func childGlyph(dense: Bool, keysAlways: Bool, rowTop: Double) -> Frame {
        let left = RailGrid.inset
            + RailGrid.childLeading(glyphColumn: SessionListLayout.glyphColumn, glyphGap: SessionListLayout.glyphGap)
            + (keysAlways ? RailGrid.numberSlot : 0)
        return Frame(
            x: left, y: rowTop + (childHeight(dense: dense) - glyphSize) / 2, width: glyphSize, height: glyphSize
        )
    }
}
