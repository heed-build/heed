import CoreGraphics
import Foundation

/// Where a flyout or popover goes: against its anchor (a glyph, a tile, a pill) on the side it opens toward, then kept
/// inside the container it is drawn in. Pure, so adjacency and clamping are tested apart from the views. Every rect is
/// in the container's own coordinates (origin top left, y down).
public enum FlyoutPlacement {
    public enum Side: Equatable, Sendable {
        /// Grows leftward from the anchor's left edge (the right strip).
        case before
        /// Grows rightward from the anchor's right edge (the collapsed Sessions rail).
        case after
        /// Hangs under the anchor, its leading edges aligned (the session pill).
        case below
    }

    public static let gap = 6.0
    /// How far above the anchor's top a side flyout starts, so the glyph sits inside its notch rather than on its
    /// corner.
    public static let leadIn = 12.0

    /// The flyout's frame: `gap` from the anchor on `side`, aligned to it along the other axis, clamped to `container`
    /// inset by `margin`. A flyout bigger than the room is pinned to the near edge, never moved off it.
    public static func frame(
        anchor: CGRect, size: CGSize, container: CGSize, side: Side, gap: Double = FlyoutPlacement.gap,
        margin: Double = 6
    ) -> CGRect {
        var origin = switch side {
        case .before: CGPoint(x: anchor.minX - gap - size.width, y: anchor.minY - leadIn)
        case .after: CGPoint(x: anchor.maxX + gap, y: anchor.minY - leadIn)
        case .below: CGPoint(x: anchor.minX, y: anchor.maxY + gap)
        }
        origin.x = clamp(origin.x, margin, container.width - margin - size.width)
        origin.y = clamp(origin.y, margin, container.height - margin - size.height)
        return CGRect(origin: origin, size: size)
    }

    /// How far down the flyout's edge the notch points at the anchor's centre.
    public static func notch(anchor: CGRect, frame: CGRect, side: Side) -> Double {
        switch side {
        case .before, .after: anchor.midY - frame.minY
        case .below: anchor.midX - frame.minX
        }
    }

    /// The room left under `frame.minY` for a flyout of unknown height to grow into.
    public static func room(below top: Double, container: CGSize, margin: Double = 6) -> Double {
        max(container.height - top - margin, 0)
    }

    private static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        // Too small a container: the low edge wins.
        high < low ? low : min(max(value, low), high)
    }
}
