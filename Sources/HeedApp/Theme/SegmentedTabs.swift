import HeedCore
import SwiftUI

// The one tab and segmented control (design round 2, rule 8). A capsule track holds items 32 points high with 15 points
// either side; the chosen item is a sunken thumb with its glyph in the accent; counts are quiet text beside the title;
// a live state is a dot, never a suffix word. The title bar's views, a repo's sub-views, Sessions' Repo/Recent/All,
// Settings' choices and every other strip of two or more choices are this, so they cannot drift apart again.

/// One item of `SegmentedTabs`: a title, an optional glyph, a quiet count, a live dot, news, a key.
struct SegmentedItem: Identifiable {
    let id: String
    var title: String
    /// An SF Symbol before the title.
    var glyph: String?
    /// A quiet number after the title; nil or 0 shows none.
    var count: Int?
    /// Something is running there: a small accent dot after the title, in place of a word like "4 running" (the
    /// number goes in `help`, and on the page).
    var live = false
    /// News: a dot after the title.
    var dot = false
    /// Something there needs you: the amber dot at the item's corner.
    var attention = false
    /// What is new there ("3 new"), as a quiet accent chip.
    var badge: Int?
    /// The key that opens it; its cap draws only while HINT shows keys.
    var key: String?
    var help: String?
}

/// The old name of an item, for the places that still say it.
typealias ButtonGroupItem = SegmentedItem

struct SegmentedTabs: View {
    let items: [SegmentedItem]
    let selection: String?
    let select: (String) -> Void
    /// The accessibility id prefix of an item (`pane-tab-<id>`); nil for a control whose ids are positions.
    var ax: String? = "pane-tab"
    /// The selection thumb's glass morphs from one item to the next within this namespace.
    @Namespace private var thumbSpace
    @Environment(\.insideGlass) private var insideGlass
    @Environment(\.frostedTick) private var tick
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The thumb is glass while glass is on and nothing glass is above this control (a rail's is the sunken thumb).
    private var glassThumb: Bool {
        GlassPlan.chromeIsGlass(
            enabled: FrostedLive.state.enabled,
            mode: FrostedLive.state.mode,
            insideGlass: insideGlass
        )
    }

    var body: some View {
        GlassGroup { row }
            .clipped()
            .padding(CGFloat(SegmentedMetrics.trackPadding))
            .background { SegmentedTrack() }
    }

    private var row: some View {
        let glass = glassThumb
        return DroppingRow(spacing: CGFloat(SegmentedMetrics.itemGap)) {
            ForEach(items) { item in
                SegmentedTabItem(item: item, on: item.id == selection, glass: glass, space: thumbSpace)
                    .axID(ax.map { "\($0)-\(item.id)" } ?? "")
                    .tap(radius: Theme.Radius.inset, hover: item.id != selection) { select(item.id) }
                    .help(item.help ?? item.title)
                    .layoutValue(key: DroppingRow.Pinned.self, value: item.id == selection)
            }
        }
        .animation(
            GlassPlan.morphs(glass: glass, reduceMotion: reduceMotion) ? .snappy(duration: 0.28) : nil,
            value: selection
        )
    }
}

/// The capsule the items sit in: a raised track with a hairline edge, lighter than the island under it.
struct SegmentedTrack: View {
    var body: some View {
        Capsule(style: .continuous).fill(Theme.raised)
            .overlay(Capsule(style: .continuous).strokeBorder(Theme.hairline2, lineWidth: 1))
            .shadow(color: Theme.shadow(0.35), radius: 1, y: 1)
    }
}

private struct SegmentedTabItem: View {
    let item: SegmentedItem
    let on: Bool
    var glass = false
    var space: Namespace.ID

    var body: some View {
        HStack(spacing: 7) {
            if let glyph = item.glyph {
                Image(systemName: glyph).font(.system(size: 12.5))
                    .foregroundStyle(on ? Theme.accent : Theme.glassInk(.fg3, onGlass: glass))
            }
            Text(item.title)
            if let count = item.count, count > 0 {
                Text("\(count)").font(Theme.ui(CalmType.meta)).foregroundStyle(Theme.glassInk(.fg3, onGlass: glass))
            }
            if item.live { Circle().fill(Theme.accent).frame(width: 6, height: 6) }
            if item.dot { Circle().fill(Theme.accent).frame(width: 6, height: 6) }
            if let badge = item.badge {
                Text("\(badge) new").font(Theme.ui(11)).foregroundStyle(Theme.accent)
                    .padding(.horizontal, 6).frame(height: 18)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.chip).fill(Theme.accent.opacity(0.14)))
            }
            if let key = item.key { KeyCap(text: key) }
        }
        .font(Theme.ui(12.5, weight: on ? .semibold : .regular))
        .foregroundStyle(on ? Theme.fg : Theme.fg2)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, CGFloat(SegmentedMetrics.sidePadding))
        .frame(height: CGFloat(SegmentedMetrics.itemHeight))
        .modifier(SelectionThumb(on: on, glass: glass, space: space))
        .overlay(alignment: .topTrailing) {
            if item.attention {
                Circle().fill(Theme.block).frame(width: 6, height: 6).padding(.top, 5).padding(.trailing, 6)
            }
        }
        .contentShape(Rectangle())
    }
}

/// The chosen item's thumb. On glass the glass is the item's own (`glassEffect` on the item, not on a clear view in its
/// background): the label is the glass's content and is drawn above it. As a sibling in the container the glass was
/// rendered over the label, which left an empty capsule. A low tint keeps the label's contrast in both themes.
private struct SelectionThumb: ViewModifier {
    let on: Bool
    let glass: Bool
    var space: Namespace.ID

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.inset + 2, style: .continuous)
        if on, glass {
            // One thumb, one glass: the same id in the next item morphs it across.
            if ShotMode.simGlass {
                content.simGlass(in: shape, tint: Theme.accent.opacity(GlassPlan.thumbTintAlpha))
            } else {
                content
                    .glassEffect(.regular.tint(Theme.accent.opacity(GlassPlan.thumbTintAlpha)), in: shape)
                    .glassEffectID("selection", in: space)
            }
        } else if on {
            content.background { Sunken(radius: Theme.Radius.inset + 2) }
        } else {
            content
        }
    }
}

/// A row that drops whole items from its end when the room is short (mono is wider than the sans it was drawn for),
/// never clipping one; the chosen one stays. A dropped item is still reachable by its key.
private struct DroppingRow: Layout {
    struct Pinned: LayoutValueKey { static let defaultValue = false }
    var spacing: CGFloat

    private func shown(_ sizes: [CGSize], pinned: [Bool], room: CGFloat) -> [Bool] {
        var keep = Array(repeating: true, count: sizes.count)
        func width() -> CGFloat {
            let kept = zip(sizes, keep).filter(\.1).map(\.0.width)
            return kept.reduce(0, +) + spacing * CGFloat(max(kept.count - 1, 0))
        }
        var index = sizes.count - 1
        while width() > room, index >= 0 {
            if !pinned[index] { keep[index] = false }
            index -= 1
        }
        return keep
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let room = proposal.width ?? .infinity
        let keep = shown(sizes, pinned: subviews.map { $0[Pinned.self] }, room: room)
        let kept = zip(sizes, keep).filter(\.1).map(\.0)
        let width = kept.map(\.width).reduce(0, +) + spacing * CGFloat(max(kept.count - 1, 0))
        return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let keep = shown(sizes, pinned: subviews.map { $0[Pinned.self] }, room: bounds.width)
        var x = bounds.minX
        for (index, subview) in subviews.enumerated() {
            if keep[index] {
                subview.place(
                    at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(sizes[index])
                )
                x += sizes[index].width + spacing
            } else {
                subview.place(at: CGPoint(x: -10000, y: bounds.midY), anchor: .leading, proposal: .zero)
            }
        }
    }
}
