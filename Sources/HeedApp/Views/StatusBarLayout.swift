import HeedCore
import SwiftUI

/// The status bar's columns: left, the centre cluster, and the right column in two parts. The columns share the free
/// space as the design's `1fr auto 1fr` does (`StatusBarLadder.place`): the cluster sits on the bar's centre, shifts
/// right when the left column needs more than its half, and never overlaps it. The right column's lead (the diff, a
/// message) hangs off the cluster, left-aligned at the column's start; its trail (the hints) is flush right.
///
/// Subviews, in order: left, centre, lead, trail. A missing one is an `EmptyView` (zero width).
struct CentredBarLayout: Layout {
    /// The space between the right column's lead and trail.
    static let leadGap: CGFloat = 22

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let height = sizes.map(\.height).max() ?? 0
        return CGSize(width: proposal.width ?? sizes.reduce(0) { $0 + $1.width }, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        guard subviews.count == 4 else { return }
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let centre = sizes[1].width
        let rightWidth = sizes[2].width + (sizes[2].width > 0 && sizes[3].width > 0 ? Self.leadGap : 0) + sizes[3].width
        let widths = StatusBarLadder.Widths(left: sizes[0].width, centre: centre, right: rightWidth)
        // The layout holds the bar's own padding (`StatusBarLadder.padding`), so it takes the bar's full width.
        let inset = CGFloat(StatusBarLadder.padding)
        let placement = StatusBarLadder.place(barWidth: Double(bounds.width), widths: widths)
        let leftWidth = min(sizes[0].width, CGFloat(placement.leftColumn))
        let rightColumn = CGFloat(placement.rightColumn)
        let rightX = bounds.minX + CGFloat(placement.centreMinX) + centre + CGFloat(StatusBarLadder.gap)
        let rightEnd = bounds.maxX - inset
        subviews[0].place(
            at: CGPoint(x: bounds.minX + inset, y: bounds.midY), anchor: .leading,
            proposal: ProposedViewSize(width: leftWidth, height: bounds.height)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX + CGFloat(placement.centreMinX), y: bounds.midY), anchor: .leading,
            proposal: ProposedViewSize(width: centre, height: bounds.height)
        )
        let trailWidth = min(sizes[3].width, rightColumn)
        let leadWidth = max(0, min(sizes[2].width, rightColumn - trailWidth - (trailWidth > 0 ? Self.leadGap : 0)))
        subviews[2].place(
            at: CGPoint(x: rightX, y: bounds.midY), anchor: .leading,
            proposal: ProposedViewSize(width: leadWidth, height: bounds.height)
        )
        subviews[3].place(
            at: CGPoint(x: rightEnd, y: bounds.midY), anchor: .trailing,
            proposal: ProposedViewSize(width: trailWidth, height: bounds.height)
        )
    }
}
