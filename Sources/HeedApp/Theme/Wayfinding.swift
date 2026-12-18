import HeedCore
import SwiftUI

// The wayfinding pieces of the views system (`design/system`, "Wayfinding", "Left rail", "Content headers"): the main
// switcher's glyphs, the button group of an object's sub-pages, the object header that holds it, and the collapsible
// left rail with its rows and group labels. A view composes these; it does not draw its own strip, crumb or rail.

// MARK: Object header

/// An object page's header row: the title (one line, bold, never decorated), its version quiet beside it, the object's
/// sub-pages as `SegmentedTabs`, and on the right whatever the page wants (status text, glyph buttons). A long title
/// truncates; the group keeps the row and never drops to a strip of its own.
struct ObjectHeader<Trailing: View>: View {
    let title: String
    var version: String?
    var versionHelp: String?
    var items: [ButtonGroupItem] = []
    var selection: String?
    var select: (String) -> Void = { _ in }
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(Theme.ui(CalmType.pageTitle)).lineLimit(1).truncationMode(.tail)
                if let version {
                    Text(version).font(Theme.mono(12)).foregroundStyle(Theme.fg3).fixedSize()
                        .help(versionHelp ?? version)
                }
            }
            .frame(minWidth: 140, alignment: .leading)
            .layoutPriority(0)
            if !items.isEmpty {
                SegmentedTabs(items: items, selection: selection, select: select).layoutPriority(2)
            }
            Spacer(minLength: 8)
            trailing().layoutPriority(1)
        }
        .frame(minHeight: CalmType.headerRowHeight)
    }
}

extension ObjectHeader where Trailing == EmptyView {
    init(
        title: String, version: String? = nil, versionHelp: String? = nil, items: [ButtonGroupItem] = [],
        selection: String? = nil, select: @escaping (String) -> Void = { _ in }
    ) {
        self.init(
            title: title, version: version, versionHelp: versionHelp, items: items, selection: selection,
            select: select, trailing: { EmptyView() }
        )
    }
}

// MARK: Rail footer

/// The foot of a rail (design round 2, audit F-S7): nothing, or one row, 28 points, `fg3`, with a count or a few words
/// on the left and at most one key on the right. Every view's rail ends this way, so the slot reads the same on all of
/// them.
struct RailFooter: View {
    static let height: CGFloat = 28
    let text: String
    var key: String?

    var body: some View {
        HStack {
            Text(text).foregroundStyle(Theme.fg3).lineLimit(1)
            Spacer()
            if let key { KeyCap(text: key) }
        }
        .font(Theme.ui(CalmType.meta))
        .padding(.horizontal, Theme.Space.xl)
        .frame(height: Self.height)
        // The text sits a little above the island's edge, so the space under it matches the gutter.
        .padding(.bottom, Theme.Space.hairline)
    }
}

// MARK: Collapsible rail

private struct RailCollapsedKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Whether the rail around a row is collapsed to glyphs: a `RailRow` draws itself accordingly.
    var railCollapsed: Bool {
        get { self[RailCollapsedKey.self] }
        set { self[RailCollapsedKey.self] = newValue }
    }
}

/// A left rail on an island: a header with its title, its actions and the collapse glyph, then rows. Collapsed, it
/// narrows to glyphs (a dot where something is news) and the state persists per Mac (`RailCollapse`, `rail.toggle`).
/// `id` names the rail in that state. `expanded` is the body while open and `collapsed` the body while shut; the
/// convenience initializer draws one body for both, and its `RailRow`s adapt themselves.
struct CollapsibleRail<Actions: View, Expanded: View, Collapsed: View>: View {
    static var openWidth: CGFloat { 244 }
    static var shutWidth: CGFloat { 64 }

    @Environment(AppModel.self) private var model
    let id: String
    let title: String
    var count: Int?
    /// The window is too narrow for the open rail: it draws shut whatever was chosen, and the choice is kept.
    var forceShut = false
    @ViewBuilder var actions: () -> Actions
    @ViewBuilder var expanded: () -> Expanded
    @ViewBuilder var collapsed: () -> Collapsed
    /// How wide it is while open; a rail whose rows carry more than a label asks for more.
    var openWidth: CGFloat = Self.openWidth

    /// A rail that is its own list's top, as Sessions' is: no title, the actions fill the header (a filter field and a
    /// `+`), and `bar` sits under it, above the scrolling rows (a controls bar).
    var titleless = false
    var bar: AnyView?
    /// On the canvas with no island of its own (design round 2, Insights option 3): the rows sit quiet on it.
    var onCanvas = false
    /// Pinned under the scrolling rows, over a hairline: what is always one click away (Browse's Autopilot).
    var footer: AnyView?

    /// A quiet line under the title (Recall's org).
    var subtitle: String?

    /// The same rail bare on the canvas: no island around it.
    func bare() -> Self {
        var copy = self
        copy.onCanvas = true
        return copy
    }

    /// The same rail with a quiet line under its title.
    func subtitle(_ subtitle: String) -> Self {
        var copy = self
        copy.subtitle = subtitle
        return copy
    }

    /// The same rail, `width` wide while open.
    func width(_ width: CGFloat) -> Self {
        var copy = self
        copy.openWidth = width
        return copy
    }

    /// The same rail with `footer` pinned at its foot.
    func footer(_ footer: some View) -> Self {
        var copy = self
        copy.footer = AnyView(footer)
        return copy
    }

    /// The same rail with no title: its actions fill the header, `bar` is pinned under it.
    func titleless(bar: some View) -> Self {
        var copy = self
        copy.titleless = true
        copy.bar = AnyView(bar)
        return copy
    }

    var body: some View {
        let shut = forceShut || model.isRailCollapsed(id)
        VStack(spacing: 0) {
            header(shut: shut)
            if let bar, !shut { bar }
            ListScroll {
                VStack(spacing: 2) {
                    if shut { collapsed() } else { expanded() }
                }
                .padding(.bottom, 8)
            }
            if let footer {
                Theme.hairline.frame(height: 1).padding(.horizontal, shut ? 14 : 18)
                footer.padding(.vertical, 6)
            }
        }
        .environment(\.railCollapsed, shut)
        .frame(width: shut ? Self.shutWidth : openWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .modifier(RailSurface(bare: onCanvas))
        .axID("rail-\(id)")
    }

    private func header(shut: Bool) -> some View {
        HStack(spacing: 6) {
            if !shut, titleless {
                actions()
            } else if !shut {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(title).font(Theme.ui(13.5, weight: .bold)).foregroundStyle(Theme.fg).lineLimit(1)
                        if let count { Text("\(count)").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3) }
                    }
                    if let subtitle,
                       !subtitle.isEmpty { Text(subtitle).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1) }
                }
                Spacer(minLength: 4)
                actions()
            }
            IconButton(
                "sidebar.left", shut ? "Expand" : "Collapse", command: "rail.toggle", ax: "rail-\(id)-toggle"
            ) { model.perform(CommandInvocation(name: "rail.toggle", arguments: [id])) }
        }
        .frame(maxWidth: .infinity, alignment: shut ? .center : .leading)
        .padding(.leading, shut ? 0 : titleless ? 10 : 18)
        .padding(.trailing, shut ? 0 : titleless ? 10 : 12)
        .padding(.top, titleless ? 10 : 8)
        .padding(.bottom, titleless ? 8 : 6)
    }
}

/// A rail's surface: an island, or nothing when it is bare on the canvas.
private struct RailSurface: ViewModifier {
    let bare: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if bare { content } else { content.railIsland(material: .regular) }
    }
}

extension CollapsibleRail where Expanded == Collapsed {
    /// One body for both states: its `RailRow`s draw as rows open and as glyphs shut.
    init(
        id: String, title: String, count: Int? = nil, forceShut: Bool = false,
        @ViewBuilder actions: @escaping () -> Actions, @ViewBuilder content: @escaping () -> Expanded
    ) {
        self.init(
            id: id, title: title, count: count, forceShut: forceShut, actions: actions, expanded: content,
            collapsed: content
        )
    }
}

extension CollapsibleRail where Actions == EmptyView, Expanded == Collapsed {
    init(
        id: String, title: String, count: Int? = nil, forceShut: Bool = false,
        @ViewBuilder content: @escaping () -> Expanded
    ) {
        self.init(
            id: id, title: title, count: count, forceShut: forceShut, actions: { EmptyView() }, content: content
        )
    }
}

/// A row of a navigation rail: a glyph, a title, a quiet count and its key. Chosen, it is lifted. Collapsed, only the
/// glyph, with a dot where something is news.
struct RailRow: View {
    @Environment(\.railCollapsed) private var shut
    let title: String
    var glyph: String?
    var count: Int?
    /// A count that is not a plain number (`1.2k`, `–`): drawn open in place of `count`, and never a dot shut.
    var countText: String?
    /// News: a blue dot (beside the count open, on the glyph shut).
    var news = false
    var key: String?
    var selected = false
    var help: String?
    var axName: String?
    /// The selected row is Sessions' (`SessionSelFill`) rather than the flat raised one.
    var lit = false
    let action: () -> Void

    var body: some View {
        Group {
            if shut { glyphOnly } else { row }
        }
        .contentShape(Rectangle())
        .tap(radius: 9, hover: !selected, action)
        .help(help ?? title)
        .axID("rail-row-\(axName ?? title.lowercased())")
    }

    private var row: some View {
        HStack(spacing: 10) {
            glyphView.frame(width: 22)
            Text(title).font(Theme.ui(13.5, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Theme.fg : Theme.fg2).lineLimit(1)
            Spacer(minLength: 6)
            if news { Circle().fill(Theme.filter).frame(width: 6, height: 6) }
            if let countText {
                Text(verbatim: countText).font(Theme.ui(12)).foregroundStyle(selected ? Theme.fg3 : Theme.fg4)
            } else if let count, count > 0 {
                Text("\(count)").font(Theme.ui(12)).foregroundStyle(selected ? Theme.fg3 : Theme.fg4)
            }
            if let key { KeyCap(text: key) }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .railSelected(selected, lit: lit)
        .padding(.horizontal, 6)
    }

    private var glyphOnly: some View {
        glyphView
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .railSelected(selected, lit: lit)
            .overlay(alignment: .topTrailing) {
                if news || (count ?? 0) > 0 {
                    Circle().fill(Theme.filter).frame(width: 6, height: 6).padding(.top, 6).padding(.trailing, 6)
                }
            }
            .padding(.horizontal, 8)
    }

    @ViewBuilder private var glyphView: some View {
        if let glyph {
            Image(systemName: glyph).font(.system(size: 14)).foregroundStyle(selected ? Theme.fg : Theme.fg3)
        } else {
            Color.clear.frame(width: 14, height: 14)
        }
    }
}

/// The slot at the right of a foldable group's header, shared by the Sessions groups and the Browse rail's: a quiet
/// chevron while the group is open, a bordered button with the hidden count while it is folded (`4 ›`). The whole
/// header is the hit area; this only draws.
struct FoldSlot: View {
    /// The open chevron's width, so a header that does not fold keeps the same slot.
    static let openWidth: CGFloat = 18

    let folded: Bool
    let count: Int
    var dense = false

    var body: some View {
        if folded {
            HStack(spacing: 4) {
                Text("\(count)").font(Theme.ui(dense ? 11.5 : 12, weight: .semibold))
                Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
            }
            .foregroundStyle(Theme.fg2)
            .padding(.horizontal, 8).frame(height: dense ? 20 : 24)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.hairline2))
            .fixedSize()
            .help("\(count) hidden. Open the group")
        } else {
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.fg3)
                .frame(width: Self.openWidth)
        }
    }
}

/// A group of a rail that folds: which rail and group (the state is kept per Mac, `RailCollapse.groupKey`) and how
/// many rows it holds, shown on the folded header.
struct RailGroupFold {
    let rail: String
    let group: String
    let count: Int
}

/// A navigation rail's group label: quiet, aligned with the rows' content, a faint hairline under it. Shut, only a
/// short hairline, so the groups still read. With `fold` it is a header like the Sessions groups: the gap above it
/// (none for the `first`) carries the fading hairline, the whole 30 pt header is the hit area and folds the group, and
/// the chevron slot shows the hidden count while folded. Shut, a rail does not fold: its glyphs stay.
struct RailGroupLabel: View {
    @Environment(\.railCollapsed) private var shut
    @Environment(AppModel.self) private var model
    let title: String
    /// Something quiet at the label's right end (an add glyph, a count of what is new); not drawn shut.
    var trailing: AnyView?
    var fold: RailGroupFold?
    var first = false

    var body: some View {
        if let fold, !shut {
            foldable(fold)
        } else {
            plain
        }
    }

    private func foldable(_ fold: RailGroupFold) -> some View {
        let folded = model.isRailGroupFolded(rail: fold.rail, group: fold.group)
        return VStack(spacing: 0) {
            GroupGapHairline(
                gap: first ? 4 : CGFloat(SessionListLayout.groupGap),
                hairline: SessionListLayout.hasHairline(first: first)
            )
            HStack(spacing: 6) {
                Text(title).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg).lineLimit(1)
                if !folded { Text("\(fold.count)").font(Theme.ui(12)).foregroundStyle(Theme.fg3) }
                Spacer(minLength: 4)
                if !folded, let trailing { trailing }
                FoldSlot(folded: folded, count: fold.count)
            }
            .padding(.horizontal, 12)
            .frame(height: CGFloat(SessionListLayout.headerHeight))
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
            .tap(radius: CGFloat(SessionListLayout.hoverRadius)) {
                model.perform(CommandInvocation(
                    name: "rail.toggle", arguments: [RailCollapse.groupKey(rail: fold.rail, group: fold.group)]
                ))
            }
            .help(folded ? "Open the group" : "Fold the group")
            .axID("rail-group-\(fold.group)")
        }
    }

    private var plain: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !shut {
                HStack(spacing: 6) {
                    Text(title).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
                    Spacer(minLength: 4)
                    if let trailing { trailing }
                }
                .padding(.leading, 18).padding(.trailing, 12)
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)
                .padding(.horizontal, shut ? 20 : 18)
        }
        .padding(.top, 12)
        .padding(.bottom, 6)
    }
}

/// The space above a group: empty margin with a fading hairline centred in it (not above the first group). It is a
/// margin, never part of the header's hover or hit area, so place it outside whatever takes the tap.
struct GroupGapHairline: View {
    let gap: CGFloat
    var hairline = true
    /// How far in from each edge it starts and ends; the Sessions rail passes `RailGrid.inset`, the edges of its wells.
    var inset = CGFloat(SessionListLayout.hairlineInset)
    /// Fading to nothing at the right, or the same colour edge to edge.
    var fades = true

    var body: some View {
        Color.clear.frame(height: gap)
            .overlay {
                if hairline {
                    LinearGradient(
                        colors: [
                            Theme.fg.opacity(SessionListLayout.hairlineAlpha),
                            fades ? .clear : Theme.fg.opacity(SessionListLayout.hairlineAlpha),
                        ],
                        startPoint: .leading, endPoint: .trailing
                    )
                    .frame(height: SessionListLayout.hairlineHeight)
                    .padding(.horizontal, inset)
                    .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    /// A rail row's selection: the one shared sunken style (`lit` is what Sessions used to ask for its own fill).
    func railSelected(_ selected: Bool, lit _: Bool, radius: CGFloat = 9) -> some View {
        heedSelected(selected, radius: radius)
    }
}
