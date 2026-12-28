import HeedCore
import SwiftUI

struct MainWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    /// Every view but Sessions: one section holding the view as it was.
    @ViewBuilder private var otherView: some View {
        switch model.view {
        case .sessions: EmptyView()
        case .repos, .notes:
            BrowseView()
        case .history:
            InsightsPage { HistoryView() }
        case .browse:
            BrowseView()
        case .prs:
            PullRequestsView()
        case .watch, .autopilot, .autopilotWhere, .autopilotRepo, .autopilotDone:
            BrowseView()
        case .log:
            InsightsPage { CallLogView() }
        case .ledger:
            InsightsPage { LedgerView() }
        case .dashboard:
            InsightsPage { DashboardView() }
        case .mindmap:
            InsightsPage { MindmapView() }
        case .standup:
            InsightsPage { StandupView() }
        case .telemetry:
            InsightsPage { TelemetryView() }
        case .audit:
            InsightsPage { AuditView() }
        case .trace:
            TraceView()
        case .goals:
            GoalsView()
        case .recall:
            RecallView()
        }
    }

    var body: some View {
        // The window's own size picks the rung (`SizeLadder`): read in layout, so the first frame is already right.
        GeometryReader { window in
            let shape = SizeLadder.classify(
                width: window.size.width, height: window.size.height, previous: model.zen.shape
            )
            let layout = ZenLayout(shape: shape, quiet: model.zen.quiet)
            // The right rail's form, read in layout like the rung: a strip, a drawer or the column (`NarrowRail`).
            let band = NarrowRail.band(windowWidth: Double(window.size.width), previous: model.zen.railBand)
            let session = model.currentSession
            let form = NarrowRail.form(
                contentWidth: Double(window.size.width - 2 * Theme.gap), band: band, railOn: model.inspectorVisible,
                quiet: layout.quiet, size: shape.size, hasSession: model.view == .sessions && session != nil,
                isChat: session?.isChat ?? false
            )
            let context = RailContext(form: form, windowWidth: window.size.width)
            content(layout: layout, rail: context)
                .environment(\.zenLayout, layout)
                .environment(\.railContext, context)
                .onChange(of: form) { _, _ in model.railFormChanged() }
                .onChange(of: window.size, initial: true) { _, size in model.windowMeasured(size) }
        }
        .ignoresSafeArea()
        .calmTracking()
    }

    private func content(layout: ZenLayout, rail: RailContext) -> some View {
        // Rounded sections on a darker canvas, ten points apart, with no divider between them.
        // The top bar holds its own gutters (`Gutters`): a gap above the switcher and one below it, so the first
        // island sits a gap under the switcher as it sits a gap from every other island and edge.
        let stripShown = layout.statusStripShown(
            modeIsNormal: model.mode == .normal,
            messageNeedsLine: model.statusNeedsLine
        )
        return Group { if layout.shape.size == .mini { MiniCard(height: model.zen.size.height) } else { regular(
            layout: layout,
            stripShown: stripShown,
            rail: rail
        ) } }
        .background { if layout.quiet { Theme.zenField } else { WindowBackdrop() } }
        .overlay(alignment: .top) {
            if ZenAlert.lineShown(layout, needs: model.needsFacts) { AmberLine() }
        }
        .onChange(of: model.needsFacts.count) { old, new in
            if ZenAlert.breathes(from: old, to: new) { model.zen.breathe() }
        }
        // (the rest of the window's overlays follow)
        .modifier(WindowOverlays())
        // Zen on with a forced `[zen] appearance`: the page and everything opened over it take that scheme.
        .zenScheme(model.zenScheme)
    }

    // MARK: The ladder's compositions

    /// Sessions at the current rung: the sidebar beside the focus (Medium and Full, as before), the focus alone under
    /// it (Side, Slim: the title bar's pill lists the sessions), or the focus alone (Mini).
    @ViewBuilder private func sessionsBody(layout: ZenLayout, width: CGFloat, form: RailForm) -> some View {
        switch layout.queue {
        case .sidebar:
            if model.railShown {
                // The collapsed rail is bare: tiles on the canvas, no island (the expanded sidebar keeps its own).
                SessionRail().shotRegion(.rail)
            } else {
                Sidebar(width: width < 1000 ? 260 : 330).railIsland().shotRegion(.sidebar)
            }
            sessionsFocus.overlay { RailFlyoutLayer() }
            // The column gives way to the strip below 1180 (and `zi` hides it outright); under 720 it is the drawer.
            switch form {
            case .full: Inspector().shotRegion(.inspector)
            case .strip: InspectorStrip().shotRegion(.inspector)
            case .drawer, .none: EmptyView()
            }
        case .strip:
            // No list of sessions here: the title bar's pill is the current one and its popover the others
            // (`SessionPill`).
            sessionsFocus.overlay { RailFlyoutLayer() }
            if form == .strip { InspectorStrip().shotRegion(.inspector) }
        case .none:
            sessionsFocus
        }
    }

    @ViewBuilder private var sessionsFocus: some View {
        if let ask = model.askSelected {
            AskDetail(ask: ask).frame(maxWidth: .infinity).shotRegion(.center).section()
        } else {
            CenterColumn()
        }
    }

    /// The row above the islands: the title strip. The row keeps its height, so nothing moves when it changes.
    private func titleArea() -> some View { TitleBar().shotRegion(.titleBar) }

    /// Zen, the flat page: the same columns and a status line on one flat field (`ZenPage`). The view in the middle is
    /// the session's terminal, or whichever other view is on (which then has no rails: they are the sessions').
    private func zenPage() -> some View {
        GeometryReader { geometry in
            ZenPage(
                width: geometry.size.width, cell: model.zen.cell,
                panes: model.currentTab.map { $0.zoomed ? 1 : $0.tree.sideBySide } ?? 1,
                showsRails: model.view == .sessions && !model.settingsShown
            ) {
                if model.settingsShown {
                    SettingsView(section: model.settingsShownPage, embedded: true)
                } else if model.view == .sessions {
                    sessionsFocus
                } else {
                    otherView
                }
            }
        }
    }

    @ViewBuilder private func regular(layout: ZenLayout, stripShown: Bool, rail: RailContext) -> some View {
        if layout.quiet { zenPage() } else { classic(layout: layout, stripShown: stripShown, rail: rail) }
    }

    private func classic(layout: ZenLayout, stripShown: Bool, rail: RailContext) -> some View {
        VStack(spacing: 0) {
            titleArea()
            VStack(spacing: Theme.gap) {
                if model.tutor != nil { TutorBanner().shotRegion(.tutorBanner) }
                DrawerHost(drawerOn: rail.form == .drawer && model.view == .sessions && !model.settingsShown) {
                    GeometryReader { geometry in
                        HStack(spacing: Theme.gap) {
                            if model.settingsShown {
                                // Settings in place of the view, which is kept under it: ⎋ or the cog goes back.
                                SettingsView(section: model.settingsShownPage, embedded: true)
                            } else {
                                switch model.view {
                                case .sessions:
                                    sessionsBody(layout: layout, width: geometry.size.width, form: rail.form)
                                case .browse, .repos, .notes, .watch, .autopilot, .autopilotWhere, .autopilotRepo,
                                     .autopilotDone:
                                    // Browse draws its own two sections: the rail and the repo's lists, Autopilot's tab
                                    // or
                                    // one
                                    // of
                                    // its queries.
                                    otherView
                                default:
                                    // Goals, Autopilot and the dashboard draw their own sections on the canvas.
                                    if model.view.drawsItsOwnSections { otherView } else { otherView.section() }
                                }
                            }
                        }
                    }
                }
                if model.settingsShown {
                    SettingsStatusBar(
                        card: SettingsStatus.card(
                            page: model.settingsShownPage, focus: model.settingsRows, query: model.settingsQuery,
                            typing: model.settingsTyping, keysShown: model.settingsKeysShown
                        )
                    )
                    .shotRegion(.statusBar)
                } else {
                    if stripShown { StatusBar().shotRegion(.statusBar) }
                }
            }
        }
        .padding(.horizontal, Theme.gap)
        .padding(.bottom, stripShown ? CGFloat(Gutters.stripToBottom) : Theme.gap)
    }
}

/// Everything that lays over the window: the diff, readers, dialogs, popovers, the command line and the tutor. The
/// same for every rung; it only wraps what `MainWindow.content` draws.
private struct WindowOverlays: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content
            .overlay {
                if model.overlay == .diff { DiffOverlayView().shotRegion(.diffBody).padding(.top, 44).padding(
                    .bottom,
                    28
                ) }
            }
            .overlay {
                if model.reader != nil { ReaderView().shotRegion(.reader).padding(.top, 44).padding(.bottom, 28) }
            }
            .overlay {
                if model.issueReader != nil { IssueReaderView().shotRegion(.reader).padding(.top, 44).padding(
                    .bottom,
                    28
                ) }
            }
            // Key caps draw only while HINT is on; everything over the window below shows its keys always, as a dialog
            // or the keymap is about its keys.
            .environment(\.keyVisibility, KeyVisibility.chrome(in: model.mode))
            // INSERT types into a terminal: the lists are not where the keys go, so a selection is sunken, not accent.
            .environment(\.listFocused, model.mode != .insert)
            .environment(\.hintTyped, model.mode == .hint ? model.hintText : "")
            .overlayPreferenceValue(RailAnchorKey.self) { anchors in
                RailPopoverLayer(anchors: anchors)
                SessionPillLayer(anchor: anchors["sessionpill"])
            }
            .overlayPreferenceValue(RowCardAnchorKey.self) { anchor in
                RowCardLayer(anchor: anchor)
            }
            .overlay {
                RailModalLayer()
            }
            .overlay { RecencySwitcher() }
            .overlay {
                if model.startWork != nil, !model.startWorkStandalone { StartWorkView() }
            }
            .overlay {
                if model.resume != nil { ResumeView() }
            }
            .overlay {
                if model.goals.form != nil { GoalFormView() }
                if model.goals.sourceForm != nil { SourceFormView() }
                if model.goals.swarmForm != nil { SwarmFormView() }
            }
            .overlay {
                if let picker = model.importPicker { ImportPickerView(picker: picker) }
                if let picker = model.agentImport { AgentImportView(picker: picker) }
                if let form = model.handoverForm { HandoverPickerView(form: form) }
                if let preview = model.handoverPreview { HandoverPreviewView(preview: preview) }
                if let state = model.taskPicker { TaskPickerView(state: state) }
                if let picker = model.hostsPicker { HostsPickerView(picker: picker) }
                if let chooser = model.hostRootsChooser { HostRootsView(chooser: chooser) }
                if let picker = model.linkPicker { LinkPickerView(picker: picker) }
                if let run = model.runReader { RunReaderView(run: run) }
                if let summary = model.awaySummary { AwaySummaryView(summary: summary) }
                if let ref = model.pilotExplain { PilotExplainerView(ref: ref) }
                if let wizard = model.repoSetup { RepoSetupView(wizard: wizard) }
            }
            .overlay {
                if let state = model.pathImport { PathImportView(state: state) }
                if let form = model.addRepoDialog { AddRepoView(form: form) }
                if let palette = model.browse.palette { BrowsePaletteView(palette: palette) }
                if let builder = model.browse.builder { BrowseBuilderView(builder: builder) }
                if let builder = model.browse.orgBuilder { BrowseOrgBuilderView(builder: builder) }
            }
            .overlay {
                if let confirmation = model.confirmation { ConfirmationView(confirmation: confirmation) }
            }
            .overlay {
                if model.firstRun != nil { FirstRunView() }
            }
            .overlay {
                if let nudge = model.nudge { NudgeView(nudge: nudge) }
            }
            .overlay {
                if model.overlay == .help { HelpOverlay() }
            }
            .overlay {
                if model.overlay == .approvals { ApprovalsView() }
            }
            .overlay(alignment: .bottomTrailing) {
                if let popover = model.statusPopover {
                    ZStack(alignment: popover == .log ? .center : .bottomTrailing) {
                        (popover == .log ? Theme.scrim.opacity(0.5) : Color.clear).contentShape(Rectangle())
                            // hover-exempt: a backdrop, not a control
                            .onTapGesture { model.statusPopover = nil }
                        switch popover {
                        // The message log is a modal over the window, centred; the worktree menu hangs over the bar's
                        // left.
                        case .log: NoticeLogPopover()
                        case .worktree:
                            if let worktree = model.statusWorktree {
                                WorktreeMenuPopover(worktree: worktree)
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 160)
                            }
                        }
                    }
                    .padding(.bottom, popover == .log ? 0 : 58)
                }
            }
            .overlay(alignment: .bottom) {
                if model.mode == .command { CommandLineView().padding(.bottom, 58) }
            }
            .overlay(alignment: .bottom) {
                LeaderHints().padding(.bottom, 58)
            }
            // The tutor over everything it can point at (dialogs included), then its picker over that.
            .overlayPreferenceValue(ShotRegionKey.self) { anchors in
                if let tutor = model.tutor { TutorLayer(tutor: tutor, anchors: anchors) }
            }
            .overlay {
                if let picker = model.tutorPicker { TutorPickerView(picker: picker) }
            }
            // After the overlays, so the dialogs inherit it too.
            .foregroundStyle(Theme.fg)
            .ignoresSafeArea()
            .onAppear {
                let reopen = openWindow
                model.reopenWindow = { reopen(id: "main") }
            }
    }
}

/// The top bar: the five views as quiet tabs (no key caps; HINT shows them), and on the right the one thing that
/// needs you. What you are looking at lives on the status card below, not here.
struct TitleBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.zenLayout) private var zen
    /// What the slot has to fit between, as drawn: where the traffic lights and the tabs end, and the free space
    /// between them and the right controls. nil until the first layout, when `TitleBarGeometry`'s estimates stand in.
    @State private var measuredLeft: CGFloat?
    @State private var measuredGap: CGFloat?
    /// The slot was folded on the last layout, so its `⋯` is drawn in the measured row.
    @State private var slotWasFolded = false

    var body: some View {
        GeometryReader { geometry in
            // Narrow windows keep only the active view's name and drop the words of the pill.
            let compact = geometry.size.width < 1180
            // Below the width where the row of view tabs yields, one pill is the current session and, in its popover,
            // the other sessions and the views (`SessionPill`).
            let pillForm = SessionPill.form(size: zen.shape.size, width: Double(geometry.size.width)) == .pill
            let rowTabs = !pillForm
            let zenPlacement = TitleBarGeometry.zenButton(width: Double(geometry.size.width), tabsAreRow: rowTabs)
            // The slot: the view's main action, centred on the window and sliding along the gap between the left and
            // right controls when the two differ (`ToolbarSlot.place`); folded into the `⋯` when it does not fit.
            let tab = model.toolbarTab
            let content = ToolbarSlot.content(tab: tab, hasRun: model.runControl != nil)
            let slotFacts = slotFacts(content: content, tab: tab)
            // The pin is shown in the narrow rungs and while the window is pinned; where the `⋯` is drawn it folds
            // into it, so the row keeps its width.
            let pinWanted = zenPlacement != .overflow && (zen.shape.size <= .side || model.zen.window.pinned)
            let pinInline = pinWanted && !slotWasFolded
            // The pill form carries the count of the other sessions that need you itself.
            let pill = !pillForm && !NeedsYouPill(
                blocked: model.blockedCount, asking: model.askingCount, approvals: model.approvalSummary.asks,
                approvalSessions: model.blockedAsking
            ).isEmpty
            let reminders = zen.shape.size > .side
                ? [model.tutorReminder != nil, model.inferenceReminder != nil, model.nudgePill != nil].count { $0 } : 0
            let estimated = TitleBarGeometry.rightWidth(
                compact: compact, needsPill: pill, reminders: reminders, zenInline: zenPlacement == .inline,
                pinInline: pinInline, overflow: zenPlacement == .overflow
            )
            // What the right controls take: the bar less the left controls and the free gap as drawn. The slot's own
            // `⋯` is in that gap's neighbour once it appears, so it is added back: it exists because the slot
            // folded, and must not keep it folded.
            let ownOverflow = slotWasFolded && zenPlacement != .overflow
                ? TitleBarGeometry.overflowWidth - (pinWanted ? TitleBarGeometry.overflowWidth : 0) : 0
            // The pill's width: what the traffic lights, the right controls and the slot's glyph leave
            // (`SessionPill.width`).
            let pillSize = SessionPill.width(
                bar: Double(geometry.size.width),
                leading: TitleBarGeometry.tabsLeading(fullScreen: TitleBarButtons.shared.fullScreen) - 6,
                right: estimated,
                slotGlyph: content == .empty ? nil : ToolbarSlot.width(content, form: .glyph)
            )
            let leftEnd = measuredLeft.map(Double.init)
                ?? TitleBarGeometry.leftEnd(
                    tabsAreRow: rowTabs, fullScreen: TitleBarButtons.shared.fullScreen,
                    pill: pillForm ? pillSize.width : nil
                )
            let right = measuredGap.map {
                Double(geometry.size.width) - leftEnd - Double($0) - ownOverflow
            } ?? estimated
            let placed = ToolbarSlot.place(
                content: content, barWidth: Double(geometry.size.width), leftEnd: leftEnd,
                rightWidth: right, labelChars: slotFacts.chars, hasTime: slotFacts.hasTime
            )
            let slotFolded = placed.form == .folded
            let overflowShown = ToolbarSlot.overflowShown(slotFolded: slotFolded, zen: zenPlacement)
            // One glass container for the bar: the tabs' selection thumb, the slot and the cog render together.
            GlassGroup { HStack(spacing: 0) {
                HStack(spacing: 0) {
                    // Room for the window's own traffic lights, which sit on this row's centre line.
                    Color.clear.frame(
                        width: TitleBarGeometry.tabsLeading(fullScreen: TitleBarButtons.shared.fullScreen) - 6,
                        height: 1
                    )
                    if pillForm {
                        SessionPillView(
                            windowWidth: geometry.size.width + CGFloat(SessionPill.chromeInset),
                            width: CGFloat(pillSize.width)
                        )
                    } else { views }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { measuredLeft = $0 }
                Spacer(minLength: 12).background {
                    // On the background, so the spacer stays a spacer and fills the row.
                    Color.clear.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { measuredGap = $0 }
                }
                zenControl(placement: zenPlacement)
                HStack(spacing: compact ? 10 : 14) { status(compact: compact, pillForm: pillForm) }
                    .fixedSize()
                if overflowShown {
                    overflowMenu(
                        zen: zenPlacement, slot: slotFolded ? content : .empty, tab: tab, slotFolded: slotFolded,
                        pinFolded: pinWanted && slotFolded
                    )
                    .padding(.leading, 6)
                }
                if pinInline { pinButton.padding(.leading, 6) }
                SettingsCog(
                    active: model.settingsShown, key: model.keyCap(for: "settings.open"),
                    title: model.settingsShown ? "Back to \(model.view.tab.tabTitle)" : "Settings"
                ) {
                    model.settingsShown ? model.closeSettings() : model
                        .perform(CommandInvocation(name: "settings.open"))
                }
                .padding(.leading, compact ? 6 : 10)
                .shotRegion(.settingsCog)
            }
            .frame(maxHeight: .infinity)
            .overlay(alignment: .leading) {
                if let minX = placed.minX, placed.form == .labels || placed.form == .glyph {
                    ToolbarSlotView(content: content, tab: tab, form: placed.form)
                        .padding(.leading, CGFloat(minX))
                }
            }
            .onChange(of: slotFolded) { slotWasFolded = slotFolded }
            }
            .frame(maxHeight: .infinity)
        }
        .task(id: model.currentSession?.id) { model.readTasksForControl() }
        .font(Theme.ui(12))
        .foregroundStyle(Theme.fg2)
        .padding(.horizontal, 6)
        .frame(height: TitleBarGeometry.barHeight)
    }

    @ViewBuilder private func status(compact: Bool, pillForm: Bool) -> some View {
        let summary = model.approvalSummary
        let pill = NeedsYouPill(
            blocked: model.blockedCount, asking: model.askingCount, approvals: summary.asks,
            approvalSessions: model.blockedAsking
        )
        if !pill.isEmpty, !pillForm {
            HStack(spacing: 8) {
                KeyCap(text: model.keyText(for: pill.command))
                NeedsYouPillView(pill: pill, compact: compact) {
                    model.perform(CommandInvocation(name: pill.command))
                }
                .axID(summary.asks > 0 ? "approvals-pill" : "needs-you-pill")
                .help(pill.command == "approvals.open"
                    ? "Needs you: agents waiting for your OK. \(model.keyText(for: "approvals.open")) answers them in one place"
                    : "Needs you: \(model.keyText(for: "session.attention")) goes to the next one")
            }
        }
        // Side and narrower keep the strip for what needs you: the reminders wait for a wider window.
        if zen.shape.size > .side {
            if let reminder = model.tutorReminder { TutorReminderView(reminder: reminder, compact: compact) }
            if let text = model.inferenceReminder { InferenceReminderView(text: text, compact: compact) }
            if let count = model.nudgePill { NudgePillView(count: count, compact: compact) }
        }
    }

    /// Zen in the title bar, left of the needs-you pill and the pin: the flat page (`zen.quiet`, zQ), sunken while it
    /// is on.
    /// Where the row is too narrow it folds, with the pin, into one overflow menu, so the row keeps its width. Zen's
    /// behaviour is `AppModel.performZen`'s, unchanged.
    @ViewBuilder private func zenControl(placement: TitleBarGeometry.ZenButton) -> some View {
        if placement == .inline {
            IconButton("leaf", "Zen", command: "zen.quiet", active: model.zen.quiet, ax: "window-zen")
                .padding(.trailing, 6)
        }
    }

    /// The `⋯` menu: what folded into it (the slot's action, Zen and the pin where the strip is too narrow for them),
    /// then Messages and Commands, which left the visible chrome and stay a click away here. It wears the worst dot of
    /// what it holds.
    private func overflowMenu(
        zen placement: TitleBarGeometry.ZenButton, slot: ToolbarSlot.Content, tab: ToolbarSlot.Tab, slotFolded: Bool,
        pinFolded: Bool
    ) -> some View {
        let pinned = model.zen.window.pinned
        let unread = model.notices.unreadSeverity
        let dot = ToolbarSlot.dot(
            slotFolded: slotFolded, content: slot, run: model.runControl?.state, unread: unread
        )
        return IconMenu("ellipsis", "More", ax: "title-overflow") {
            ToolbarSlotMenuItems(content: slot, tab: tab)
            if placement == .overflow {
                Button(model.zen
                    .quiet ? "Leave Zen (\(model.keyText(for: "zen.quiet")))" :
                    "Zen (\(model.keyText(for: "zen.quiet")))")
                {
                    model.perform(CommandInvocation(name: "zen.quiet"))
                }
            }
            if placement == .overflow || pinFolded {
                Button(pinned ? "Unpin the window (\(model.keyText(for: "window.pin")))"
                    : "Pin the window above other apps (\(model.keyText(for: "window.pin")))")
                {
                    model.perform(CommandInvocation(name: "window.pin"))
                }
            }
            Divider()
            Button(Self.messagesTitle(unread: model.notices.unreadCount, severity: unread)
                + " (\(model.keyText(for: "notices.log")))")
            {
                model.perform(CommandInvocation(name: "notices.log"))
            }
            Button("Commands (\(model.keyText(for: "mode.command")))") {
                model.perform(CommandInvocation(name: "mode.command"))
            }
        }
        .overlay(alignment: .topTrailing) {
            if let dot {
                Circle().fill(Self.dotColour(dot)).frame(width: 7, height: 7)
                    .overlay(Circle().strokeBorder(Theme.canvas, lineWidth: 1.5))
                    .offset(x: -2, y: 3)
                    .allowsHitTesting(false)
                    .axID("title-overflow-dot")
            }
        }
    }

    static func messagesTitle(unread: Int, severity: NoticeSeverity?) -> String {
        guard let severity, unread > 0 else { return "Messages" }
        return "Messages: \(unread) new, the worst \(severity.title.lowercased())"
    }

    static func dotColour(_ dot: ToolbarSlot.Dot) -> Color {
        switch dot {
        case .failed: Theme.err
        case .running: Theme.busy
        case .warning: Theme.block
        }
    }

    /// The pin: floats the window above other apps (`window.pin`, zH). Shown in the narrow rungs, where Zen lives, and
    /// whenever the window is pinned.
    private var pinButton: some View {
        let pinned = model.zen.window.pinned
        return IconButton(
            pinned ? "pin.fill" : "pin", pinned ? "Unpin the window" : "Pin the window above other apps",
            command: "window.pin", tint: pinned ? Theme.accent : nil, ax: "window-pin"
        ) { model.perform(CommandInvocation(name: "window.pin")) }
    }

    /// What the slot's width depends on: the refresh's words, and whether a Run shows a time.
    private func slotFacts(content: ToolbarSlot.Content, tab: ToolbarSlot.Tab) -> (chars: Int, hasTime: Bool) {
        switch content {
        case .refresh: (ToolbarSlot.syncText(model.toolbarSync(tab))?.count ?? 0, false)
        case .run:
            switch model.runControl?.state {
            case .running, .passed, .failed, .stopped: (0, true)
            default: (0, false)
            }
        default: (0, false)
        }
    }

    /// The views as one capsule of tabs. The key beside each is HINT's to show.
    private var views: some View {
        SegmentedTabs(
            items: AppView.tabs.map { view in
                SegmentedItem(
                    id: view.rawValue, title: view.tabTitle, glyph: MainSwitcher.item(view.rawValue)?.glyph,
                    attention: MainSwitcher.dot(view.rawValue, needsYou: model.switcherNeedsYou),
                    badge: MainSwitcher.badge(view.rawValue, new: model.switcherNew),
                    key: model.keyCap(for: view.tabCommand), help: view.tabTitle
                )
            },
            selection: model.settingsShown ? nil : model.view.tab.rawValue, select: { id in
                if let view = AppView.tabs.first(where: { $0.rawValue == id }) {
                    model.perform(CommandInvocation(name: view.tabCommand))
                }
            }, ax: "view-tab"
        )
        .fixedSize()
        .shotRegion(.viewTabs)
    }
}

/// Settings, at the right of the title bar: a cog in a capsule of its own, accent while Settings shows.
private struct SettingsCog: View {
    let active: Bool
    let key: String?
    let title: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            IconButton(
                "gearshape\(active ? ".fill" : "")", title, command: active ? "settings.close" : "settings.open",
                tint: active ? Theme.accent : nil, ax: "settings-cog", action: action
            )
            if let key { KeyCap(text: key) }
        }
        .padding(.horizontal, 3)
        .frame(minWidth: CGFloat(SegmentedMetrics.trackHeight), minHeight: CGFloat(SegmentedMetrics.trackHeight))
        // Glass when glass is on (one container with the view tabs); the raised track otherwise.
        .chromeGlass(in: Capsule(style: .continuous)) { SegmentedTrack() }
    }
}

/// The status card: the mode as a coloured pill, what you are looking at, and at most two hints. A state that owns
/// its keys (a confirmation, a picker, VISUAL's selection) keeps its own line (`specialStrip`); everything else is
/// one `F` away.
struct StatusBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.railContext) private var railContext

    var body: some View {
        // The width is read in layout, not from a state set after it, so the first frame is already the right one.
        GeometryReader { geometry in bar(width: geometry.size.width) }
            .font(Theme.ui(12.5))
            .foregroundStyle(Theme.fg3)
            .frame(height: CGFloat(Gutters.stripHeight))
            // Plain text and keycaps on the canvas: no island, no line, no shadow. The mode pill is the one filled
            // thing. It sits centred in the gap under the islands (`Gutters.foot`): 12 above, 32 here, 12 below.
            .padding(.top, CGFloat(Gutters.islandsToStrip - Gutters.gap))
    }

    /// The space between the right column's lead (the diff, a message) and its trail (the hints).
    private static let leadGap: CGFloat = 22

    private func bar(width barWidth: CGFloat) -> some View {
        let content = barContent
        let resolved = StatusBarMetrics.resolve(content, barWidth: Double(barWidth))
        let dropped = resolved.dropped
        // Two columns and a spacer: the left section, then what hangs off the right (the diff, a message) and the
        // hints, flush right. Nothing is kept on the window's centre any more (the slot is in the title bar).
        return HStack(spacing: 0) {
            leftSection(dropped).layoutPriority(1)
            Spacer(minLength: CGFloat(StatusBarLadder.gap))
            HStack(spacing: Self.leadGap) {
                rightLead(dropped)
                rightTrail(dropped)
            }
        }
        .padding(.horizontal, CGFloat(StatusBarLadder.padding))
        .frame(maxHeight: .infinity)
    }

    /// The crumb, worktree and sync of the session in view, when it has a worktree and nothing owns the line.
    private var sessionParts: (crumb: StatusCrumb, repo: Repo, sync: StatusSync?)? {
        guard model.view == .sessions, let session = model.currentSession, !session.isChat,
              let worktree = model.statusWorktree, model.mode != .command, !model.filtering
        else { return nil }
        let crumb = StatusCrumb.make(
            host: session.host, repo: worktree.repo.name, worktreePath: worktree.path, isMain: worktree.isMain,
            recordedBranch: session.branch, currentBranch: worktree.branch, head: worktree.head,
            pr: session.trackedPRs.first?.number
        )
        let sync = worktree.status.map {
            StatusSync(
                ahead: $0.ahead, behind: $0.behind, changedFiles: $0.changedFiles + $0.untrackedFiles,
                hasUpstream: $0.upstream != nil
            )
        }
        return (crumb, worktree.repo, sync)
    }

    /// Under 720 pt, with the drawer's handle above it, the bar is the quiet line: the mode, the session key and one
    /// dim
    /// crumb. A state that owns its keys (a confirmation, a half-typed sequence, `:`, a filter) still says so.
    private var quiet: Bool {
        railContext.form == .drawer && model.mode != .command && !model.filtering && specialStrip == nil
            && model.pendingKeys.isEmpty && model.view == .sessions && sessionParts != nil
    }

    private var quietCrumb: String? {
        guard quiet, let parts = sessionParts else { return nil }
        return QuietBar.crumb(
            repo: parts.repo.name, branch: model.statusWorktree?.branch ?? model.currentSession?.branch
        )
    }

    /// What the ladder measures: the same values the columns draw.
    private var barContent: StatusBarContent {
        var content = StatusBarContent(mode: model.modeName.pill)
        let parts = sessionParts
        if let crumb = quietCrumb {
            content.sessionKey = model.currentSession?.shortID
            content.crumbText = crumb
            content.noticeCharacters = model.currentNotice.map(\.text.count)
            content.update = model.updateState
            content.updateBesideMode = true
            return content
        }
        content.sessionKey = model.currentSession?.shortID
        content.stepper = StatusStepper.visible(model.mode) ? stepper : nil
        content.stepperKeycaps = StatusStepper.usesKeycaps(model.mode) && !model.filtering
        content.crumb = parts?.crumb
        content.sync = parts?.sync
        if parts == nil { content.crumbText = model.titleContext.map { $0.main + ($0.lead ?? "") } ?? "" }
        content.noticeCharacters = model.currentNotice.map(\.text.count)
        content.diff = parts == nil || model.mode == .command ? nil : model.statusDiff
        content.rail = railSummary
        content.hints = hintItems.map { .init(key: $0.key, label: $0.label) }
        content.position = position
        content.stripCharacters = specialStrip?.count
        content.update = model.updateState
        return content
    }

    private var hintItems: [StatusHint] {
        guard model.pendingKeys.isEmpty, specialStrip == nil else { return [] }
        return StatusCard.hints(name: model.modeName, keys: cardKeys)
    }

    // MARK: Left

    @ViewBuilder private func leftSection(_ dropped: Set<StatusBarLadder.Step>) -> some View {
        let parts = sessionParts
        HStack(spacing: 16) {
            HStack(spacing: 10) {
                ModePill(
                    text: model.modeName.pill,
                    color: Theme.modeColor(model.modeName)
                )
                .axID("status-mode")
                if quiet, !dropped.contains(.updateDot) { UpdateDot(state: model.updateState, withWord: false) }
                if let tutor = model.tutor { TutorPill(tutor: tutor) }
                if let id = model.currentSession?.shortID, model.view == .sessions,
                   !(model.currentSession?.isChat ?? true)
                {
                    SessionIDChip(id: id, hint: model.mode == .hint, typed: model.hintText)
                }
                if !quiet, let stepper, StatusStepper.visible(model.mode),
                   !dropped.contains(.stepper)
                { StatusStepperView(
                    stepper: stepper,
                    dropped: dropped
                ) }
            }
            if model.filtering {
                StatusSeparator()
                filterLine
            } else if model.mode == .command {
                StatusSeparator()
                // What is being typed, where the crumb is otherwise.
                Text(":" + model.commandText).font(Theme.mono(12.5)).foregroundStyle(Theme.fg)
                    .lineLimit(1).truncationMode(.head)
            } else if let crumb = quietCrumb {
                StatusSeparator()
                Text(crumb).font(Theme.mono(12)).foregroundStyle(Theme.fg3).lineLimit(1).truncationMode(.middle)
                    .axID("status-quiet-crumb")
            } else {
                if let parts {
                    if !dropped.contains(.crumb) {
                        StatusSeparator()
                        StatusCrumbView(crumb: parts.crumb, repo: parts.repo, dropped: dropped)
                        if let sync = parts.sync, !dropped.contains(.sync) {
                            StatusSeparator()
                            StatusSyncButton(sync: sync, dropped: dropped)
                        }
                    }
                } else if model.titleContext != nil {
                    StatusSeparator()
                    crumb(width: 480)
                }
                if model.mode == .hint, !model.hintText.isEmpty {
                    Text(HintKeys.crumb(typed: model.hintText)).font(Theme.mono(12.5)).foregroundStyle(Theme.fg)
                        .lineLimit(1)
                }
            }
        }
    }

    // MARK: Right

    /// The right rail's summary as far as the bar keeps it (`NarrowRail.barKeeps`): both facts beside a strip, none
    /// beside
    /// the drawer's handle, all of them where no form of the rail is on screen.
    private var railSummary: RailBarSummary? {
        guard model.view == .sessions, model.currentSession?.isChat == false, model.mode != .command,
              !model.filtering
        else { return nil }
        let summary = RailBarSummary(facts: model.railFacts, keeps: NarrowRail.barKeeps(railContext.form))
        return summary.isEmpty ? nil : summary
    }

    /// What hangs off the cluster's right: the rail's summary, the diff, then a message.
    @ViewBuilder private func rightLead(_ dropped: Set<StatusBarLadder.Step>) -> some View {
        HStack(spacing: 22) {
            if let rail = railSummary { StatusRailWell(summary: rail, form: railContext.form, dropped: dropped) }
            if !quiet, sessionParts != nil, model.mode != .command, let diff = model.statusDiff,
               !dropped.contains(.diff)
            {
                StatusDiffWell(diff: diff, dropped: dropped)
            }
            notice
        }
        .lineLimit(1)
    }

    /// The hints, flush right, each with its keycap always showing; or the keys of a half-typed sequence.
    @ViewBuilder private func rightTrail(_ dropped: Set<StatusBarLadder.Step>) -> some View {
        HStack(spacing: 22) {
            if quiet {
                EmptyView()
            } else if model.pendingKeys.isEmpty {
                if !dropped.contains(.hintKeys) { hintsLine(dropped) }
            } else {
                // Half a sequence: the keys so far, and the card over this one that lists what can follow.
                HStack(spacing: 8) {
                    Text(model.pendingKeys).font(Theme.mono(12.5)).foregroundStyle(Theme.fg)
                    Text("waiting for the next key").foregroundStyle(Theme.fg3)
                }
            }
            if !quiet, !position.isEmpty { Text(position).foregroundStyle(Theme.fg2) }
            if !quiet, !dropped.contains(.updateDot) {
                UpdateDot(state: model.updateState, withWord: !dropped.contains(.updateText))
            }
        }
        .lineLimit(1)
    }

    /// A flash, or the first thing wrong with the config, at the start of the right column.
    @ViewBuilder private var notice: some View {
        if model.mode != .command, !model.filtering {
            if let notice = model.currentNotice {
                NoticePill(notice: notice)
            } else if let problem = model.configProblems.first {
                Text("config.toml: \(problem.description)").foregroundStyle(Theme.err).lineLimit(1)
                    .truncationMode(.middle).frame(maxWidth: 320)
            } else if let problem = model.keyProblems.first {
                Text("config: \(problem.description)").foregroundStyle(Theme.err).lineLimit(1)
                    .truncationMode(.middle).frame(maxWidth: 320)
            } else if let problem = model.tools?.problems.first {
                Text(problem).foregroundStyle(Theme.err).lineLimit(1).truncationMode(.middle).frame(maxWidth: 320)
            }
        }
    }

    /// What you are looking at: the session's branch and PR, or the PR, issue, worktree or history entry under the
    /// cursor (or open in a reader). Fitted to `width` in columns of the mono font: the repo and a PR number or host
    /// stay whole (or go whole), the branch is cut in the middle, the title at the end.
    @ViewBuilder private func crumb(width: CGFloat) -> some View {
        if let context = model.titleContext {
            let fitted = context.fitted(columns: max(Int(width * 0.55 / Self.crumbColumn), 12))
            HStack(spacing: 6) {
                if let id = fitted.id { SessionIDChip(id: id) }
                if let lead = fitted.lead {
                    Text(lead).foregroundStyle(Theme.fg2)
                    Text("/").foregroundStyle(Theme.dim)
                }
                Text(fitted.main).fontWeight(.medium).foregroundStyle(Theme.fg)
                ForEach(fitted.tags, id: \.self) { Text($0).foregroundStyle(Theme.fg3) }
                if let detail = fitted.detail { Text(detail).foregroundStyle(Theme.fg3) }
            }
            .font(Theme.mono(12))
            .fixedSize()
            .lineLimit(1)
        }
    }

    /// One column of the crumb: a character of the mono font at 12 points, plus a little for the gaps between parts.
    private static let crumbColumn: CGFloat = {
        let font = NSFont(name: "JetBrains Mono", size: 12) ?? .monospacedSystemFont(ofSize: 12, weight: .medium)
        let advance = ("0" as NSString).size(withAttributes: [.font: font]).width
        return max(advance, 6)
    }()

    /// The state's own line when it owns its keys, else the hints of the mode: each a keycap, always drawn, and its
    /// words.
    @ViewBuilder private func hintsLine(_ dropped: Set<StatusBarLadder.Step>) -> some View {
        if let strip = specialStrip {
            // The longest run of hints that fits, whole hints dropped from the end: the first ones matter most.
            ViewThatFits(in: .horizontal) {
                ForEach(HintLine.shortenings(strip), id: \.self) { line in
                    Text(line).lineLimit(1).fixedSize()
                }
                Text(strip).lineLimit(1).truncationMode(.tail)
            }
            .font(Theme.mono(11.5))
        } else {
            HStack(spacing: 16) {
                ForEach(Array(hintItems.enumerated()), id: \.offset) { _, hint in
                    HStack(spacing: 6) {
                        // `⇧⎋ or ⌃\` is two keys, so two caps.
                        ForEach(
                            Array(hint.key.components(separatedBy: " or ").enumerated()),
                            id: \.offset
                        ) { index, key in
                            if index > 0 { Text("or") }
                            if !key.isEmpty { StatusKeycap(text: key) }
                        }
                        if !dropped.contains(.hintWords) { Text(hint.label) }
                    }
                    .lineLimit(1).fixedSize()
                    .clickRuns(hint.command.map { CommandInvocation(name: $0) })
                }
            }
            // The mode's own hints step back to half; a state that owns its keys (above) keeps its line at full.
            .opacity(StatusCard.hintOpacity)
        }
    }

    /// The keys the card names, as the live keymap has them.
    private var cardKeys: StatusCard.Keys {
        StatusCard.Keys(
            reveal: model.keyText(for: "mode.hint"), help: model.keyText(for: "overlay.help"),
            insertEscape: "⇧⎋ or \(KeyCapText.of(model.config.insertEscape))", zoom: model.keyText(for: "pane.zoom")
        )
    }

    /// The stepper of a view that is a list with a cursor: where the cursor is, of how many.
    private var stepper: StatusStepper? {
        func at(_ cursor: Int, _ count: Int) -> StatusStepper? {
            count == 0 ? nil : StatusStepper(number: min(cursor, count - 1) + 1, count: count)
        }
        switch model.view {
        case .browse, .prs, .watch: return at(model.cursor(in: model.view), model.itemIDs(model.view).count)
        case .repos: return at(model.repoCursor, model.worktreeRows.count)
        case .notes: return at(model.howWeWork.cursor, model.notesPage?.count ?? 0)
        case .history: return at(model.historyCursor, model.historyRows.count)
        case .log: return at(model.callLog.cursor, model.callLog.rows.count)
        case .ledger: return at(model.ledger.cursor, model.ledger.rows.count)
        case .standup: return at(model.standup.cursor, model.standup.rows.count)
        case .mindmap: return at(model.mindmap.cursor, model.mindmap.siblings.count)
        case .goals: return at(model.goals.rowCursor, model.goals.rowCount)
        case .recall: return at(model.recallUI.cursor, model.recallUI.rowCount)
        case .sessions: return at(model.cursor, model.list.ordered.count)
        default: return nil
        }
    }

    /// What the stepper does not say: a view's own words beside its position.
    private var position: String {
        switch model.view {
        case .telemetry:
            let rows = model.telemetry.board.rows
            return TelemetryFilter.label(model.telemetry.filter.range)
                + " · \(rows.isEmpty ? 0 : model.telemetry.cursor + 1)/\(rows.count) spans"
        case .audit:
            let audit = model.audit
            return (audit.section == .actions ? "actions" : "grants")
                + " · \(audit.currentCount == 0 ? 0 : audit.currentCursor + 1)/\(audit.currentCount)"
        case .trace:
            let turns = model.telemetry.trace?.turns.count ?? 0
            return "turn \(turns == 0 ? 0 : model.telemetry.traceTurn + 1)/\(turns)"
        case .dashboard:
            let shipped = model.dashboard.board.shipped
            return DashboardText.range(model.dashboard.range) + " · \(shipped.isEmpty ? 0 : model.dashboard.cursor + 1)/"
                + "\(shipped.count) shipped"
        case .autopilot:
            return "Autopilot · what heed can do · \(model.autopilotBrowser.capability.title)"
        case .autopilotRepo:
            let repo = model.autopilotRepoShown?.name ?? "no repo"
            return "\(repo) · Autopilot · \(model.autopilotBrowser.repoCapability.title.lowercased())"
        case .autopilotWhere:
            let repo = model.autopilotWhereRepo?.name ?? "default"
            return "All checkouts · Autopilot · \(repo) · \(model.autopilotBrowser.whereCapability.title.lowercased())"
        case .autopilotDone:
            let lines = model.autopilotDoneLines
            return "Browse · Autopilot · Done this week · "
                + "\(lines.isEmpty ? 0 : model.autopilotBrowser.doneCursor + 1)/\(lines.count)"
        default: return ""
        }
    }

    /// `/` types here, whichever view it filters; the view's pill mirrors it.
    private var filterLine: some View {
        HStack(spacing: 0) {
            Text("/").foregroundStyle(Theme.ask)
            CaretText(input: model.filterCaret)
            Text(
                "  \(model.view.title.lowercased()) · \(model.filterMatches) match\(model.filterMatches == 1 ? "" : "es")"
            )
            .foregroundStyle(Theme.fg3)
        }
        .lineLimit(1)
    }

    /// A command's key as bound in `scope`, or two commands' keys on one cap (`j k`).
    private func key(_ command: String, _ other: String? = nil, in scope: String) -> String {
        let first = model.keyText(for: command, in: scope)
        return other.map { "\(first) \(model.keyText(for: $0, in: scope))" } ?? first
    }

    /// ASK's line: the keys that answer the ask in place, as bound in the scope it is in.
    private var askLine: String {
        let scope = model.askQuestion == nil ? "asks" : "swarmask"
        var keys = AskLine.Keys()
        keys.yes = key("goal.ask.yes", in: scope)
        keys.no = key("goal.ask.no", in: scope)
        keys.answer = key("swarm.answer", in: scope)
        keys.controller = key("swarm.controller", in: scope)
        keys.open = key("open.reader", in: scope)
        keys.move = key("row.next", "row.prev", in: scope)
        keys.leave = key("asks.leave", in: scope)
        guard let (board, question) = model.askQuestion else { return AskLine.text(.decision, keys: keys) }
        return AskLine.text(
            .question(
                options: question.row.options.count,
                suggestion: SwarmSteering.suggestion(question, rows: board.steering) != nil
            ),
            keys: keys
        )
    }

    /// The line a state that owns its keys shows instead of the card's two hints; nil is the ordinary case.
    private var specialStrip: String? {
        switch model.mode {
        case .hint where !model.hintText.isEmpty: HintKeys.follow(typed: model.hintText, in: model.hintKeyLabels)
        case .normal where model.howWeWork.sheet?.typing == true: "type the note · ↩ done · ⎋ stop typing"
        case .normal where model.howWeWork.sheet != nil:
            "i type · e every agent · c Claude only · + repos · x remove · ↩ or ⎋ done"
        case let .normal where model.confirmation.map { !$0.alternatives.isEmpty } == true:
            "y or ↩ \(model.confirmation?.accept.lowercased() ?? "confirm") · "
                + (model.confirmation?.alternatives ?? []).map { "\($0.key) \($0.label.lowercased())" }
                .joined(separator: " · ")
                + " · ⎋ \(model.confirmation?.cancel.lowercased() ?? "cancel")"
        case .normal where model.confirmation != nil: "y or ↩ confirm · n, ⎋ or q cancel"
        case .normal where model.importPicker != nil || model.agentImport != nil:
            "type to filter · ⌃n ⌃p move · ↩ import · ⎋ cancel"
        case .normal where model.hostRootsChooser?.editing != nil: "type a folder under ~ · ⌃w up a folder · ↩ done · ⎋ back"
        case .normal where model.hostRootsChooser != nil: "j k move · space pick · a add a folder · w worktrees · ↩ save · ⎋ skip"
        case .normal where model.pathImport != nil: "⇥ complete · ⌃n ⌃p choose · ⌃w up a folder · ↩ import · ⎋ cancel"
        case .normal where model.filtering: "words match anywhere · ⌃w word · ⌃u clear · ↩ keep · ⎋ clear"
        case .normal where model.overlay == .approvals:
            "\(key("approvals.allow", in: "approvals")) allow · \(key("approvals.deny", in: "approvals")) deny · "
                + "\(key("approvals.allow.all", in: "approvals")) \(key("approvals.deny.all", in: "approvals")) all · "
                + "\(key("approvals.always", in: "approvals")) always here · "
                + "\(key("approvals.deny.reason", in: "approvals")) deny with a reason · "
                + "\(key("approvals.next", "approvals.prev", in: "approvals")) move · ⎋ close"
        case .normal where model.askSelected != nil: askLine
        case .normal where model.view == .sessions && model.promotionHandoff?.isOpen == true:
            "\(key("goal.promote.skip", in: "sessionspromote")) start without it · "
                + "\(key("goal.promote", in: "sessionspromote")) cancel"
        case .normal where model.view == .sessions && model.goalPromotion != nil:
            "\(key("goal.promote.go", in: "sessionspromote")) open the plan step · "
                + "\(key("goal.promote.dismiss", in: "sessionspromote")) not now · "
                + "\(key("goal.promote", in: "sessionspromote")) cancel"
        case .normal where model.view == .sessions && model.helpers.listOpen:
            "\(key("helper.menu.next", "helper.menu.prev", in: "sessionshelpers")) move · "
                + "\(key("helper.menu.pick", in: "sessionshelpers")) watch · "
                + "\(key("helper.takeover", in: "sessionshelpers")) take it over · "
                + "\(key("helper.dismiss", in: "sessionshelpers")) dismiss a finished one · "
                + "\(key("helper.menu.close", in: "sessionshelpers")) close"
        case .normal where model.panelPopoverScope == "sessionspanelchat":
            "\(key("panel.say", in: "sessionspanelchat")) type to them · \(key("panel.talk", in: "sessionspanelchat")) close"
        case .normal where model.panelPopoverScope == "sessionspanelpr":
            "\(key("panel.pr open", in: "sessionspanelpr")) let it open · "
                + "\(key("panel.pr concern", in: "sessionspanelpr")) send the concern first · "
                + "\(key("panel.pr hold", in: "sessionspanelpr")) hold the PR · "
                + "\(key("panel.open", in: "sessionspanelpr")) read it"
        case .normal where model.panelPopoverScope == "sessionspanel":
            "\(key("panel.open", in: "sessionspanel")) read it · "
                + "\(key("panel.send", in: "sessionspanel")) send this one to \(model.currentSession?.agent ?? "the agent") · "
                + "\(key("panel.send all", in: "sessionspanel")) send all · "
                + "\(key("panel.talk", in: "sessionspanel")) talk to one · "
                + "\(key("panel.dismiss", in: "sessionspanel")) dismiss"
        case .normal where model.sideScope != nil && model.sideHelper.pane?.talk.stage == .review:
            "\(key("side.move 1", "side.move -1", in: "sessionsside")) move · "
                + "\(key("side.tick", in: "sessionsside")) leave one out · "
                + "\(key("side.go", in: "sessionsside")) send and close · \(key("side.close", in: "sessionsside")) back"
        case .normal where model.sideScope != nil:
            "\(key("side.move 1", "side.move -1", in: "sessionsside")) move · "
                + "\(key("side.ask", in: "sessionsside")) ask the agent · "
                + "\(key("side.issue", in: "sessionsside")) open an issue · "
                + "\(key("side.dismiss", in: "sessionsside")) dismiss (not close the session) · "
                + "\(key("side.type", in: "sessionsside")) type to the helper · "
                + "\(key("side.go", in: "sessionsside")) go on · \(key("side.close", in: "sessionsside")) close"
        case .normal where model.overlay == .diff:
            "\(key("row.next", "row.prev", in: "diff")) line · v lines · \(key("diff.ask", in: "diff")) note · "
                + "\(key("diff.send", in: "diff")) send · \(key("diff.hunk.next", in: "diff")) hunk · "
                + "\(key("diff.file.next", in: "diff")) file · \(key("diff.scope.next", in: "diff")) scope · "
                + "\(key("diff.source.menu", in: "diff")) pull requests · \(key("diff.split", in: "diff")) split · "
                + (model.diffPull == nil ? "" : "\(key("diff.thread.next", in: "diff")) thread · "
                    + "space pick · \(key("diff.thread.skip", in: "diff")) skip · ")
                + "\(key("overlay.diff", in: "diff")) close"
        case .normal where model.issueReader != nil:
            "\(key("items.start", in: "issue")) start session · \(key("items.add", in: "issue")) add to session · "
                + "\(key("open.browser", in: "issue")) browser · ⎋ back"
        case .normal where model.reader != nil:
            "\(model.keyText(for: "pilot.green")) green · \(key("feedback.session", in: "pr")) new session · "
                + "\(key("pr.session", in: "pr")) session · ⎋ back"
        case .normal where model.repoSetup != nil: "j k move · h l change · space write or not · ↩ next · ⌫ back · ⎋ close"
        case .normal where model.addRepoDialog != nil:
            model.addRepoDialog?.currentTab == .folder
                ? "⇥ complete · ⌃n ⌃p choose · ⌃w up a folder · ⇧⇥ the lists · ⌘↩ add · ⎋ cancel"
                : "type to search · ⌃n ⌃p move · space pick · ⇥ next tab · ⌃r root · ⌃t then · ⌘↩ go · ⎋ cancel"
        case .normal where model.browse.builder != nil:
            switch model.browse.builder?.stage {
            case .values: "↑↓ move · space toggle · ⇥ any / all / none · ↩ done · ⌘S save as query · ⌘C copy · ⎋ back"
            case .save: "type a name · ⇥ glyph · ⌃t tint · ↩ save · ⎋ close"
            case .raw: "paste or type a GitHub query · ↩ read it · ⎋ back"
            default: "type to filter · ↩ apply · ⌘↩ search as text · ⇥ edit tokens · ⌫ remove last · ⎋ close"
            }
        case .normal where model.browse.orgBuilder != nil:
            "↑↓ move · ↩ choose · space toggle · ⌘↩ create the view · ⎋ close"
        case .normal where model.browse.palette != nil:
            "type to find · ⌃n ⌃p move · ↩ go · ⌘↩ search GitHub for it · ⌃b browse a big org whole · ⎋ close"
        case .normal where model.goals.form != nil: "type the title and the goal · ⌘↩ create · ⎋ cancel"
        case .normal where model.goals.swarmForm != nil:
            "the goal, where (↩ adds a typed repo), the team, your say and limits · ⌘↩ ask the lead for a plan · "
                + "⎋ cancel"
        case .normal where model.goals.planDraft != nil: "type it · ⌘↩ save · ⎋ cancel"
        case .normal where model.goals.draft != nil: "edit GOAL.md · ⎋ or ⌘S save as a new version"
        case .normal where model.goals.spawnTyping: "type the reviewer's instructions · ⌘↩ spawn · ⎋ cancel"
        case .normal where model.goals.personas.draft != nil: "edit the persona's file · ⎋ or ⌘S save"
        case .normal where model.browseHints != nil: model.browseHints
        case .visual where model.sessionSelectActive:
            VisualSelectGuard.hint(
                view: "sessions", selected: model.selectedSessionIDs.count, open: nil, copy: nil,
                pin: model.keyText(for: "select.pin"), park: model.keyText(for: "session.park"),
                close: model.keyText(for: "session.close"), delete: true
            ) ?? ""
        case .visual where model.view == .watch || model.view == .prs:
            "\(model.pickedIDs(model.view).count) selected · \(model.keyText(for: "pilot.pause")) pause or resume · space toggle · ⎋ cancel"
        case .visual where model.overlay == .diff:
            "\(model.diffCursor.selection?.count ?? 0) selected · \(model.keyText(for: "row.next")) \(model.keyText(for: "row.prev")) extend · \(model.keyText(for: "diff.ask", in: "diff")) note · \(model.keyText(for: "diff.ask.now", in: "diff")) ask now · \(model.keyText(for: "diff.copy", in: "diff")) copy path:lines · ⎋ cancel"
        case .visual where VisualSelectGuard.hint(view: model.view.rawValue, selected: 0, open: nil, copy: nil) != nil:
            VisualSelectGuard.hint(
                view: model.view.rawValue, selected: model.pickedIDs(model.view).count,
                open: model.keyText(for: "select.open"), copy: model.keyText(for: "select.copy")
            ) ?? ""
        case .visual:
            "\(model.selectedRows.count) selected · space toggle · \(model.keyText(for: "select.copy")) copy path · "
                + "\(model.keyText(for: "select.open")) open session · ⎋ cancel"
        default: nil
        }
    }
}

/// `:` (design/calm board `command`): a card over the status card, a violet-ringed field with the typed line, and the
/// completions under it. ⇥ and ↩ are in the status card and on the chosen row; the COMMAND pill is the status card's.
struct CommandLineView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                Text(":").foregroundStyle(Theme.ask)
                Text(" ")
                CaretText(input: model.commandLine)
                Spacer()
            }
            .font(Theme.mono(13.5))
            .padding(.horizontal, 14)
            .frame(height: 42)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.ask, lineWidth: 1.5))
            completions
        }
        .padding(10)
        .frame(width: 700)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous).fill(Theme.section))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous).strokeBorder(Theme.hairline))
        .shadow(color: Theme.shadow(0.5), radius: 20).shotRegion(.commandLine)
    }
}

extension CommandLineView {
    private static let rowHeight: CGFloat = 36
    private static let visibleRows = 6

    /// Every match, six rows tall at most and scrolled to the one ⇥ / ↓ took.
    @ViewBuilder private var completions: some View {
        let matches = model.commandCompletions
        if !matches.isEmpty {
            let hints = model.commandKeyHints()
            ScrollViewReader { proxy in
                ListScroll {
                    // Lazy: the empty line lists every command (700+), of which six rows show.
                    LazyVStack(alignment: .leading, spacing: 0) {
                        // A shot draws what the window would show: the first rows (it cannot clip a list).
                        let shown = ShotMode.active ? Array(matches.prefix(Self.visibleRows)) : matches
                        ForEach(Array(shown.enumerated()), id: \.offset) { index, match in
                            row(match, selected: index == model.completionIndex, hints: hints).id(index)
                        }
                    }
                }
                .scrollIndicators(.never)
                .frame(height: Self.rowHeight * CGFloat(min(matches.count, Self.visibleRows)))
                .onChange(of: model.completionIndex) { _, index in
                    if let index { proxy.scrollTo(index) }
                }
            }
        }
    }

    private func row(_ match: CommandCompletion, selected: Bool, hints: CommandKeyHints) -> some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                Text(match.label).font(Theme.mono(13)).lineLimit(1)
                if let args = match.arguments {
                    Text(args).font(Theme.mono(12)).foregroundStyle(Theme.fg3).lineLimit(1)
                }
                if match.kind == .alias { CalmChip(text: "alias") }
            }
            .frame(width: 230, alignment: .leading)
            Text(match.summary).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 12)
            if selected {
                HStack(spacing: 6) {
                    KeyCap(text: "⇥", always: true)
                    Text("complete").foregroundStyle(Theme.fg3)
                    Text("·").foregroundStyle(Theme.fg4)
                    KeyCap(text: "↩", always: true)
                    Text("run").foregroundStyle(Theme.fg3)
                }
                .font(Theme.ui(12))
                .fixedSize()
            } else if match.kind == .command, let key = hints.label(for: match.label)?.text {
                Text(key).font(Theme.mono(11)).foregroundStyle(Theme.fg3)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: Self.rowHeight)
        .heedSelected(selected, radius: 8)
        // A click takes it, as ⇥ to it would; a double-click runs it, as ↩.
        .contentShape(Rectangle())
        .pointerStyle(.link)
        // hover-exempt: double-click runs; the single click is `tap` just below
        .onTapGesture(count: 2) { model.clickCompletion(match, run: true) }
        .tap { model.clickCompletion(match) }
    }
}

/// Asks before anything destructive: what will happen, what is kept and why; y or ↩ goes ahead, n, ⎋ or q does not.
struct ConfirmationView: View {
    @Environment(AppModel.self) private var model
    let confirmation: AppModel.Confirmation

    var body: some View {
        // Cancel is always safe, but a click away does not answer a question about something destructive.
        HeedModal(
            title: confirmation.title, size: confirmation.alternatives.isEmpty ? .small : .form,
            dismissOnScrim: false, scrolls: false, onClose: { model.cancelConfirmation() }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(confirmation.lines, id: \.self) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("·").foregroundStyle(confirmation.destructive ? Theme.err : Theme.fg3)
                            Text(line).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .font(Theme.ui(12.5))
                .foregroundStyle(Theme.fg2)
                if !confirmation.kept.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Kept").font(Theme.ui(11, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.fg3)
                        ForEach(confirmation.kept, id: \.self) { line in
                            Text(line).font(Theme.mono(11.5)).foregroundStyle(Theme.block)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        } actions: {
            // Cancelling that does what accepting does (Keep) needs no button of its own; ⎋ still works.
            if confirmation.cancel != confirmation.accept {
                HStack(spacing: 6) {
                    Text(confirmation.cancel)
                    KeyCap(text: "n")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
                .contentShape(Rectangle())
                .tap { model.cancelConfirmation() }
            }
            ForEach(confirmation.alternatives, id: \.key) { alternative in
                HStack(spacing: 6) {
                    Text(alternative.label)
                    KeyCap(text: alternative.key)
                }
                .foregroundStyle(alternative.destructive ? Theme.err : Theme.fg)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(alternative.destructive ? Theme.err.opacity(0.6) : Theme.line))
                .contentShape(Rectangle())
                .tap { model.chooseAlternative(alternative.key) }
            }
            HStack(spacing: 6) {
                Text(confirmation.accept).fontWeight(.semibold)
                KeyCap(text: "↩")
            }
            .foregroundStyle(confirmation.destructive ? Theme.ink : Theme.primaryText)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background {
                if confirmation.destructive { RoundedRectangle(cornerRadius: 6).fill(Theme.err) } else {
                    PrimaryFill(radius: 6)
                }
            }
            .contentShape(Rectangle())
            .tap { model.acceptConfirmation() }
        }
        .shotRegion(.confirm)
    }
}

/// `I` in Sessions: worktrees without a session (main checkouts last), narrowed as you type; ↩ imports one.
struct ImportPickerView: View {
    @Environment(AppModel.self) private var model
    let picker: Typeahead<Worktree>

    var body: some View {
        let matches = picker.matches
        ZStack {
            Theme.scrim.opacity(0.5)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Import a worktree").font(Theme.ui(15, weight: .semibold))
                    Text(
                        "Worktrees of your repos that Heed does not manage yet. Importing resumes the agent session kept there, else starts the agent fresh. Elsewhere on disk? \(model.keyText(for: "session.import.path", in: "sessions")) imports a path; \(model.keyText(for: "session.import.agent", in: "sessions")) picks one agent session."
                    )
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                }
                .padding(18)
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(Theme.fg3)
                    CaretText(input: picker.input).font(Theme.mono(12.5))
                    Spacer()
                    Text("\(matches.count) of \(picker.items.count)").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
                .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
                ScrollViewReader { proxy in
                    ListScroll {
                        ListStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(matches.enumerated()), id: \.element.id) { index, worktree in
                                // Repo and branch, the path small below: room to read, and the matches marked.
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 10) {
                                        RepoChip(repo: worktree.repo, highlight: picker.query).fixedSize()
                                        Highlighted(
                                            text: worktree.branch ?? "detached \(worktree.head)", query: picker.query
                                        )
                                        .font(Theme.mono(12.5))
                                        .lineLimit(1)
                                        if worktree.isMain {
                                            Text("main checkout").font(Theme.ui(11)).foregroundStyle(Theme.fg3)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    WorktreePath(
                                        path: worktree.path,
                                        roots: model.settings.pathRoots,
                                        query: picker.query
                                    )
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 9)
                                .heedSelected(index == picker.cursor, radius: 6)
                                .contentShape(Rectangle())
                                .tap { model.pickImport(worktree) }
                                .id(index)
                            }
                        }
                    }
                    .onChange(of: picker.cursor) { proxy.scrollTo(picker.cursor) }
                }
                .frame(maxHeight: 380)
                if AppModel.looksLikePath(picker.query), matches.isEmpty {
                    HStack(spacing: 8) {
                        KeyCap(text: "↩")
                        Text("import the worktree at \(picker.query)").font(Theme.mono(12))
                        Spacer()
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                }
                HStack {
                    Text(
                        "⌃n ⌃p move · ↩ import · ⎋ cancel · "
                            + "\(model.keyText(for: "session.import.path", in: "sessions")) (in Sessions) imports a path"
                    ).font(Theme.ui(11.5))
                        .foregroundStyle(Theme.fg3)
                    Spacer()
                }
                .padding(14)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
            }
            .frame(width: 640)
            .fixedSize(horizontal: false, vertical: true)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .shadow(color: Theme.shadow(0.5), radius: 30).shotRegion(.picker)
        }
    }
}

/// `Ia`: the agent sessions (Claude Code, codex) kept on this Mac that heed does not have, newest first, narrowed by
/// typing; ↩ imports one where it ran and resumes it.
struct AgentImportView: View {
    @Environment(AppModel.self) private var model
    let picker: Typeahead<Import.AgentSession>

    var body: some View {
        let matches = picker.matches
        ZStack {
            Theme.veil
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Import an agent session").font(Theme.ui(15, weight: .semibold))
                    Text(
                        "Claude Code and codex sessions heed does not have yet, from any folder. Importing resumes it where it ran: on its worktree, in its repo (added if new), or as a chat in its folder."
                    )
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                }
                .padding(18)
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(Theme.fg3)
                    CaretText(input: picker.input).font(Theme.mono(12.5))
                    Spacer()
                    Text("\(matches.count) of \(picker.items.count)").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
                .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
                ScrollViewReader { proxy in
                    ListScroll {
                        ListStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(matches.enumerated()), id: \.element.id) { index, session in
                                // The first prompt, its age, and below it the folder it ran in.
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 10) {
                                        if let worktree = worktree(for: session) {
                                            RepoChip(repo: worktree.repo, highlight: picker.query).fixedSize()
                                        }
                                        Highlighted(
                                            text: session.prompt?.split(separator: "\n").first.map(String.init) ?? "",
                                            query: picker.query
                                        )
                                        .font(Theme.mono(12.5))
                                        .lineLimit(1)
                                        Spacer(minLength: 0)
                                        Highlighted(text: session.agent, query: picker.query)
                                            .font(Theme.mono(11)).foregroundStyle(Theme.fg2).fixedSize()
                                        Text(session.modified.formatted(.relative(presentation: .named)))
                                            .font(Theme.ui(11)).foregroundStyle(Theme.fg3).fixedSize()
                                    }
                                    if let directory = session.directory {
                                        WorktreePath(
                                            path: directory, roots: model.settings.pathRoots, query: picker.query
                                        )
                                    }
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 9)
                                .heedSelected(index == picker.cursor, radius: 6)
                                .contentShape(Rectangle())
                                .tap(radius: 0) { model.pickAgentImport(session) }
                                .id(index)
                            }
                        }
                    }
                    .onChange(of: picker.cursor) { proxy.scrollTo(picker.cursor) }
                }
                .frame(maxHeight: 380)
                HStack {
                    Text("⌃n ⌃p move · ↩ import · ⎋ cancel").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                    Spacer()
                }
                .padding(14)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
            }
            .frame(width: 640)
            .fixedSize(horizontal: false, vertical: true)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .shadow(color: Theme.shadow(0.5), radius: 30).shotRegion(.picker)
        }
    }

    /// The worktree heed knows that the session ran in, for its repo chip.
    private func worktree(for session: Import.AgentSession) -> Worktree? {
        guard let directory = session.directory else { return nil }
        return model.worktrees.first { $0.location.isLocal && $0.path == directory }
    }
}

/// `!`: Run a task. A palette over the session that says where a run goes (the agent's working folder, this Mac or a
/// host), then what the repo defines with a chip for its source, then the built-in commands. ↩ runs the task in the
/// Runs card, ⇧↩ in a terminal tab; a launch configuration heed cannot run opens VS Code.
struct TaskPickerView: View {
    @Environment(AppModel.self) private var model
    let state: AppModel.TaskPickerState

    var body: some View {
        let picker = state.picker
        let matches = picker.matches
        let cursorTask = matches.indices.contains(picker.cursor) ? matches[picker.cursor] : nil
        let recents = model.taskPickerRecents
        ZStack {
            // hover-exempt: backdrop: a click away dismisses
            Theme.scrim.opacity(0.5).onTapGesture { model.cancelTaskPicker() }
            // The list on the left, the selected task's details on the right, centred in the window.
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Theme.fg3)
                        if picker.query.isEmpty {
                            Text("Run a task").font(Theme.ui(14)).foregroundStyle(Theme.fg3)
                        } else {
                            CaretText(input: picker.input).font(Theme.mono(13))
                        }
                        Spacer()
                        if state.loading { Text("reading…").font(Theme.mono(11)).foregroundStyle(Theme.fg3) }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.bg3))
                    .padding(10)
                    HStack(spacing: 8) {
                        Image(systemName: "folder").font(.system(size: 11)).foregroundStyle(Theme.fg3)
                        Text(state.folder).font(Theme.mono(12)).foregroundStyle(Theme.fg2)
                            .lineLimit(1).truncationMode(.head)
                        Text("·").foregroundStyle(Theme.fg3)
                        Text(state.place).font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                    ScrollViewReader { proxy in
                        ListScroll {
                            ListStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(matches.enumerated()), id: \.offset) { index, task in
                                    if let heading = TaskPalette.heading(
                                        for: task,
                                        after: index > 0 ? matches[index - 1] : nil, recents: recents
                                    ) {
                                        Text(heading).font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.fg2)
                                            .padding(.horizontal, 20).padding(.top, index == 0 ? 2 : 12).padding(
                                                .bottom,
                                                6
                                            )
                                    }
                                    row(task, index: index, query: picker.query, selected: index == picker.cursor)
                                        .id(index)
                                }
                            }
                        }
                        .onChange(of: picker.cursor) { proxy.scrollTo(picker.cursor) }
                    }
                    .frame(maxHeight: 420)
                    if matches.isEmpty, !state.loading {
                        Text(picker.items.isEmpty ? "No tasks here." : "No task matches.")
                            .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                            .padding(.horizontal, 20).padding(.vertical, 10)
                    }
                    ForEach(state.notes, id: \.self) { note in
                        Text(note).font(Theme.ui(12)).foregroundStyle(Theme.block)
                            .padding(.horizontal, 20).padding(.vertical, 6)
                    }
                    HStack(spacing: 16) {
                        if cursorTask?.opensInEditor == true {
                            hint("↩", "open in VS Code")
                        } else {
                            hint("↩", "run in the card")
                            hint("⇧↩", "in a tab")
                        }
                        hint("⌃r", "read again")
                        hint("esc", "close")
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
                .frame(width: 460)
                taskDetailPane(cursorTask)
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: Theme.shadow(0.5), radius: 30).shotRegion(.picker)
        }
    }

    /// The selected task: its command, what its last run printed and how its runs have gone.
    @ViewBuilder private func taskDetailPane(_ task: TaskSpec?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let task {
                let detail = model.taskDetail(of: task)
                VStack(alignment: .leading, spacing: 6) {
                    Text(task.name).font(Theme.ui(14, weight: .semibold)).foregroundStyle(Theme.fg).lineLimit(1)
                    Text(detail.command).font(Theme.mono(11.5)).foregroundStyle(Theme.fg2)
                        .lineLimit(3).textSelection(.enabled)
                        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.bg))
                }
                section(detail.running ? "Output so far" : "Last output") {
                    if detail.tail.isEmpty {
                        Text("Nothing has run here yet.").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    } else {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(Array(detail.tail.enumerated()), id: \.offset) { _, line in
                                Text(line.isEmpty ? " " : line).font(Theme.mono(11)).foregroundStyle(Theme.fg2)
                                    .lineLimit(1).truncationMode(.tail)
                            }
                        }
                        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.bg))
                    }
                }
                section("Duration") {
                    if let history = detail.history, !history.entries.isEmpty {
                        HStack(alignment: .bottom, spacing: 4) {
                            ForEach(
                                Array(zip(history.entries, history.heights).enumerated().reversed()),
                                id: \.offset
                            ) { _, pair in
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(pair.0.exit == 0 ? Theme.done : pair.0.exit == nil ? Theme.fg3 : Theme.err)
                                    .frame(width: 14, height: max(3, 36 * pair.1))
                            }
                            Spacer(minLength: 0)
                            if let typical = history.typical {
                                Text("usually \(RunControl.clock(typical))").font(Theme.ui(12))
                                    .foregroundStyle(Theme.fg2)
                            }
                        }
                        .frame(height: 38, alignment: .bottom)
                    } else {
                        Text("No runs yet.").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    }
                }
            } else {
                Text("Nothing selected.").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: 380, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.fg.opacity(0.03))
        .overlay(alignment: .leading) { Theme.line.frame(width: 1) }
        .axID("task-detail")
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.ui(11.5, weight: .medium)).foregroundStyle(Theme.fg3)
            content()
        }
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            Text(key).font(Theme.mono(11.5))
            if !label.isEmpty { Text(label).font(Theme.ui(11.5)) }
        }
        .foregroundStyle(Theme.fg3)
    }

    private func row(_ task: TaskSpec, index _: Int, query: String, selected: Bool) -> some View {
        let last = model.lastRunBadge(of: task)
        return HStack(spacing: 12) {
            Text(task.chipName).font(Theme.mono(11.5, weight: .medium)).foregroundStyle(task.source.chipColor)
                .lineLimit(1).fixedSize()
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 6).fill(task.source.chipColor.opacity(0.16)))
                .frame(width: 76, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Highlighted(text: task.name, query: query).font(Theme.ui(13.5, weight: .medium)).lineLimit(1)
                if let detail = task.detail { Text(detail).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1) }
            }
            Spacer(minLength: 8)
            if task.opensInEditor {
                Text("Open in VS Code").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
            } else {
                Text(last.glyph).font(Theme.mono(11.5))
                    .foregroundStyle(last.glyph == "✓" ? Theme.done : last.glyph == "✕" ? Theme.err : Theme.fg3)
                Text(last.age).font(Theme.mono(11)).foregroundStyle(Theme.fg3).frame(minWidth: 28, alignment: .trailing)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .heedSelected(selected, radius: 10)
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
        .tap { model.pickTask(task) }
    }
}

extension TaskSpec {
    /// The chip's words: the source, or the package manager for package.json's scripts.
    var chipName: String {
        source == .packageJSON ? (command.split(separator: " ").first.map(String.init) ?? "npm") : source.rawValue
    }
}

extension TaskSource {
    /// The chip's colour: one per source family, in the palette's own hues.
    var chipColor: Color {
        switch self {
        case .mise, .dotnet: Theme.ask
        case .make, .cargo, .just: Theme.block
        case .packageJSON, .deno, .go: Theme.done
        case .vscode, .taskfile: Theme.busy
        case .config: Theme.fg2
        }
    }
}

/// `P` in Sessions: a path with directory completion and a preview of what is there; ↩ imports that worktree.
struct PathImportView: View {
    @Environment(AppModel.self) private var model
    let state: AppModel.PathImport

    var body: some View {
        ZStack {
            Theme.scrim.opacity(0.5)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Import a path").font(Theme.ui(15, weight: .semibold))
                    Text(
                        "Any worktree of any repo, wherever it is. A repo Heed does not know is added (and kept in [worktrees] repo_paths)."
                    )
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(18)
                HStack(spacing: 6) {
                    Image(systemName: "folder").font(.system(size: 11)).foregroundStyle(Theme.fg3)
                    CaretText(input: state.input).font(Theme.mono(12.5)).lineLimit(1).truncationMode(.head)
                    Spacer()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(Theme.pane)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
                .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
                if let preview = state.preview {
                    HStack(spacing: 8) {
                        Image(systemName: state.importable ? "checkmark.circle.fill" : "minus.circle")
                            .foregroundStyle(state.importable ? Theme.done : Theme.fg3)
                        Text(preview).font(Theme.mono(12)).foregroundStyle(state.importable ? Theme.fg : Theme.fg3)
                            .lineLimit(1)
                        Spacer()
                        if state.importable {
                            KeyCap(text: "↩")
                            Text("import").font(Theme.ui(12)).foregroundStyle(Theme.fg2)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(state.candidates.enumerated()), id: \.element) { index, path in
                        HStack(spacing: 8) {
                            Image(systemName: "folder").font(.system(size: 10)).foregroundStyle(Theme.fg3)
                            Text((path as NSString).lastPathComponent + "/").font(Theme.mono(12))
                            Spacer()
                            if index == state.cursor { KeyCap(text: "⇥") }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 5)
                        .heedSelected(index == state.cursor, radius: 6)
                    }
                    if state.candidates.isEmpty {
                        Text("No folders here to complete.").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                            .padding(.horizontal, 18).padding(.vertical, 8)
                    }
                }
                .padding(.vertical, 6)
                HStack {
                    Text("⇥ complete · ⌃n ⌃p choose · ⌃w up a folder · ↩ import · ⎋ cancel")
                        .font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                    Spacer()
                }
                .padding(14)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
            }
            .frame(width: 640)
            .fixedSize(horizontal: false, vertical: true)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .shadow(color: Theme.shadow(0.5), radius: 30).shotRegion(.picker)
        }
    }
}

/// The title bar's gentle nudge towards the tutor: the tour, this view's lesson, or one left halfway. Click to start
/// it,
/// × (or `:tutor.hide`) to stop being reminded of it.
private struct TutorReminderView: View {
    @Environment(AppModel.self) private var model
    let reminder: TutorReminder
    let compact: Bool

    var body: some View {
        HStack(spacing: 6) {
            Button { model.startRemindedLesson() } label: {
                HStack(spacing: 6) {
                    Text(compact ? "tutor" : reminder.text).fixedSize()
                    if let key = model.keyLabel(for: "tutor") { KeyCap(text: key) }
                }
            }
            .buttonStyle(HoverButtonStyle())
            .help("Start the lesson")
            IconButton("xmark", "Stop reminding me", command: "tutor.hide", size: .inline) { model.hideTutorReminder() }
                .frame(width: 16, height: 16)
        }
        .foregroundStyle(Theme.block)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Capsule().fill(Theme.block.opacity(0.10)))
        .overlay(Capsule().strokeBorder(Theme.block.opacity(0.35)))
        .shotRegion(.tutorReminder)
    }
}

/// `gH`: the hosts heed drives over ssh and the ones in ~/.ssh/config or on your tailnet it could add, with the
/// selected host's checks.
struct HostsPickerView: View {
    @Environment(AppModel.self) private var model
    let picker: Typeahead<AppModel.HostRow>

    var body: some View {
        let matches = picker.matches
        let selected = matches.indices.contains(picker.cursor) ? matches[picker.cursor] : nil
        ZStack {
            Theme.scrim.opacity(0.5)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Hosts").font(Theme.ui(15, weight: .semibold))
                    Text(
                        "Machines heed drives over ssh, with your own config, keys and agent. ↩ adds one from ~/.ssh/config or your tailnet, or checks one again."
                    )
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                }
                .padding(18)
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(Theme.fg3)
                    CaretText(input: picker.input).font(Theme.mono(12.5))
                    Spacer()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
                .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        if matches.isEmpty {
                            Text(
                                "No hosts in ~/.ssh/config or on your tailnet. Add [hosts.<name>] ssh = \"user@address\" to config.toml."
                            )
                            .font(Theme.ui(12)).foregroundStyle(Theme.fg3).padding(18)
                        }
                        ForEach(Array(matches.enumerated()), id: \.element.id) { index, row in
                            let palette = HostPalette.color(
                                for: row.name,
                                configured: model.config.hosts[row.name]?.color
                            )
                            // The machines on your tailnet that are not hosts yet, under their own heading.
                            if row.machine != nil, index == 0 || matches[index - 1].machine == nil {
                                Text("ON YOUR TAILNET").font(Theme.ui(10.5, weight: .semibold)).tracking(0.7)
                                    .foregroundStyle(Theme.fg3)
                                    .padding(.horizontal, 18).padding(.top, index == 0 ? 8 : 12).padding(.bottom, 4)
                            }
                            HStack(spacing: 10) {
                                if let machine = row.machine {
                                    Circle().fill(machine.online ? Theme.done : Theme.fg3.opacity(0.6))
                                        .frame(width: 7, height: 7).frame(width: 9)
                                } else {
                                    RoundedRectangle(cornerRadius: 2).fill(palette.swatch).frame(width: 9, height: 9)
                                }
                                Highlighted(text: row.name, query: picker.query).font(Theme.mono(13, weight: .semibold))
                                    .foregroundStyle(row.machine?.online == false ? Theme.fg3 : Theme.fg)
                                Spacer(minLength: 8)
                                if let machine = row.machine {
                                    if machine.hasTailscaleSSH {
                                        Text("Tailscale SSH").font(Theme.mono(10)).foregroundStyle(Theme.fg2)
                                            .padding(.horizontal, 5).padding(.vertical, 1)
                                            .background(Capsule().fill(Theme.bg3))
                                    }
                                    Text("\(machine.os)\(machine.online ? "" : " · offline") · add")
                                        .font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1)
                                } else {
                                    Text(row.configured ? row.summary : "\(row.summary) · add")
                                        .font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .heedSelected(index == picker.cursor, radius: 6)
                            .contentShape(Rectangle())
                            .tap { model.pickHost(row) }
                        }
                    }
                    .frame(width: 330, alignment: .leading)
                    .overlay(alignment: .trailing) { Theme.line.frame(width: 1) }
                    HostChecks(row: selected).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 220, alignment: .top)
                HStack(spacing: 14) {
                    Spacer()
                    Text("⌃n ⌃p move · ↩ add or check · ⌃r where repos are · ⎋ close").font(Theme.mono(11))
                        .foregroundStyle(Theme.fg3)
                }
                .padding(14)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
            }
            .frame(width: 720)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line))
            .shadow(color: Theme.shadow(0.5), radius: 30)
            .shotRegion(.dialog)
        }
    }
}

/// A host's checks: connected and how fast, git, zmx, agents; or what stops heed from reaching it.
private struct HostChecks: View {
    @Environment(AppModel.self) private var model
    let row: AppModel.HostRow?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let row {
                Text(row.configured ? "CHECKS FOR @\(row.name)" : "@\(row.name) IS NOT ADDED YET")
                    .font(Theme.ui(10.5, weight: .semibold)).tracking(0.7).foregroundStyle(Theme.fg3)
                if row.configured {
                    switch model.hostStatus(row.name) {
                    case .unknown:
                        check(nil, "checking…")
                    case let .connected(info):
                        if let machine = model.tailnetMachine(for: row.name) {
                            check(true, "connected in \(info.latencyMilliseconds) ms over your tailnet" + (
                                machine.hasTailscaleSSH ? ", with Tailscale SSH" : " through your ssh agent"
                            ))
                            check(true, (info.link.map { "\($0.label) · " } ?? "") + machine.dnsName)
                        } else {
                            check(true, "connected in \(info.latencyMilliseconds) ms through your ssh agent")
                        }
                        check(true, "\(info.platform)")
                        check(info.git != nil, info.git.map { "git \($0)" } ?? "git not found")
                        check(
                            info.zmx != nil,
                            info.zmx.map { "zmx \($0): sessions here outlive the link" }
                                ?? "zmx not installed: sessions here end when the link drops"
                        )
                        if info.zmx == nil { ZmxInstallHint(commands: ZmxInstall.commands(
                            platform: info.platform,
                            os: info.os
                        )) }
                        check(
                            !info.agents.isEmpty,
                            info.agents.isEmpty ? "no agents found" : "agents: \(info.agents.joined(separator: ", "))"
                        )
                        RepoRootsCheck(host: row.name)
                    case let .needsAuth(detail):
                        check(false, "ssh needs your key: \(detail)", color: Theme.ask)
                        Text("Unlock or add your key (ssh-add), then ↩ checks again.").font(Theme.ui(12))
                            .foregroundStyle(Theme.fg3)
                    case .hostKeyChanged:
                        check(false, "host key changed: blocked", color: Theme.err)
                        Text(
                            "The key does not match known_hosts. Check it with the host's owner before connecting by hand."
                        )
                        .font(Theme.ui(12)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
                    case .unknownHostKey:
                        check(false, "host key not known yet", color: Theme.block)
                        Text(
                            "Connect once in a terminal (ssh \(model.config.hosts[row.name]?.ssh ?? row.name)) to check and accept its key."
                        )
                        .font(Theme.ui(12)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
                    case let .offline(reason, lastSeen):
                        check(false, "offline: \(reason)", color: Theme.fg3)
                        if let lastSeen {
                            Text("last seen \(Clock.relative(lastSeen))").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                        }
                    case let .tailscale(issue):
                        TailscaleIssueView(issue: issue)
                    }
                } else if let machine = row.machine {
                    check(
                        machine.online,
                        machine.online ? "online on your tailnet" : "offline"
                            + (machine.lastSeen.map { ": last seen \(Clock.relative($0))" } ?? ""),
                        color: Theme.fg3
                    )
                    check(
                        machine.hasTailscaleSSH,
                        machine.hasTailscaleSSH
                            ? "Tailscale SSH: your tailnet identity logs you in, no key needed"
                            : "no Tailscale SSH: your own ssh keys log in",
                        color: Theme.fg3
                    )
                    Text(machine.dnsName).font(Theme.mono(11.5)).foregroundStyle(Theme.fg3).textSelection(.enabled)
                    Text(
                        "↩ adds it to config.toml as [hosts.\(row.name)] tailscale = \"\(machine.name)\" and checks it."
                    )
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("↩ adds it to config.toml as [hosts.\(row.name)] and checks it.").font(Theme.ui(12))
                        .foregroundStyle(Theme.fg3)
                }
            }
        }
        .padding(18)
    }

    private func check(_ ok: Bool?, _ text: String, color: Color? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(ok == nil ? "◌" : ok! ? "✓" : "–").foregroundStyle(color ?? (ok == true ? Theme.done : Theme.fg3))
                .frame(width: 12)
            Text(text).font(Theme.ui(12.5)).foregroundStyle(ok == false ? (color ?? Theme.fg2) : Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Where heed looks for repos on a host that answers, and how many it found there; none says how to choose folders.
private struct RepoRootsCheck: View {
    @Environment(AppModel.self) private var model
    let host: String

    var body: some View {
        let roots = (model.config.hosts[host]?.repoRoots ?? HostConfig.defaultRepoRoots).joined(separator: ", ")
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            switch model.repoCount(on: host) {
            case nil:
                Text("◌").foregroundStyle(Theme.fg3).frame(width: 12)
                Text("looking for repos under \(roots)…").font(Theme.ui(12.5))
            case 0?:
                Text("–").foregroundStyle(Theme.block).frame(width: 12)
                (Text("no repos under \(roots): ").foregroundStyle(Theme.block)
                    + Text("⌃r chooses folders").foregroundStyle(Theme.fg2))
                    .font(Theme.ui(12.5)).fixedSize(horizontal: false, vertical: true)
            case let count?:
                Text("✓").foregroundStyle(Theme.done).frame(width: 12)
                Text("\(count) repo\(count == 1 ? "" : "s") under \(roots)").font(Theme.ui(12.5))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// "Where are your projects on @host?": the folders found there with their repos, picked with space, a line to add one
/// by hand, and where worktrees go. ↩ writes them to config.toml; ⎋ leaves config as it is.
struct HostRootsView: View {
    @Environment(AppModel.self) private var model
    let chooser: HostRootsChooser

    var body: some View {
        ZStack {
            Theme.scrim.opacity(0.5)
                // hover-exempt: backdrop: a click away dismisses
                .onTapGesture { model.cancelHostRootsChooser() }
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Where are your projects on @\(chooser.host)?").font(Theme.ui(15, weight: .semibold))
                    Text(
                        "Heed looks for repos in these folders, two levels deep. The ones holding repos are picked; space picks or drops one."
                    )
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
                }
                .padding(18)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(chooser.rows.enumerated()), id: \.element.folder.path) { index, row in
                        line(index) {
                            Image(systemName: row.chosen ? "checkmark.square.fill" : "square")
                                .font(.system(size: 12)).foregroundStyle(row.chosen ? Theme.done : Theme.fg3)
                            Text(row.folder.path).font(Theme.mono(12.5, weight: .semibold))
                                .foregroundStyle(row.chosen ? Theme.fg : Theme.fg2)
                            Spacer(minLength: 8)
                            Text(row.folder.repos.map { "\($0) repo\($0 == 1 ? "" : "s")" } ?? "added by you")
                                .font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                        }
                    }
                    if chooser.rows.isEmpty {
                        Text("No folders with repos found in the usual places.").font(Theme.ui(12))
                            .foregroundStyle(Theme.fg3).padding(.horizontal, 18).padding(.vertical, 8)
                    }
                    line(chooser.addRow) {
                        Image(systemName: "plus").font(.system(size: 11)).foregroundStyle(Theme.fg3).frame(width: 14)
                        if case let .folder(text) = chooser.editing {
                            CaretText(input: chooser.caret(for: text)).font(Theme.mono(12.5))
                        } else {
                            Text("add a folder…").font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                        }
                        Spacer(minLength: 8)
                        KeyCap(text: "a")
                    }
                }
                .padding(.vertical, 6)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
                line(chooser.worktreeRow) {
                    Text("worktrees go in").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                    if case let .worktreeRoot(text) = chooser.editing {
                        CaretText(input: chooser.caret(for: text)).font(Theme.mono(12.5))
                    } else {
                        Text(chooser.worktreeRoot).font(Theme.mono(12.5, weight: .semibold))
                    }
                    Spacer(minLength: 8)
                    KeyCap(text: "w")
                }
                .padding(.vertical, 6)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
                if let problem = chooser.problem {
                    Text(problem).font(Theme.ui(12)).foregroundStyle(Theme.block)
                        .padding(.horizontal, 18).padding(.bottom, 8)
                }
                HStack(spacing: 14) {
                    Text("Saved to config.toml as [hosts.\(chooser.host)] repo_roots and worktree_root.")
                        .font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                    Spacer()
                    Text("↩ save · ⎋ skip").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                }
                .padding(14)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
            }
            .frame(width: 560)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line))
            .shadow(color: Theme.shadow(0.5), radius: 30)
            .shotRegion(.dialog)
        }
    }

    private func line(_ index: Int, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 10) { content() }
            .padding(.horizontal, 18)
            .padding(.vertical, 7)
            .heedSelected(index == chooser.cursor, radius: 6)
    }
}

/// What Tailscale needs before heed can reach a host over the tailnet, and how to get there.
private struct TailscaleIssueView: View {
    let issue: TailscaleIssue

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch issue {
            case .notInstalled:
                line("Tailscale is not installed", color: Theme.block)
                hint("This host is on your tailnet. Install Tailscale on this Mac, then ↩ checks again:")
                ForEach(TailscaleCLI.install, id: \.self) { command in
                    Text(command).font(Theme.mono(11.5)).textSelection(.enabled).padding(.leading, 20)
                }
            case .off:
                line("Tailscale is off", color: Theme.block)
                hint("Turn it on from Tailscale in the menu bar, then ↩ checks again.")
            case let .needsLogin(url):
                line("Sign in to Tailscale", color: Theme.ask)
                hint(url == nil
                    ? "Sign in from Tailscale in the menu bar, then ↩ checks again."
                    : "↩ opens the sign-in page in your browser; sign in there, then ↩ checks again.")
            case let .checkAuth(url):
                line("Tailscale SSH wants you to confirm it is you", color: Theme.ask)
                hint(
                    "↩ opens \(URL(string: url)?.host ?? "the page") in your browser; confirm there, then ↩ checks again."
                )
            }
        }
    }

    private func line(_ text: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("–").foregroundStyle(color).frame(width: 12)
            Text(text).font(Theme.ui(12.5)).foregroundStyle(color)
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(Theme.ui(12)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
    }
}

/// How to install zmx (heed ships none): the lines for this machine, selectable, and where to read more.
struct ZmxInstallHint: View {
    let commands: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(commands
                .isEmpty ? "Install zmx there, then ↩ checks again:" : "To install it there, then ↩ checks again:")
                .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            ForEach(commands, id: \.self) { line in
                Text(line).font(Theme.mono(11.5)).foregroundStyle(Theme.fg)
                    .textSelection(.enabled)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Theme.pane))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("or see \(ZmxInstall.site)").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
        }
        .padding(.leading, 20)
    }
}

/// `gB` / `gR` with several places to go: the session's PRs and issues (or repos), numbered.
struct LinkPickerView: View {
    @Environment(AppModel.self) private var model
    let picker: LinkPicker

    var body: some View {
        ZStack {
            Theme.scrim.opacity(0.5)
                // hover-exempt: backdrop: a click away dismisses
                .onTapGesture { model.cancelLinkPicker() }
            VStack(alignment: .leading, spacing: 0) {
                Text(picker.title).font(Theme.ui(15, weight: .semibold)).padding(18)
                ForEach(Array(picker.links.enumerated()), id: \.element) { index, link in
                    // A heading where the kind changes: pull requests, then issues.
                    if index == 0 || kind(picker.links[index - 1]) != kind(link), let heading = kind(link) {
                        Text(heading).font(Theme.ui(11, weight: .semibold)).foregroundStyle(Theme.fg3)
                            .padding(.horizontal, 18).padding(.top, index == 0 ? 0 : 8).padding(.bottom, 2)
                    }
                    HStack(spacing: 10) {
                        Text(index < 9 ? "\(index + 1)" : " ").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                            .frame(width: 12)
                        Image(systemName: icon(link)).font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(tint(link))
                        Text(link.label).font(Theme.mono(12.5, weight: .semibold))
                        Text(title(link)).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(state(link)).font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .heedSelected(index == picker.cursor, radius: 6)
                    .contentShape(Rectangle())
                    .tap { model.open(link, browser: true) }
                }
                HStack(spacing: 14) {
                    hint("1–9", "open")
                    hint("j k ↩", "move, open")
                    hint("o", "open ones")
                    hint("p", "open PRs")
                    hint("a", "all")
                    hint("⎋", "close")
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Theme.line.frame(height: 1) }
            }
            .frame(width: 560, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
            .shadow(color: Theme.shadow(0.5), radius: 30)
            .shotRegion(.picker)
        }
    }

    private func kind(_ link: SessionLink) -> String? {
        switch link {
        case .pull: "Pull requests"
        case .issue: "Issues"
        case .repo: nil
        }
    }

    private func tint(_ link: SessionLink) -> Color {
        switch link {
        case let .pull(ref):
            switch model.github.pull(ref)?.state {
            case .open: Theme.done
            case .merged: Theme.ask
            case .closed: Theme.err
            case nil: Theme.fg3
            }
        case let .issue(ref): model.issueInfo[ref].map { $0.closed ? Theme.ask : Theme.done } ?? Theme.fg3
        case .repo: Theme.fg3
        }
    }

    private func icon(_ link: SessionLink) -> String {
        switch link {
        case .pull: "arrow.triangle.pull"
        case .issue: "smallcircle.filled.circle"
        case .repo: "folder"
        }
    }

    private func title(_ link: SessionLink) -> String {
        switch link {
        case let .pull(ref): model.github.pull(ref)?.title ?? ""
        case let .issue(ref): model.issue(for: ref)?.title ?? ""
        case .repo: ""
        }
    }

    private func state(_ link: SessionLink) -> String {
        switch link {
        case let .pull(ref): model.github.pull(ref).map { $0.state.rawValue.lowercased() } ?? ""
        case let .issue(ref): model.issueInfo[ref].map { $0.closed ? "closed" : "open" } ?? ""
        case .repo: ""
        }
    }

    private func hint(_ keys: String, _ text: String) -> some View {
        HStack(spacing: 5) {
            KeyCap(text: keys)
            Text(text).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
        }
    }
}
