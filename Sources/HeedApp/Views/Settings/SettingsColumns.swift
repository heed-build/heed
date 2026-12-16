import HeedCore
import SwiftUI

/// A page's groups flowing in columns: one at narrow widths, two on a large window. The groups keep their order and
/// the columns fill to about the same height (`SettingsColumnPlan`); a group is never split.
struct SettingsColumns: Layout {
    var rowSpacing: CGFloat = 30

    struct Cache {
        var width: CGFloat = -1
        var heights: [CGFloat] = []
        var columns = 1
        var assignment: [Int] = []
    }

    func makeCache(subviews _: Subviews) -> Cache { Cache() }

    private func measure(_ subviews: Subviews, width: CGFloat, cache: inout Cache) {
        guard cache.width != width || cache.heights.count != subviews.count else { return }
        let columns = SettingsColumnPlan.columns(width: Double(width))
        let columnWidth = (width - CGFloat(columns - 1) * SettingsColumnPlan.gap) / CGFloat(columns)
        cache.width = width
        cache.columns = columns
        cache.heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: columnWidth, height: nil)).height }
        let present = cache.heights.indices.filter { cache.heights[$0] > 0.5 }
        let placed = SettingsColumnPlan.assign(heights: present.map { Double(cache.heights[$0]) }, columns: columns)
        cache.assignment = Array(repeating: 0, count: subviews.count)
        for (slot, index) in present.enumerated() {
            cache.assignment[index] = placed[slot]
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.width ?? 640
        measure(subviews, width: width, cache: &cache)
        var tops = Array(repeating: CGFloat(0), count: cache.columns)
        for index in subviews.indices where cache.heights[index] > 0.5 {
            let column = cache.assignment[index]
            tops[column] += (tops[column] > 0 ? rowSpacing : 0) + cache.heights[index]
        }
        return CGSize(width: width, height: tops.max() ?? 0)
    }

    func placeSubviews(
        in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache: inout Cache
    ) {
        measure(subviews, width: bounds.width, cache: &cache)
        let columns = cache.columns
        let columnWidth = (bounds.width - CGFloat(columns - 1) * SettingsColumnPlan.gap) / CGFloat(columns)
        var tops = Array(repeating: bounds.minY, count: columns)
        var used = Array(repeating: false, count: columns)
        for index in subviews.indices {
            guard cache.heights[index] > 0.5 else {
                subviews[index].place(at: bounds.origin, proposal: ProposedViewSize(width: 0, height: 0))
                continue
            }
            let column = cache.assignment[index]
            if used[column] { tops[column] += rowSpacing }
            used[column] = true
            let x = bounds.minX + CGFloat(column) * (columnWidth + SettingsColumnPlan.gap)
            subviews[index].place(
                at: CGPoint(x: x, y: tops[column]), anchor: .topLeading,
                proposal: ProposedViewSize(width: columnWidth, height: cache.heights[index])
            )
            tops[column] += cache.heights[index]
        }
    }
}

extension SettingsPage {
    /// The pages whose groups flow in columns: those made only of group cards.
    var flowsInColumns: Bool {
        switch self {
        case .general, .notifications, .updates, .worktrees, .goals, .history, .tools: true
        default: false
        }
    }
}
