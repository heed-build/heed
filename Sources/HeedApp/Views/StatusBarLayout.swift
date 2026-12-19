import HeedCore
import SwiftUI

/// The status bar's three columns: left, the centre cluster, right. The columns share the free space as the
/// design's `1fr auto 1fr` does (`StatusBarLadder.place`): the cluster sits on the bar's centre, shifts right when the
/// left column needs more than its half, and never overlaps it. The right column is flush right.
///
/// Subviews, in order: left, centre, right. A missing centre is an `EmptyView` (zero width): the columns then meet in
/// the middle with the gap between them.
struct CentredBarLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        let ideal = subviews.reduce(CGFloat(0)) { $0 + $1.sizeThatFits(.unspecified).width }
        return CGSize(width: proposal.width ?? ideal, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        guard subviews.count == 3 else { return }
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let centre = sizes[1].width
        let widths = StatusBarLadder.Widths(left: sizes[0].width, centre: centre, right: sizes[2].width)
        // The layout holds the bar's own padding (`StatusBarLadder.padding`), so it takes the bar's full width.
        let inset = CGFloat(StatusBarLadder.padding)
        let placement = StatusBarLadder.place(barWidth: Double(bounds.width), widths: widths)
        let originX = bounds.minX
        let leftWidth = min(sizes[0].width, CGFloat(placement.leftColumn))
        let rightWidth = min(sizes[2].width, CGFloat(placement.rightColumn))
        subviews[0].place(
            at: CGPoint(x: bounds.minX + inset, y: bounds.midY), anchor: .leading,
            proposal: ProposedViewSize(width: leftWidth, height: bounds.height)
        )
        subviews[1].place(
            at: CGPoint(x: originX + CGFloat(placement.centreMinX), y: bounds.midY), anchor: .leading,
            proposal: ProposedViewSize(width: centre, height: bounds.height)
        )
        subviews[2].place(
            at: CGPoint(x: bounds.maxX - inset, y: bounds.midY), anchor: .trailing,
            proposal: ProposedViewSize(width: rightWidth, height: bounds.height)
        )
    }
}
