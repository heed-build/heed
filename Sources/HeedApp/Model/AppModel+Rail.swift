import AppKit
import Foundation
import HeedCore

/// What the right rail has open over the window: one of the Summary's pills or the Ports popover (small, beside the
/// rail), or a modal: the timeline, or the Pull requests and Issues popout (ZOOM).
enum RailPopover: Equatable {
    case pill(RailPillKind)
    case ports
    /// A session row's PR and repos popovers (AppModel+Glance), for the session whose row opened it.
    case glancePulls(String)
    case glanceRepos(String)
    /// The Group, Sort or View choices under the sessions filter.
    case sessionsMenu(SessionsView.Control)
    /// The Filter menu in the Sessions rail's bar.
    case sessionsFilter
}

enum RailModal: Equatable {
    case timeline, popout
}

/// The timeline's picks: the event on the spine, the version it shows (nil: follow the event), the tab.
struct RailTimelineState: Equatable {
    enum Tab: String, CaseIterable { case summary = "Summary", commits = "Commits", prs = "PRs" }
    var event = 0
    var version: Int?
    var tab = Tab.summary
    var commits: [CommitSummary] = []
}

/// The popout's picks: the tab, the state chip, the filter and the row under the cursor.
struct RailPopoutState {
    var tab = RailLists.Tab.pulls
    var chip = RailLists.Chip.all
    var filter = EditableText()
    var typing = false
    var cursor = 0
}

extension AppModel {
    /// The pointer entered or left the Summary card or its flyout: open after it rests, close after it has left both.
    func summaryHover(_ source: HoverIntent.Source, hot: Bool) {
        summaryIntent.set(source, hot: hot)
        summaryIntentTask?.cancel()
        guard let delay = summaryIntent.delay(open: summaryFlyout) else { return }
        summaryIntentTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            summaryFlyout = summaryIntent.wantsOpen
        }
    }

    /// The flyout shows only while nothing else of the rail is open and no key is mid-way.
    var summaryFlyoutShown: Bool { summaryFlyout && railPopover == nil && railModal == nil && mode == .normal }
}

/// The right rail's popovers and popouts (design boards rail-compact, rail-affects, rail-timeline, pulls-popout,
/// issues-popout and rail-ports).
extension AppModel {
    // MARK: Scope

    /// The scope the keys have while something of the rail is open.
    var railScope: String? {
        switch railModal {
        case .timeline: return "railtimeline"
        case .popout: return "railpopout"
        case nil: break
        }
        switch railPopover {
        case .pill: return "railpill"
        case .ports: return "railports"
        case .glancePulls: return "glancepulls"
        case .glanceRepos: return "glancerepos"
        case .sessionsMenu, .sessionsFilter: return "sessionsmenu"
        case nil: return nil
        }
    }

    /// Closes the topmost thing of the rail; false when none was open.
    @discardableResult
    func closeRail() -> Bool {
        if railPopout.typing {
            railPopout.typing = false
            return true
        }
        if glance.typing {
            glance.typing = false
            return true
        }
        if railModal != nil {
            railModal = nil
            return true
        }
        if railPopover != nil {
            railPopover = nil
            return true
        }
        return false
    }

    // MARK: Summary

    /// The compact Summary of `session`: the panel as the version picked shows it, cut into a lead and its pills.
    func railSummary(of session: Session) -> RailSummary {
        let panel = SummaryPanel.of(
            session: session, entry: ledger.entries[session.id], versions: ledger.versionList(of: session.id),
            shown: ledger.inspectorShown[session.id]
        )
        return RailSummary.of(panel: panel, repos: session.repos)
    }

    func performRail(_ command: CommandInvocation) {
        switch command.name {
        case "rail.pill": togglePill(named: command.arguments.first)
        case "rail.pill.prev": stepPill(by: -1)
        case "rail.ports": togglePorts()
        case "rail.port.down": movePort(by: 1)
        case "rail.port.up": movePort(by: -1)
        case "rail.port.open": openPort()
        case "rail.port.copy": copyPort()
        case "rail.timeline": toggleTimeline()
        case "timeline.older": stepTimelineVersion(by: -1)
        case "timeline.newer": stepTimelineVersion(by: 1)
        case "timeline.down": stepTimelineEvent(by: 1)
        case "timeline.up": stepTimelineEvent(by: -1)
        case "timeline.tab": cycleTimelineTab()
        case "timeline.copy": copyTimeline()
        case "rail.pulls": togglePopout(.pulls)
        case "rail.issues": togglePopout(.issues)
        case "popout.down": movePopout(by: 1)
        case "popout.up": movePopout(by: -1)
        case "popout.open": openPopoutRow()
        case "popout.tab": switchPopoutTab()
        case "popout.chip": railPopout.chip = railPopout.chip.next(in: railPopout.tab)
        case "popout.filter": railPopout.typing = true
        default: break
        }
    }

    private var railSession: Session? {
        guard view == .sessions, let session = currentSession, !session.isChat else { return nil }
        return session
    }

    private func togglePill(named name: String?) {
        guard let session = railSession else { return say("no session here") }
        let summary = railSummary(of: session)
        let wanted = name.flatMap(RailPillKind.init(rawValue:))
        if let wanted, case .pill(wanted)? = railPopover {
            railPopover = nil
            return
        }
        let target = wanted.flatMap { summary.has($0) ? $0 : nil }
        let current: RailPillKind? = if case let .pill(kind)? = railPopover { kind } else { nil }
        guard let next = target ?? summary.next(after: current) else { return say("nothing to open under the summary") }
        railModal = nil
        railPopover = .pill(next)
    }

    private func stepPill(by delta: Int) {
        guard let session = railSession, case let .pill(kind)? = railPopover else { return }
        let shown = railSummary(of: session).pills.map(\.kind)
        guard let index = shown.firstIndex(of: kind), !shown.isEmpty else { return }
        railPopover = .pill(shown[(index + delta + shown.count) % shown.count])
    }

    // MARK: Ports

    /// The ports of the session shown, as the model last published them.
    var railPorts: [PortEntry] { railSession.map { ports.ports(for: $0.id) } ?? [] }

    /// Tells the ports model which session is on screen: the one the rail shows, while its dock is drawn.
    func railDockShown(_ session: Session?) {
        guard !isFixture else { return }
        guard let session, session.host == nil, !session.isChat else { return ports.setVisible([]) }
        ports.setVisible([session.id])
    }

    /// What the panes of `session` show now, for the addresses a terminal printed. Read on each poll.
    func terminalText(of sessionID: String) -> String? {
        guard let layout = layouts[sessionID] else { return nil }
        let texts = layout.tabs.flatMap { $0.tree.panes.map(\.id) }
            .compactMap { TerminalSurfaces.shared.visibleText(paneID: $0) }
        return texts.isEmpty ? nil : texts.joined(separator: "\n")
    }

    private func togglePorts() {
        if railPopover == .ports {
            railPopover = nil
            return
        }
        guard !railPorts.isEmpty else { return say("no ports listening under this session's panes") }
        portCursor = 0
        railModal = nil
        railPopover = .ports
    }

    private func movePort(by delta: Int) {
        let count = railPorts.count
        guard count > 0 else { return }
        portCursor = min(max(portCursor + delta, 0), count - 1)
    }

    private var cursorPort: PortEntry? {
        let all = railPorts
        return all.indices.contains(portCursor) ? all[portCursor] : nil
    }

    /// Open on a chip or a row of the popover: the default browser.
    func open(port: PortEntry) {
        guard PortChips.opens(port), let url = port.url else { return say("nothing speaks HTTP on :\(port.port)") }
        guard !isFixture else { return say("fixture: would open \(url.absoluteString)") }
        NSWorkspace.shared.open(url)
    }

    func copy(port: PortEntry) {
        guard !isFixture else { return say("fixture: would copy \(PortChips.address(port))") }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(PortChips.address(port), forType: .string)
        say("copied \(PortChips.address(port))")
    }

    private func openPort() { if let port = cursorPort { open(port: port) } }
    private func copyPort() { if let port = cursorPort { copy(port: port) } }

    // MARK: Timeline

    func timelineVersions(of session: Session) -> [LedgerVersion] { ledger.versionList(of: session.id) }

    func timelineEvents(of session: Session) -> [RailTimeline.Event] {
        let pulls = session.trackedPRs.compactMap { github.pull($0) }
        return RailTimeline.spine(session: session, versions: timelineVersions(of: session), pulls: pulls)
    }

    /// The version the timeline shows: the one picked with h and l, else the one the spine's event belongs to.
    func timelineShown(of session: Session) -> Int {
        let versions = timelineVersions(of: session)
        if let picked = railTimeline.version { return min(picked, max(versions.count - 1, 0)) }
        let events = timelineEvents(of: session)
        guard events.indices.contains(railTimeline.event) else { return max(versions.count - 1, 0) }
        return RailTimeline.version(for: events[railTimeline.event], in: events) ?? max(versions.count - 1, 0)
    }

    private func toggleTimeline() {
        if railModal == .timeline {
            railModal = nil
            return
        }
        guard let session = railSession else { return say("no session here") }
        railPopover = nil
        let events = timelineEvents(of: session)
        // It opens on the version the Summary shows, which is the latest unless you stepped back.
        let versions = timelineVersions(of: session)
        let shown = min(ledger.inspectorShown[session.id] ?? max(versions.count - 1, 0), max(versions.count - 1, 0))
        railTimeline = RailTimelineState(
            event: events.firstIndex { $0.version == shown } ?? max(events.count - 1, 0), version: nil, tab: .summary
        )
        railModal = .timeline
        Task { [weak self] in
            await self?.ledger.ensureVersions(session.id)
            await self?.loadTimelineCommits(session)
        }
    }

    private func loadTimelineCommits(_ session: Session) async {
        if isFixture {
            railTimeline.commits = Fixtures.diffCommits
            return
        }
        guard let worktree = worktrees.first(where: { session.owns($0) }) else { return }
        let base = repos.first { $0.repo == worktree.repo }?.defaultBranch ?? "main"
        let commits = await (try? Git.commits(at: worktree.path, base: base)) ?? []
        guard railModal == .timeline else { return }
        railTimeline.commits = commits
    }

    private func stepTimelineVersion(by delta: Int) {
        guard let session = railSession else { return }
        let count = timelineVersions(of: session).count
        guard count > 0 else { return }
        let events = timelineEvents(of: session)
        let next = RailTimeline.step(timelineShown(of: session), by: delta, count: count)
        railTimeline.version = next
        if let index = events.firstIndex(where: { $0.version == next }) { railTimeline.event = index }
    }

    private func stepTimelineEvent(by delta: Int) {
        guard let session = railSession else { return }
        let count = timelineEvents(of: session).count
        guard count > 0 else { return }
        railTimeline.event = min(max(railTimeline.event + delta, 0), count - 1)
        railTimeline.version = nil
    }

    func pickTimelineEvent(_ index: Int) {
        railTimeline.event = index
        railTimeline.version = nil
    }

    func pickTimelineTab(_ tab: RailTimelineState.Tab) { railTimeline.tab = tab }

    private func cycleTimelineTab() {
        let all = RailTimelineState.Tab.allCases
        railTimeline.tab = all[((all.firstIndex(of: railTimeline.tab) ?? 0) + 1) % all.count]
    }

    private func copyTimeline() {
        guard let session = railSession,
              let detail = RailTimeline.detail(of: timelineVersions(of: session), at: timelineShown(of: session))
        else { return say("no version to copy") }
        guard !isFixture else { return say("fixture: would copy \(detail.label)") }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(detail.text, forType: .string)
        say("copied \(detail.label)")
    }

    // MARK: Pull requests and Issues

    func popoutRows(of session: Session, tab: RailLists.Tab) -> [RailLists.Row] {
        switch tab {
        case .pulls:
            RailLists.pullRows(
                session.trackedPRs,
                pull: { self.github.pull($0) },
                checked: { self.githubNow.syncedAt(of: $0) }
            )
        case .issues:
            RailLists.issueRows(issues(of: session)) { self.issueInfo[$0] }
        }
    }

    /// The groups the popout shows now, with the chip and the filter applied.
    func popoutGroups(of session: Session) -> [RailLists.Group] {
        let rows = popoutRows(of: session, tab: railPopout.tab)
        return RailLists.groups(rows, chip: railPopout.chip, query: railPopout.filter.text, now: railNow)
    }

    /// Now, as the popout counts ages: fixed in a docs shot.
    var railNow: Date { isFixture ? Clock.now : Date() }

    private func togglePopout(_ tab: RailLists.Tab) {
        if railModal == .popout, railPopout.tab == tab {
            railModal = nil
            return
        }
        guard railSession != nil else { return say("no session here") }
        railPopover = nil
        railPopout = RailPopoutState(tab: tab)
        railModal = .popout
    }

    private func switchPopoutTab() {
        railPopout = RailPopoutState(tab: railPopout.tab.other)
    }

    func pickPopoutTab(_ tab: RailLists.Tab) { railPopout = RailPopoutState(tab: tab) }

    func pickPopoutChip(_ chip: RailLists.Chip) {
        railPopout.chip = chip
        railPopout.cursor = 0
    }

    private func movePopout(by delta: Int) {
        guard let session = railSession else { return }
        let count = popoutGroups(of: session).flatMap(\.rows).count
        railPopout.cursor = RailLists.move(railPopout.cursor, by: delta, count: count)
    }

    func openPopoutRow(at index: Int? = nil) {
        guard let session = railSession else { return }
        let rows = popoutGroups(of: session).flatMap(\.rows)
        let at = index ?? railPopout.cursor
        guard rows.indices.contains(at) else { return }
        let row = rows[at]
        if let ref = row.pull { open(.pull(ref), browser: true) } else if let ref = row.issue { open(
            .issue(ref),
            browser: true
        ) }
    }

    /// Keys typed into the popout's filter: ↩ keeps it, ⎋ clears it, as the `/` line does.
    func typeRailFilter(_ stroke: KeyStroke) {
        var input = railPopout.filter
        switch stroke {
        case .escape:
            input.set("")
            railPopout.typing = false
        case KeyStroke("CR"):
            railPopout.typing = false
        case KeyStroke("BS") where input.isEmpty:
            railPopout.typing = false
        default:
            guard !(stroke.modifiers.contains(.option) && !stroke.isNamed) else { return }
            guard input.handle(stroke) else { return }
        }
        railPopout.filter = input
        railPopout.cursor = 0
    }
}

extension AppModel {
    /// What the hidden rail's glyph strip puts a dot on, for the session on screen.
    var railNews: RailNews {
        guard let session = currentSession, !session.isChat else { return RailNews.of(
            triage: PullTriage.of([]) { _ in nil }, openIssues: 0, helperRows: 0, olderVersionShown: false
        ) }
        let links = links(of: session)
        let triage = PullTriage.of(links.compactMap { if case let .pull(ref) = $0 { ref } else { nil } }) {
            github.pull($0)
        }
        let issues = links.compactMap { if case let .issue(ref) = $0 { ref } else { nil } }
        return RailNews.of(
            triage: triage, openIssues: RailLists.issueFold(issues) { issueInfo[$0] }.open.count,
            helperRows: helperRows(for: session).count, olderVersionShown: ledger.inspectorShown[session.id] != nil
        )
    }
}
