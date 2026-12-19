import HeedCore
import SwiftUI

// What hangs off a session's row in the rail (design round 2, rows): the one-line helper and run children with their
// tree, the status pill and the mark of the other repos. HeedCore decides the geometry, the states, the order and the
// words (`RailTree`, `HelperChild`, `RowPill`, `RowCluster`, `ExtraReposMark`); this file draws them.

// MARK: The rail's width

private struct RailWidthKey: EnvironmentKey {
    static let defaultValue = 330.0
}

extension EnvironmentValues {
    /// The Sessions island's width, for the rows that give way at a narrow one (`RowCluster`).
    var railWidth: Double {
        get { self[RailWidthKey.self] }
        set { self[RailWidthKey.self] = newValue }
    }
}

// MARK: The tree

/// A glyph the tree joins: the parent's state glyph, or the kind glyph of the child at an index.
enum TreeMark: Hashable {
    case parent
    case child(Int)
}

struct TreeGlyphKey: PreferenceKey {
    static let defaultValue: [TreeMark: Anchor<CGRect>] = [:]

    static func reduce(value: inout [TreeMark: Anchor<CGRect>], nextValue: () -> [TreeMark: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Reports this glyph's frame to the tree drawn over the row and its children.
    func treeGlyph(_ mark: TreeMark) -> some View {
        anchorPreference(key: TreeGlyphKey.self, value: .bounds) { [mark: $0] }
    }
}

/// A session row and the children under it, with the hairline from the row's state glyph to every child's glyph drawn
/// over both. The geometry is `RailTree.connector`, fed the glyphs' measured frames, so the line starts under the
/// parent's glyph whatever the row holds (a second line, a PR glyph, a repo tile above) and in either density.
struct RailTreeGroup<Parent: View, Children: View>: View {
    let childCount: Int
    @ViewBuilder let parent: Parent
    @ViewBuilder let children: Children

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            parent
            if childCount > 0 { children }
        }
        .overlayPreferenceValue(TreeGlyphKey.self) { anchors in
            if childCount > 0 {
                GeometryReader { proxy in
                    let parent = anchors[.parent].map { proxy[$0] }
                    let kids = (0 ..< childCount).compactMap { index in anchors[.child(index)].map { proxy[$0] } }
                    if let parent, kids.count == childCount {
                        TreeLines(connector: RailTree.connector(
                            parent: .init(parent),
                            children: kids.map(RailTree.Frame.init)
                        ))
                    }
                }
                .allowsHitTesting(false)
            }
        }
    }
}

private extension RailTree.Frame {
    init(_ rect: CGRect) {
        self.init(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
    }
}

private struct TreeLines: View {
    let connector: RailTree.Connector?

    var body: some View {
        Path { path in
            guard let line = connector else { return }
            let radius = RailTree.elbowRadius
            // The one vertical, from under the parent's glyph down to the last child's corner.
            for branch in line.branches where branch.curved {
                path.move(to: CGPoint(x: line.x, y: line.top))
                path.addLine(to: CGPoint(x: line.x, y: branch.y - radius))
                path.addArc(
                    center: CGPoint(x: line.x + radius, y: branch.y - radius), radius: radius,
                    startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true
                )
                path.addLine(to: CGPoint(x: branch.toX - 2, y: branch.y))
            }
            // A tee into each child before the last.
            for branch in line.branches where !branch.curved {
                path.move(to: CGPoint(x: line.x, y: branch.y))
                path.addLine(to: CGPoint(x: branch.toX - 2, y: branch.y))
            }
        }
        .stroke(Theme.fg4.opacity(0.8), style: StrokeStyle(lineWidth: CGFloat(RailTree.lineWidth), lineCap: .butt))
    }
}

// MARK: A child row

extension HelperChild.State {
    var tint: Color {
        switch self {
        case .working: Theme.busy
        case .waiting: Theme.block
        case .succeeded: Theme.done
        case .failed: Theme.err
        case .stopped: Theme.fg3
        }
    }

    /// What replaces the kind glyph once the child is not simply working.
    var symbol: String? {
        switch self {
        case .working: nil
        case .waiting: "hand.raised.fill"
        case .succeeded: "checkmark.circle.fill"
        case .failed: "xmark.circle"
        case .stopped: "stop.circle"
        }
    }

    var word: String {
        switch self {
        case .working: "working"
        case .waiting: "waiting for you"
        case .succeeded: "succeeded"
        case .failed: "failed"
        case .stopped: "stopped"
        }
    }
}

/// A helper or a run, on one line under its session: the kind's glyph (the state's once it is not working), the verb
/// and
/// its target, a time pill. Hover shows Stop and Open. A 1 pt hairline under it shows how far it is.
struct HelperChildRow: View {
    @Environment(\.keyVisibility) private var keyVisibility
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    let child: HelperChild
    let index: Int
    let dense: Bool
    let selected: Bool
    var hint: String?
    var typed = ""
    let open: () -> Void
    let stop: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            glyph.frame(width: CGFloat(RailTree.glyphSize), height: CGFloat(RailTree.glyphSize))
                .treeGlyph(.child(index))
            Text(verbatim: child.title)
                .font(Theme.ui(12.5)).foregroundStyle(Theme.fg).lineLimit(1).truncationMode(.tail)
                .layoutPriority(1)
            Spacer(minLength: 4)
            if hovering {
                if child.canStop {
                    IconButton("stop.fill", "Stop it", size: .inline, tint: Theme.fg2, action: stop)
                }
                IconButton("arrow.up.forward.square", "Open it", size: .inline, tint: Theme.fg2, action: open)
            }
            timePill
            if let hint {
                SessionIDChip(id: hint, hint: true, typed: typed)
            }
        }
        .padding(.leading, RailGridChild.leading(keys: keyVisibility))
        .padding(.trailing, CGFloat(RailGrid.contentPad))
        .frame(height: CGFloat(RailTree.childHeight(dense: dense)))
        .overlay(alignment: .bottom) { progress }
        .litRow(selected: selected)
        .padding(.horizontal, CGFloat(RailGrid.inset))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .tap(hover: false, open)
        .help(child.tooltip)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(child.title), \(child.state.word)")
        .axID("session-child-\(child.id)")
    }

    @ViewBuilder private var glyph: some View {
        if let symbol = child.state.symbol {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(child.state.tint)
        } else {
            Image(systemName: child.kindSymbol).font(.system(size: 11)).foregroundStyle(Theme.busy)
        }
    }

    private var timePill: some View {
        Text(verbatim: child.time)
            .font(Theme.mono(11)).foregroundStyle(pillInk).fixedSize()
            .padding(.horizontal, 5).frame(height: 18)
            .background(Capsule()
                .fill(pillInk.opacity(child.state == .working || child.state == .succeeded ? 0.1 : 0.14)))
    }

    private var pillInk: Color {
        switch child.state {
        case .waiting, .failed: child.state.tint
        case .working, .succeeded, .stopped: Theme.fg3
        }
    }

    /// The hairline: filled as far as the plan's steps or the PR's checks say, a moving stretch while nothing says,
    /// none
    /// once it waits or is over. It spans the title to the pill.
    @ViewBuilder private var progress: some View {
        let inset = RailGridChild.leading(keys: keyVisibility) + CGFloat(RailTree.glyphSize) + 6
        switch child.progress {
        case .none:
            EmptyView()
        case let .fraction(done, _):
            GeometryReader { proxy in
                Capsule().fill(Theme.busy).frame(width: max(2, proxy.size.width * done), height: 1)
            }
            .frame(height: 1).padding(.leading, inset).padding(.trailing, CGFloat(RailGrid.contentPad))
            .background(alignment: .leading) { track(inset) }
        case .indeterminate:
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
                GeometryReader { proxy in
                    let width = proxy.size.width
                    let phase = reduceMotion ? 0.3 : context.date.timeIntervalSinceReferenceDate
                        .truncatingRemainder(dividingBy: 1.6) / 1.6
                    Capsule().fill(Theme.busy.opacity(0.9)).frame(width: width * 0.3, height: 1)
                        .offset(x: (width * 1.3) * phase - width * 0.3)
                }
                .frame(height: 1).clipped()
            }
            .padding(.leading, inset).padding(.trailing, CGFloat(RailGrid.contentPad))
            .background(alignment: .leading) { track(inset) }
        }
    }

    private func track(_ inset: CGFloat) -> some View {
        Rectangle().fill(Theme.fg4.opacity(0.35)).frame(height: 1)
            .padding(.leading, inset).padding(.trailing, CGFloat(RailGrid.contentPad))
    }
}

// MARK: The status pill

extension RowPill.Tone {
    /// The tint of the fill and the ink: amber is the colour the app already gives a rate limit and a permission.
    var color: Color {
        switch self {
        case .amber: Theme.block
        case .violet: Theme.ask
        case .red: Theme.err
        case .quiet: Theme.fg3
        }
    }
}

/// The pill in the age's slot: the state's icon and the time, or at a narrow rail the icon alone on a 20 pt disc.
struct RowPillView: View {
    let pill: RowPill
    let form: RowCluster.PillForm

    var body: some View {
        let tint = pill.tone.color
        Group {
            if form == .disc {
                Image(systemName: pill.kind.symbol).font(.system(size: 9.5, weight: .bold)).foregroundStyle(tint)
                    .frame(width: CGFloat(RowCluster.discWidth), height: CGFloat(RowCluster.discWidth))
                    .background(Circle().fill(tint.opacity(0.16)))
            } else {
                HStack(spacing: 3) {
                    Image(systemName: pill.kind.symbol).font(.system(size: 9.5, weight: .bold))
                    if let time = pill.time { Text(time).font(Theme.mono(11.5)) }
                }
                .foregroundStyle(tint).fixedSize()
                .padding(.horizontal, pill.time == nil ? 5 : 7).frame(height: 20)
                .background(Capsule().fill(tint.opacity(0.14)))
            }
        }
        .help(pill.tooltip)
        .accessibilityLabel(pill.tooltip.replacingOccurrences(of: "\n", with: ", "))
        .axID("row-pill")
    }
}

// MARK: The other repos

/// Only the additional repos: up to three tiles overlapped and a `+` when there are more. No text, no digits. A click
/// opens the repos popover, anchored to it.
struct ExtraReposMarkView: View {
    @Environment(AppModel.self) private var model
    let session: Session
    let mark: ExtraReposMark

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: -CGFloat(ExtraReposMark.overlap)) {
                ForEach(Array(mark.shown.enumerated()), id: \.element) { index, repo in
                    OrgTile(org: repo.org, color: repo.color, size: CGFloat(ExtraReposMark.tileSize))
                        .overlay(RoundedRectangle(
                            cornerRadius: CGFloat(ExtraReposMark.tileSize) / 4,
                            style: .continuous
                        )
                        .strokeBorder(Theme.bg, lineWidth: 1))
                        .zIndex(Double(index))
                }
            }
            if mark.more {
                Image(systemName: "plus").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.fg3)
                    .frame(width: 8)
            }
        }
        .frame(width: CGFloat(RowCluster.slot[.extraRepos] ?? 38), alignment: .trailing)
        .tap(radius: 5) { model.openGlance(session, pulls: false) }
        .anchorPreference(key: RailAnchorKey.self, value: .bounds) {
            model.railPopover == .glanceRepos(session.id) ? ["glance": $0] : [:]
        }
        .help(mark.tooltip)
        .accessibilityLabel(mark.tooltip.replacingOccurrences(of: "\n", with: ", "))
        .axID("row-repos-\(session.id)")
    }
}
