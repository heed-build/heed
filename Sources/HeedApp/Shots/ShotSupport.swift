import HeedCore
import SwiftUI

/// Screenshot mode (`HEED_SHOTS`): panes draw scripted transcripts instead of shells, the clock is pinned, and views
/// report the frames of their named regions so shots can crop to them and highlight them.
@MainActor
enum ShotMode {
    static var active = false
    /// Which one of a repeated element the shot is about (a settings section's title, a setting's key, a session's
    /// title): views that repeat mark only the one whose key matches, with `shotRegion(_:item:)`.
    static var item: String?
    /// `HEED_SHOTS_APPEARANCE=light` draws every shot in light mode (to a scratch folder or docs/images/shots/light);
    /// anything else is dark, which is what the docs show.
    static var light = ProcessInfo.processInfo.environment["HEED_SHOTS_APPEARANCE"] == "light"
    static var colorScheme: ColorScheme { light ? .light : .dark }
    static var appearance: NSAppearance? { NSAppearance(named: light ? .aqua : .darkAqua) }
}

/// The parts of the UI a shot can crop to or highlight. Views mark them with `.shotRegion(_:)`.
enum ShotRegion: String, CaseIterable {
    case titleBar, viewTabs, statusBar
    case sidebar, rail, center, tabStrip, paneHeader, panes, inspector, needsYou
    case dialog, confirm, picker, leaderHints, commandLine, filterPill, help
    case tutorBanner, tutorCard, tutorReminder, inferenceReminder, nudgePill
    case worktreeTable, repoHeader, cleanupBar, setupBanner, addRepo, toolchainCard, toolchainPage, addRepoToolchain
    case list, syncBanner, runs, runsColumn, notesTab, notesCard, undoesCard
    case helperSplit, helperCloseOut, helperTiles, helperLine, helperList
    case resumeBanner, unheardBanner, quickSettings, promotion, panelLine, panelPopover, sidePane,
         pullTriage
    case reader
    case diffFiles, diffBody
    case historyFilters, historyList, historyDetail
    case ledgerList, ledgerDetail
    case auditList, auditDetail, auditGrants
    case dashboardHeadline, dashboardTiles, dashboardShipped, dashboardBests, dashboardCalendar, dashboardAgents,
         dashboardWeeks, dashboardRepos,
         dashboardGoals
    case logList, logDetail, logUsage, logCallers
    case telemetryBanner, telemetryTiles, telemetryPanels, telemetrySpans, telemetryTrace, traceTiles, traceTurns,
         traceDetail
    case pilotDetail, pilotActivity
    case autopilotCards, autopilotDetail, autopilotMatrix, autopilotNow, autopilotDone, autopilotRail,
         autopilotStalled
    case ledgerVersions, browseRail, browseList, browseDetail, browsePalette, browseBuilder, browseRead, browseWork,
         browseChecks,
         browseRun,
         browseBulk
    case goalsList, goalsOverview, goalsDoc, goalVersions, goalForm, inspectorGoal
    case historyPaneTabs, historyPaneBar, mindmapColumns, mindmapDetail, standupList, standupDetail, goalPaneTabs,
         goalGuide, goalLeft,
         goalRow
    case goalsBoard, goalMatrix, goalProposals
    case goalRunHeader, goalLead, goalRail, goalOutline, goalBoardPage, goalPlanPage, workerPopover, planItems
    case goalsUnassigned, goalAsk
    case goalReviewers, goalReviewerList, goalReviewerDetail, goalSpawn, goalBars, goalHappy
    case goalPersonas, goalPersonaList, goalPersonaWhy, goalPersonaFile
    case goalEvaluations, goalEvaluator, goalFriction, goalLenses
    case goalMirror, goalSources, sourceForm
    case goalSwarm, swarmPlan, swarmOutline, swarmEditor, swarmQuestions, swarmVersions, swarmSteering, swarmDiff
    case swarmForm, swarmLimit, swarmTask, swarmOrder, swarmHeld
    case swarmAgentLog, swarmAsk
    case swarmAgents, swarmAgent, swarmNeedsYou, swarmDigest, swarmMap, swarmSummary, swarmRules
    case goalWizard, handoffCard, wizardRail, wizardPlan, wizardMeters, wizardPanel, wizardDone, wizardReplacements,
         tldr
    case wizardSplit, splitBoard, splitWho, splitFold, splitDefine, goalPage, goalPageNext
    case wizardCareful, wizardGo, goWhatHappens
    case settingsTabs, settingsSection, settingsRow, settingsCog, toolbarSlot
    case sessionRow, sessionFoot, prRow, inspectorPR, inspectorIssues, approvalRow
    case startWorkChips, startWorkPrompt, splitPart, pilotChecklist, diffNote
    case contextMenu, menuBarMenu, notificationBanner, hostStrip
    case noticeLog, worktreeMenu
    case railPopover, railDock, timeline, popout
}

struct ShotRegionKey: PreferenceKey {
    static let defaultValue: [ShotRegion: Anchor<CGRect>] = [:]
    static func reduce(value: inout [ShotRegion: Anchor<CGRect>], nextValue: () -> [ShotRegion: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// Names this view's frame for screenshots. Free outside shot mode: an anchor nobody reads.
    func shotRegion(_ region: ShotRegion) -> some View {
        // transform, not set: a region inside another (panes inside center) must survive the outer one.
        transformAnchorPreference(key: ShotRegionKey.self, value: .bounds) { value, anchor in value[region] = anchor }
    }

    /// One of several: a region only when the shot's `item` is this view's key.
    func shotRegion(_ region: ShotRegion, item key: String) -> some View {
        shotRegion(ShotMode.active && ShotMode.item == key ? region : nil)
    }

    /// The same, for a view that is a region only sometimes (one sidebar group of several).
    func shotRegion(_ region: ShotRegion?) -> some View {
        transformAnchorPreference(key: ShotRegionKey.self, value: .bounds) { value, anchor in
            if let region { value[region] = anchor }
        }
    }
}

/// Reads the regions' frames during rendering (crops need them after), and draws highlights: the named regions at
/// full brightness with an amber outline, everything else dimmed.
final class ShotFrames {
    var rects: [ShotRegion: CGRect] = [:]

    /// Keeps the frames for cropping after the render, and returns the highlighted ones.
    func record(_ rects: [ShotRegion: CGRect], highlight: [ShotRegion]) -> [CGRect] {
        self.rects = rects
        return highlight.compactMap { rects[$0] }
    }
}

struct ShotFrame<Content: View>: View {
    let highlight: [ShotRegion]
    let frames: ShotFrames
    @ViewBuilder let content: Content

    var body: some View {
        content.overlayPreferenceValue(ShotRegionKey.self) { anchors in
            GeometryReader { proxy in
                let lit = frames.record(anchors.mapValues { proxy[$0] }, highlight: highlight)
                if !lit.isEmpty {
                    ZStack {
                        Path { path in
                            path.addRect(CGRect(origin: .zero, size: proxy.size))
                            for rect in lit {
                                path.addRoundedRect(in: rect, cornerSize: CGSize(width: 6, height: 6))
                            }
                        }
                        .fill(Color.black.opacity(0.6), style: FillStyle(eoFill: true))
                        ForEach(Array(lit.enumerated()), id: \.offset) { _, rect in
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(Color(hex: 0xF0A53A), lineWidth: 2)
                                .frame(width: rect.width, height: rect.height)
                                .position(x: rect.midX, y: rect.midY)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
        }
    }
}

/// A pane's terminal in shot mode: the fixture's transcript, styled like the real terminal.
struct FakeTerminal: View {
    let pane: PaneSpec
    @Environment(\.zenFlat) private var zenFlat
    /// A named terminal theme (`HEED_SHOTS_TERMINAL`), else the window's own look.
    private var themed: TerminalColors? { TerminalTheme.shared.live }

    var body: some View {
        let text = ShotPeek.transcripts[pane.id] ?? Fixtures.transcripts[pane.id] ?? Fixtures.prompt(for: pane)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in Self.styled(line) }
            Spacer(minLength: 0)
        }
        .font(Theme.mono(12.5))
        .foregroundStyle(themed.map { Color(hex: UInt32($0.foreground, radix: 16) ?? 0) } ?? Theme.fg)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(zenFlat ? Theme
            .zenField : (themed.map { Color(hex: UInt32($0.background, radix: 16) ?? 0) } ?? Theme.pane))
    }

    /// `{green}you@mac{/} %` → styled runs.
    static func styled(_ line: String) -> Text {
        var result = Text("")
        var style: String?
        var rest = Substring(line)
        while !rest.isEmpty {
            if rest.hasPrefix("{"), let close = rest.firstIndex(of: "}") {
                let tag = String(rest[rest.index(after: rest.startIndex) ..< close])
                style = tag == "/" ? nil : tag
                rest = rest[rest.index(after: close)...]
                continue
            }
            let next = rest.firstIndex(of: "{") ?? rest.endIndex
            let run = Text(String(rest[..<next]))
            result = Text("\(result)\(apply(style, to: run))")
            rest = rest[next...]
        }
        return Text("\(result) ")
    }

    private static func apply(_ style: String?, to text: Text) -> Text {
        switch style {
        case "dim": text.foregroundColor(Theme.fg3)
        case "bold": text.bold()
        case "green": text.foregroundColor(Theme.done)
        case "blue": text.foregroundColor(Theme.busy)
        case "amber": text.foregroundColor(Theme.block)
        case "red": text.foregroundColor(Theme.err)
        case "violet": text.foregroundColor(Theme.ask)
        default: text
        }
    }
}

/// A list's stack: lazy in the app, plain in shot mode (the offscreen renderer draws nothing inside lazy stacks).
struct ListStack<Content: View>: View {
    var alignment: HorizontalAlignment = .center
    var spacing: CGFloat?
    @ViewBuilder let content: Content

    var body: some View {
        if ShotMode.active {
            VStack(alignment: alignment, spacing: spacing) { content }
        } else {
            LazyVStack(alignment: alignment, spacing: spacing) { content }
        }
    }
}

/// A scroll view in the app; in shot mode its content, top-aligned and clipped (the offscreen renderer draws nothing
/// inside a scroll view).
struct ListScroll<Content: View>: View {
    var axes: Axis.Set = .vertical
    var indicators = true
    @ViewBuilder let content: Content

    init(_ axes: Axis.Set = .vertical, indicators: Bool = true, @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.indicators = indicators
        self.content = content()
    }

    var body: some View {
        if ShotMode.active {
            // minWidth and minHeight 0: a list longer than its room is cut off, not let out past it (which pushed
            // what is beside it off the window).
            content.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
        } else {
            ScrollView(axes, showsIndicators: indicators) { content }
        }
    }
}
