import AppKit
import HeedCore
import SwiftUI

/// Tabs and the focused tab's split panes.
struct CenterArea: View {
    @Environment(AppModel.self) private var model
    /// The presentation last drawn: what makes the narrow thresholds sticky (`PanePresentation`).
    @State private var drawn: PanePresentation.Mode?

    /// The sides of the section the panes reach: a tab bar, a strip, a helper split or a foot line between a pane and
    /// the section's edge leaves that corner to what is there, so the pane's ring is square against it.
    private var paneEdges: PaneEdges {
        var edges = PaneEdges.all
        let session = model.currentSession
        if PaneChrome.showsTabBar(tabCount: model.currentTabs.count) || session?.unheard != nil
            || session.flatMap({ model.resumeBanner(for: $0) }) != nil
            || session.flatMap({ model.handoverOffer(for: $0) }) != nil { edges.remove(.top) }
        let foot = session.map { model.helperLine(for: $0) != nil
            || (model.view == .sessions && model.panelFootLine(for: $0) != nil)
        } ?? false
        if foot || model.visibleHelper != nil { edges.remove(.bottom) }
        return edges
    }

    /// How the tab's panes are drawn in `width` points: `[panes]` and the terminal's own cell decide.
    private func presentation(of tab: PaneTab, width: Double, height: Double) -> PanePresentation {
        PanePresentation.resolve(
            .init(
                tree: tab.tree, focused: tab.focused, userZoomed: tab.zoomed,
                autoTab: model.config.panes.autoTab && (!ShotMode.active || ShotPeek.folds),
                area: width, cellWidth: TerminalSurfaces.shared.cellWidth(), minColumns: model.config.panes.minColumns,
                height: height, cellHeight: TerminalSurfaces.shared.cellHeight(), minRows: model.config.panes.minRows,
                headerHeight: PaneChrome.headerHeight(tabCount: model.currentTabs.count)
            ),
            previous: drawn
        )
    }

    /// What the helper split under the panes takes of the room (`HelperSplit`), so the panes are measured in what
    /// they really get.
    private func helperHeight(in total: Double) -> Double {
        guard model.visibleHelper != nil else { return 0 }
        return (total * (model.helpers.zoomed ? 0.85 : 0.5)).rounded() + 1
    }

    var body: some View {
        VStack(spacing: 0) {
            // One tab has no bar: the focused pane's header carries the controls (`PaneChrome`).
            if PaneChrome.showsTabBar(tabCount: model.currentTabs.count) { TabStrip().shotRegion(.tabStrip) }
            // heed can't hear its agent pane: restarting it reconnects. Otherwise its agent is not running, and its
            // conversation can be picked up again.
            if let session = model.currentSession, let unheard = session.unheard {
                UnheardStrip(session: session.id, unheard: unheard).id(session.id)
            } else if let session = model.currentSession, let offer = model.handoverOffer(for: session) {
                HandoverOfferStrip(offer: offer).id(session.id)
            } else if let session = model.currentSession, let offer = model.resumeBanner(for: session) {
                ResumeBannerStrip(offer: offer).id(session.id)
            }
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    if let tab = model.currentTab {
                        let presentation = presentation(
                            of: tab, width: geometry.size.width,
                            height: max(geometry.size.height - helperHeight(in: geometry.size.height), 0)
                        )
                        Group {
                            if tab.zoomed, let pane = tab.tree.panes.first(where: { $0.id == tab.focused }) {
                                PaneView(
                                    pane: pane,
                                    number: (tab.tree.panes.firstIndex(of: pane) ?? 0) + 1,
                                    tab: tab,
                                    edges: paneEdges
                                )
                            } else if presentation.folds {
                                // Too narrow for the split: the focused pane fills the area and each pane held back
                                // is a strip under it. The layout is the tab's own and is not touched.
                                GeometryReader { area in
                                    VStack(spacing: 0) {
                                        PaneTreeView(
                                            tree: presentation.shown, tab: tab, edges: paneEdges.subtracting(.bottom)
                                        )
                                        .frame(
                                            height: max(area.size.height - presentation.stripsHeight, 0),
                                            alignment: .top
                                        )
                                        .clipped()
                                        PanePeekStrips(peeked: presentation.peeked, tab: tab, edges: paneEdges)
                                    }
                                }
                            } else if presentation.mode == .stacked {
                                // Too narrow for the panes side by side and tall enough for each to keep its rows:
                                // the splits that do not fit are drawn one above the other, the layout untouched.
                                PaneTreeView(tree: presentation.shown, tab: tab, edges: paneEdges)
                                    .environment(\.paneSizing, PaneSizing(
                                        minimumWidth: PaneSizing.standard.minimumWidth,
                                        minimumHeight: presentation.paneHeight, divider: PaneSizing.standard.divider
                                    ))
                            } else {
                                PaneTreeView(tree: tab.tree, tab: tab, edges: paneEdges)
                            }
                        }
                        .onChange(of: presentation.mode) { drawn = presentation.mode }
                        .onChange(of: presentation, initial: true) {
                            model.stackedPanes = presentation.mode == .stacked && !tab.zoomed ? presentation.shown : nil
                        }
                        .onDisappear { model.stackedPanes = nil }
                        .shotRegion(.panes)
                        // A pane's terminal must survive re-layout (splits, zoom); identity is the pane id, not
                        // position.
                        .id(tab.id)
                    } else {
                        EmptyCenter()
                    }
                    if let helper = model.visibleHelper {
                        Theme.line.frame(height: 1)
                        HelperSplit(helper: helper)
                            .frame(height: (geometry.size.height * (model.helpers.zoomed ? 0.85 : 0.5)).rounded())
                            .clipped()
                    }
                }
            }
            // The lines at the foot of the session's panes, most urgent first (`SessionFoot`): helpers on its PRs
            // (never typed in; gW watches the one, or lists them over the line), the panel's (an offer, a verdict, a
            // held PR; gL). A growing session offers no line: Make it a goal is `gP`, the context menu and Autopilot.
            if let session = model.currentSession {
                let helpers = model.helperLine(for: session)
                let panel = model.view == .sessions ? model.panelFootLine(for: session) : nil
                VStack(spacing: 0) {
                    ForEach(SessionFoot.order(helpers: helpers, panel: panel?.urgency), id: \.self) { line in
                        switch line {
                        case .helpers:
                            if let helpers {
                                if model.helpers.listOpen { SessionHelperList(line: helpers) }
                                SessionHelperLineView(line: helpers).id(session.id)
                            }
                        case .panel:
                            if let panel { SessionPanelLineView(session: session, line: panel).id(session.id) }
                        }
                    }
                }
                .shotRegion(.sessionFoot)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if model.view == .sessions, let promotion = model.goalPromotion,
               promotion.session == model.currentSession?.id
            {
                PromotionPopover(promotion: promotion).padding(.trailing, 16).padding(.bottom, 40)
            } else if model.view == .sessions, let session = model.currentSession,
                      model.sessionPanel.open == session.id, let look = model.panelLook(session.id)
            {
                SessionPanelPopover(
                    session: session, look: look, held: model.sessionPanel.holds[session.id]?.look != nil
                )
                .padding(.trailing, 16).padding(.bottom, 56)
            }
        }
        .onChange(of: model.currentSession?.id) {
            model.closePromotionIfMoved()
            model.panelSessionMoved()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .zenPaneBackground()
    }
}

private struct TabStrip: View {
    @Environment(AppModel.self) private var model
    /// Each tab's width as drawn, for working out where a dragged tab lands.
    @State private var widths: [String: Double] = [:]
    /// The tab being dragged and how far, while it is.
    @State fileprivate var dragging: (id: String, offset: Double)?

    var body: some View {
        let tabs = model.currentTabs
        let strip = tabs.map { widths[$0.id] ?? 0 }
        let dragIndex = dragging.flatMap { drag in tabs.firstIndex { $0.id == drag.id } }
        let target = dragIndex.map { TabDrag.target(dragging: $0, by: dragging?.offset ?? 0, widths: strip) }
        HStack(spacing: 0) {
            // The tabs scroll when they are more than the width holds (a narrow window), `+` after the last; the
            // pane tools stay put. A strip that sized itself to its tabs pushed the whole centre wider than the window.
            ScrollViewReader { scroller in
                ListScroll(.horizontal, indicators: false) {
                    HStack(spacing: 0) {
                        ForEach(Array(tabs.enumerated()), id: \.element.id) { index, tab in
                            let on = index == model.currentTabIndex
                            HStack(spacing: 8) {
                                tabGlyph(index: index, tab: tab)
                                Text(tab.title).lineLimit(1).fixedSize()
                                TabCloseButton { model.closeTab(index) }
                            }
                            .font(Theme.ui(12.5, weight: on ? .semibold : .regular))
                            .foregroundStyle(on ? Theme.fg : Theme.fg3)
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .overlay(alignment: .bottom) { if on { Theme.inverse.frame(height: 2) } }
                            .contentShape(Rectangle())
                            .background(GeometryReader { geometry in
                                Color.clear.preference(key: TabWidths.self, value: [tab.id: geometry.size.width])
                            })
                            .tap { model.selectTab(index) }
                            .rightClickMenu { model.rightClickTab(index) } _: { model.tabMenu(tab.id) }
                            // Dragged along the strip, the tab follows the pointer and the others make room; let go, it
                            // moves.
                            .offset(x: shift(of: index, dragIndex: dragIndex, target: target, strip: strip))
                            .zIndex(dragIndex == index ? 1 : 0)
                            .id(tab.id)
                            .animation(.easeOut(duration: 0.12), value: target)
                            .gesture(
                                DragGesture(minimumDistance: 5)
                                    .onChanged { dragging = (tab.id, $0.translation.width) }
                                    .onEnded { value in
                                        let destination = TabDrag.target(
                                            dragging: index, by: value.translation.width, widths: strip
                                        )
                                        var quiet = Transaction()
                                        quiet.disablesAnimations = true
                                        withTransaction(quiet) {
                                            dragging = nil
                                            if destination != index { model.moveTab(from: index, to: destination) }
                                        }
                                    }
                            )
                        }
                        // `+` sits right after the last tab.
                        IconButton(
                            paneToolSymbol(PaneChrome.newTab.command),
                            PaneChrome.newTab.title,
                            command: PaneChrome.newTab.command
                        )
                        .padding(.leading, 4)
                    }
                }
                .onChange(of: model.currentTabIndex) { _, index in
                    if tabs.indices.contains(index) { scroller.scrollTo(tabs[index].id) }
                }
            }
            PaneToolCluster(
                tools: PaneChrome.barTools(
                    tabCount: tabs.count, paneCount: model.currentTab?.tree.panes.count ?? 1
                )
            )
            .padding(.horizontal, 12)
        }
        .frame(height: 40)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
        .onPreferenceChange(TabWidths.self) { widths = $0 }
    }
}

private extension TabStrip {
    /// How far a tab is drawn from where it sits: the dragged one follows the pointer, the others make room.
    func shift(of index: Int, dragIndex: Int?, target: Int?, strip: [Double]) -> Double {
        guard let from = dragIndex else { return 0 }
        if from == index { return dragging?.offset ?? 0 }
        guard let target else { return 0 }
        return TabDrag.shift(of: index, dragging: from, to: target, widths: strip)
    }

    /// A tab's own state: the session's for the first, a run's for a helper's, the last exit of a pinned task.
    @ViewBuilder func tabGlyph(index: Int, tab: PaneTab) -> some View {
        if index == 0, let session = model.currentSession {
            StateGlyph(state: session.state.state, guessed: session.state.source == .guessed, size: 11)
        } else if let helper = tab.tree.panes.first(where: { $0.role == .helper }) {
            // A get it green / get it merged run: its own agent's state.
            StateGlyph(state: model.runStates[helper.id] ?? .idle, size: 11)
        } else if let task = tab.tree.panes.first(where: { $0.role == .task }), let code = model.taskResults[task.id] {
            // A pinned task's last run: done when it passed, a red square when it failed.
            if code == 0 {
                StateGlyph(state: .done, size: 11)
            } else {
                RoundedRectangle(cornerRadius: 2).fill(Theme.err).frame(width: 9, height: 9)
            }
        }
    }
}

private struct TabWidths: PreferenceKey {
    static let defaultValue: [String: Double] = [:]
    static func reduce(value: inout [String: Double], nextValue: () -> [String: Double]) {
        value.merge(nextValue()) { $1 }
    }
}

/// A tab's ×: closes the tab (asking first when the agent is in it).
private struct TabCloseButton: View {
    let action: () -> Void

    var body: some View {
        // The 24 pt target overlaps the tab's padding; the layout keeps the tab's 16.
        IconButton("xmark", "Close tab", command: "tab.close", size: .inline, action: action)
            .frame(width: 16, height: 16)
    }
}

private struct PaneTreeView: View {
    let tree: PaneTree
    let tab: PaneTab
    /// Where this subtree sits in the tab's tree, for naming the split a divider belongs to.
    var path: PaneTree.SplitPath = []
    /// The sides of the section this subtree touches.
    var edges: PaneEdges = .all

    var body: some View {
        switch tree {
        case let .leaf(pane):
            PaneView(pane: pane, number: (tab.tree.panes.firstIndex(of: pane) ?? 0) + 1, tab: tab, edges: edges)
        case .split:
            SplitView(tree: tree, tab: tab, path: path, edges: edges)
        }
    }
}

private struct PaneSizingKey: EnvironmentKey { static let defaultValue = PaneSizing.standard }

private extension EnvironmentValues {
    /// What a split keeps each side at least: the standard minimums, taller while the panes are stacked (`min_rows`).
    var paneSizing: PaneSizing {
        get { self[PaneSizingKey.self] }
        set { self[PaneSizingKey.self] = newValue }
    }
}

/// Two sides and the divider between them. Dragging the divider resizes them live, at most once a frame, and the ratio
/// is kept when it is let go; a double-click makes the split equal again.
private struct SplitView: View {
    @Environment(AppModel.self) private var model
    let tree: PaneTree
    let tab: PaneTab
    let path: PaneTree.SplitPath
    let edges: PaneEdges
    /// The ratio shown while the divider is dragged; nil when the tree's own is.
    @State private var live: Double?
    /// The first side's extent when the drag began.
    @State private var dragStart: Double?
    @State private var throttle = FrameThrottle()
    /// A ratio the throttle held back, shown at the next frame unless a newer one replaced it.
    @State private var pending: Double?

    @Environment(\.zenFlat) private var zenFlat
    @Environment(\.paneSizing) private var sizing
    /// How far either side of the 1-point line the divider can be grabbed.
    private let grab = 3.0

    var body: some View {
        if case let .split(axis, first, second, _) = tree {
            GeometryReader { geometry in
                let horizontal = axis == .horizontal
                let sides = edges.split(axis)
                let total = horizontal ? geometry.size.width : geometry.size.height
                let extent = sizing.firstExtent(of: live.map { tree.settingRatio($0, at: []) } ?? tree, total: total)
                Group {
                    if horizontal {
                        HStack(spacing: sizing.divider) {
                            PaneTreeView(tree: first, tab: tab, path: path + [.first], edges: sides.first)
                                .frame(width: extent)
                            PaneTreeView(tree: second, tab: tab, path: path + [.second], edges: sides.second)
                        }
                    } else {
                        VStack(spacing: sizing.divider) {
                            PaneTreeView(tree: first, tab: tab, path: path + [.first], edges: sides.first)
                                .frame(height: extent)
                            PaneTreeView(tree: second, tab: tab, path: path + [.second], edges: sides.second)
                        }
                    }
                }
                // Shots render with SwiftUI alone, which cannot draw an AppKit view; there is nothing to drag there.
                .overlay(alignment: .topLeading) {
                    if !ShotMode.active { handle(axis, extent: extent, size: geometry.size) }
                }
            }
            .background(zenFlat ? Theme.fg.opacity(ZenInk.hairline) : Theme.line)
        }
    }

    private func handle(_ axis: PaneTree.Axis, extent: Double, size: CGSize) -> some View {
        let horizontal = axis == .horizontal
        let total = horizontal ? size.width : size.height
        return DividerHandle(
            axis: axis,
            dragged: { dragged($0, from: extent, total: total) },
            released: { released($0, total: total) },
            reset: { model.resetSplit(at: path) }
        )
        .frame(
            width: horizontal ? sizing.divider + 2 * grab : size.width,
            height: horizontal ? size.height : sizing.divider + 2 * grab
        )
        .offset(x: horizontal ? extent - grab : 0, y: horizontal ? 0 : extent - grab)
    }

    private func dragged(_ delta: Double, from extent: Double, total: Double) {
        let start = dragStart ?? extent
        dragStart = start
        let ratio = sizing.ratio(forFirstExtent: start + delta, of: tree, total: total)
        let now = CACurrentMediaTime()
        if throttle.admit(at: now) {
            pending = nil
            live = ratio
            return
        }
        let waiting = pending != nil
        pending = ratio
        guard !waiting else { return }
        let wait = throttle.wait(at: now)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(wait))
            guard let next = pending, dragStart != nil else { return }
            pending = nil
            _ = throttle.admit(at: CACurrentMediaTime())
            live = next
        }
    }

    private func released(_ delta: Double, total: Double) {
        guard let start = dragStart else { return }
        let ratio = sizing.ratio(forFirstExtent: start + delta, of: tree, total: total)
        model.setSplitRatio(ratio, at: path)
        live = nil
        dragStart = nil
        pending = nil
        throttle.reset()
    }
}

/// The grab area over a divider: a resize pointer on hover, a drag that reports how far it moved along the split, and
/// a double-click. An AppKit view so it sits above the terminals beside it and gets the mouse before they do.
private struct DividerHandle: NSViewRepresentable {
    let axis: PaneTree.Axis
    let dragged: (Double) -> Void
    let released: (Double) -> Void
    let reset: () -> Void

    func makeNSView(context _: Context) -> DividerHandleView { DividerHandleView() }

    func updateNSView(_ view: DividerHandleView, context _: Context) {
        view.axis = axis
        view.dragged = dragged
        view.released = released
        view.reset = reset
    }
}

final class DividerHandleView: NSView {
    var axis: PaneTree.Axis = .horizontal {
        didSet { if axis != oldValue { window?.invalidateCursorRects(for: self) } }
    }

    var dragged: (Double) -> Void = { _ in }
    var released: (Double) -> Void = { _ in }
    var reset: () -> Void = {}
    private var start: NSPoint?
    private var hovering = false { didSet { needsDisplay = true } }

    private var cursor: NSCursor { axis == .horizontal ? .resizeLeftRight : .resizeUpDown }

    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }

    override func resetCursorRects() { addCursorRect(bounds, cursor: cursor) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self
        ))
    }

    override func mouseEntered(with _: NSEvent) { hovering = true }
    override func mouseExited(with _: NSEvent) { hovering = false }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            start = nil
            reset()
            return
        }
        start = event.locationInWindow
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let delta = delta(event) else { return }
        cursor.set()
        dragged(delta)
    }

    override func mouseUp(with event: NSEvent) {
        guard let delta = delta(event) else { return }
        start = nil
        needsDisplay = true
        released(delta)
    }

    /// How far the pointer moved along the split since the press: right, or down (the window's y grows upward).
    private func delta(_ event: NSEvent) -> Double? {
        guard let start else { return nil }
        let point = event.locationInWindow
        return axis == .horizontal ? point.x - start.x : start.y - point.y
    }

    override func draw(_: NSRect) {
        guard hovering || start != nil else { return }
        NSColor.labelColor.withAlphaComponent(start != nil ? 0.35 : 0.2).setFill()
        let line = axis == .horizontal
            ? NSRect(x: bounds.midX - 1, y: 0, width: 2, height: bounds.height)
            : NSRect(x: 0, y: bounds.midY - 1, width: bounds.width, height: 2)
        line.fill()
    }
}

/// `@devbox ~/code/wt/flake-hunt · connected · direct · 24 ms`, tinted in the host's colour.
private struct RemotePaneStrip: View {
    @Environment(AppModel.self) private var model
    let host: String
    let path: String

    var body: some View {
        let palette = HostPalette.color(for: host, configured: model.config.hosts[host]?.color)
        let (text, color) = link
        HStack(spacing: 8) {
            Text("@\(host)").font(Theme.mono(11, weight: .semibold)).foregroundStyle(palette.foreground)
            Text(path).font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1).truncationMode(.middle)
            Spacer()
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).font(Theme.mono(11)).foregroundStyle(color)
        }
        .padding(.horizontal, 10)
        .frame(height: 22)
        .background(palette.swatch.opacity(0.10))
        .overlay(alignment: .bottom) { palette.swatch.opacity(0.35).frame(height: 1) }
        .shotRegion(.hostStrip)
    }

    private var link: (String, Color) {
        switch model.hostStatus(host) {
        // Over the tailnet the link says how traffic goes: `direct · 12 ms`, `via relay fra · 48 ms`.
        case let .connected(info):
            info.zmxPath == nil
                ? ("connected · \(info.linkSummary) · not persistent", Theme.block)
                : ("connected · \(info.linkSummary)", Theme.done)
        case .unknown: ("checking…", Theme.fg3)
        case .needsAuth: ("ssh needs your key · a", Theme.ask)
        case .hostKeyChanged: ("host key changed · blocked", Theme.err)
        case .unknownHostKey: ("host key not known", Theme.block)
        case .tailscale(.notInstalled): ("Tailscale is not installed · gH", Theme.block)
        case .tailscale(.off): ("Tailscale is off", Theme.block)
        case .tailscale(.needsLogin): ("sign in to Tailscale · gH", Theme.ask)
        case .tailscale(.checkAuth): ("Tailscale SSH wants you to confirm · gH", Theme.ask)
        case let .offline(_, lastSeen):
            ("offline" + (lastSeen.map { " · last seen \(Clock.relative($0))" } ?? ""), Theme.fg3)
        }
    }
}

private struct PaneView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.zenFlat) private var zenFlat
    let pane: PaneSpec
    let number: Int
    let tab: PaneTab
    /// The sides of the section this pane touches: only the corners on two of them are round.
    let edges: PaneEdges

    var body: some View {
        // The Runs card holds the keys: no pane of the agent's card is the active one.
        let active = pane.id == tab.focused && !model.runsFocused
        let shape = PaneShape(edges: PaneChrome.roundedEdges(edges, flat: zenFlat))
        VStack(spacing: 0) {
            // A pane on a host: a slim tinted strip saying where, how the link is, and how fast. Local panes have none.
            if let host = pane.location.hostName { RemotePaneStrip(host: host, path: pane.directory) }
            // Zen: one pane is the terminal alone; with several the headers say which is which.
            if PaneChrome.showsHeader(flat: zenFlat, paneCount: tab.tree.panes.count) { header(active: active) }

            // The getting-ready card stands in for the agent's pane until its steps end; after a failed step it stays
            // over the agent, which has started.
            if pane.role == .plan {
                // View-only: heed draws it, no terminal. A plan that is gone leaves nothing (the layout drops the pane).
                if let plan = model.currentPlan { PlanPaneView(plan: plan) }
                Spacer(minLength: 0)
            } else if let run = model.toolchainRuns[pane.id], !run.agentStarted {
                ToolchainCardView(run: run)
            } else {
                if let run = model.toolchainRuns[pane.id] { ToolchainStripView(run: run) }
                // The tutor's agents are scripted too: no shell, so nothing typed there reaches a real one.
                // `.id(pane.id)`: a narrow tab draws one pane at one place in the view tree, and which pane that is
                // changes with the focus. Without an identity SwiftUI would keep the representable it made for the
                // first pane and only update it, so the header changed and the terminal stayed (`makeNSView` runs
                // once per identity).
                if ShotMode.active || model.tutor != nil {
                    FakeTerminal(pane: pane).id(pane.id)
                } else {
                    TerminalPane(
                        pane: pane,
                        sessionID: model.currentSession?.id ?? "",
                        isFocused: active && model.mode == .insert,
                        focusRequest: model.terminalFocusRequest
                    )
                    .id(pane.id)
                }
            }
        }
        .zenPaneBackground()
        // The terminal is an AppKit view with square corners: clipping to the section's shape keeps it.
        .clipShape(shape)
        // The ring has a margin of its own around the pane (`PaneChrome.ringWidth`), drawn behind it: an AppKit
        // terminal
        // paints over a SwiftUI overlay, so a ring laid on top never showed in INSERT. The blue ring is only on the
        // pane
        // your keys go to (INSERT); in NORMAL the focused pane has a quiet hairline, any other none.
        .padding(CGFloat(PaneChrome.inset(flat: zenFlat)))
        .background {
            let ring = PaneChrome.ring(paneFocused: active, insert: model.mode == .insert, flat: zenFlat)
            ZStack {
                shape.fill(zenFlat ? Theme.zenField : Theme.pane)
                switch ring {
                case .input: shape.strokeBorder(Theme.busy, lineWidth: CGFloat(PaneChrome.ringWidth))
                case .quiet: shape.strokeBorder(Theme.fg4.opacity(0.5), lineWidth: 1)
                case .none: EmptyView()
                }
            }
            .allowsHitTesting(false)
        }
        .overlay(alignment: .topLeading) {
            if let hint = model.hintLabel(for: .pane(pane.id)) { HintBadge(label: hint).padding(30) }
        }
        .contentShape(Rectangle())
        // hover-exempt: the terminal surface: a click focuses the pane, the terminal sets its own cursor
        .onTapGesture { model.clickedPane(pane.id) }
    }

    /// The pane's header: its number (what a jump key says), the state glyph, what runs in it and where, and, on the
    /// focused pane of a tab with no bar, the tab's controls, right-aligned.
    private func header(active: Bool) -> some View {
        let tabs = model.currentTabs.count
        let panes = tab.tree.panes.count
        let tools = active ? PaneChrome.headerTools(tabCount: tabs, paneCount: panes) : []
        let carriesTools = active && !PaneChrome.showsTabBar(tabCount: tabs)
        return HStack(spacing: 8) {
            Text("\(number)")
                .font(Theme.mono(10.5, weight: .semibold))
                .foregroundStyle(active ? Theme.fg2 : Theme.fg3)
            glyph
            Text(pane.title).font(Theme.mono(12, weight: .medium)).foregroundStyle(active ? Theme.fg : Theme.fg2)
            if let detail { Text("· \(detail)").foregroundStyle(Theme.fg3) }
            if pane.role == .agent, let run = model.toolchainRuns[pane.id], run.phase != .finished {
                Text("· getting ready").foregroundStyle(Theme.busy)
            } else if pane.role == .agent, let session = model.currentSession {
                // Waiting on you: the hand (or the question mark) is the glyph above, and the words say what it wants.
                // The prompt itself is in the terminal below; heed answers nothing for you.
                if SessionRowText.light(state: session.state.state, unheard: session.unheard != nil) != .none {
                    Text("· \(wants(session))").foregroundStyle(stateColor(session.state.state))
                } else {
                    Text(session.state.state.rawValue).foregroundStyle(stateColor(session.state.state))
                }
            }
            Spacer(minLength: 8)
            // The plan is one tap away while the session has one, and the same button puts it away again: sunken while
            // the
            // plan is open, a dot on it when the plan changed since it was last in view.
            if pane.role == .agent, model.currentPlan != nil {
                IconButton(
                    "checklist",
                    "Plan",
                    command: "pane.plan",
                    size: .inline,
                    active: model.planShown,
                    ax: "pane-plan"
                )
                .overlay(alignment: .topTrailing) {
                    if model.planChangedWhileHidden {
                        Circle().fill(Theme.busy).frame(width: 5, height: 5).allowsHitTesting(false)
                    }
                }
            }
            if carriesTools {
                PaneToolCluster(tools: tools)
            }
            // A pane that is not the agent can be closed from its header; the agent's is closed by closing its tab.
            if panes > 1, pane.role != .agent {
                IconButton("xmark", "Close pane", command: "pane.close", size: .inline) {
                    model.focusPane(pane.id)
                    model.clickHint(CommandInvocation(name: "pane.close"))
                }
            }
        }
        .font(Theme.mono(11.5))
        .lineLimit(1)
        .padding(.horizontal, 14)
        // The same height whichever pane has the focus (`PaneChrome.headerHeight`), and in Zen no rule under it.
        .frame(height: CGFloat(PaneChrome.headerHeight(tabCount: tabs)))
        .overlay(alignment: .bottom) { if !zenFlat { Theme.hairline.frame(height: 1) } }
        // Zen tells the focused pane by ink alone: the others' header is dimmer, and nothing moves.
        .opacity(zenFlat && !active ? 0.6 : 1)
        .shotRegion(carriesTools ? .paneHeader : nil)
    }

    /// The state of what runs here: the agent's, a run's, a task's last exit, or a shell's quiet circle.
    @ViewBuilder private var glyph: some View {
        switch pane.role {
        case .agent:
            if let session = model.currentSession {
                StateGlyph(state: session.state.state, guessed: session.state.source == .guessed, size: 11)
            }
        case .helper:
            StateGlyph(state: model.runStates[pane.id] ?? .idle, size: 11)
        case .task:
            if let code = model.taskResults[pane.id] {
                if code == 0 {
                    StateGlyph(state: .done, size: 11)
                } else {
                    RoundedRectangle(cornerRadius: 2).fill(Theme.err).frame(width: 9, height: 9)
                }
            } else {
                StateGlyph(state: .idle, size: 11)
            }
        case .shell:
            StateGlyph(state: .idle, size: 11)
        case .plan:
            Image(systemName: "checklist").font(.system(size: 10.5)).foregroundStyle(Theme.fg3)
        }
    }

    /// Beside the title: the session's branch for its agent, the folder for anything else.
    private var detail: String? {
        if pane
            .role ==
            .agent
        {
            return model.currentSession.map { $0.branch.split(separator: "/").last.map(String.init) ?? $0.branch }
        }
        if pane.role == .plan {
            guard let plan = model.currentPlan else { return nil }
            return "\(plan.doneCount) of \(plan.steps.count)"
        }
        let folder = URL(fileURLWithPath: pane.directory).lastPathComponent
        return folder.isEmpty || folder == "/" ? nil : folder
    }

    /// What it wants, in the words the sidebar row uses.
    private func wants(_ session: Session) -> String {
        SessionRowText.phrase(.init(
            state: session.state.state,
            activity: session.activity,
            reason: session.state.reason
        ))?
            .text ?? session.state.state.rawValue
    }

    private func stateColor(_ state: AgentState) -> Color {
        switch state {
        case .working: Theme.busy
        case .blocked, .limited: Theme.block
        case .asking: Theme.ask
        case .done: Theme.done
        case .idle, .exited: Theme.fg3
        }
    }
}

/// The symbol of a tab's control: split right, split below, zoom, new tab.
private func paneToolSymbol(_ command: String) -> String {
    switch command {
    case "pane.split.right": "rectangle.split.2x1"
    case "pane.split.below": "rectangle.split.1x2"
    case "pane.zoom": "arrow.up.left.and.arrow.down.right"
    default: "plus"
    }
}

/// The controls of a tab, right-aligned: its tools, then the inspector's button while the inspector is hidden.
private struct PaneToolCluster: View {
    @Environment(AppModel.self) private var model
    let tools: [PaneChrome.Tool]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tools, id: \.command) { tool in
                IconButton(paneToolSymbol(tool.command), tool.title, command: tool.command)
                    .disabled(!tool.enabled)
            }
            if !model.inspectorVisible {
                IconButton("sidebar.right", "Show the right rail", command: "inspector.toggle") {
                    model.toggleInspector()
                }
            }
        }
    }
}

private struct EmptyCenter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 10) {
            Text("No session").font(Theme.ui(15, weight: .medium))
            HStack(spacing: 6) {
                KeyCap(text: model.keyText(for: "work.start"))
                Text("start work").foregroundStyle(Theme.fg3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
