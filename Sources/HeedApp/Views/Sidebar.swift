import HeedCore
import SwiftUI

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    var width: CGFloat = 330

    var body: some View {
        let list = model.list
        VStack(spacing: 0) {
            HStack {
                SectionHeader(title: "Sessions")
                Spacer()
                CollapseButton(systemImage: "sidebar.left", key: model.keyText(for: "sidebar.toggle")) {
                    model.toggleSidebar()
                }
                FilterPill(view: .sessions)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            if model.sessions.isEmpty {
                // Centred where the sessions would be, rather than under an empty list.
                EmptyState(
                    title: "No sessions yet",
                    detail: "A session is one task: a prompt, a worktree, an agent and its PRs. A chat is an agent "
                        + "with no repo.",
                    actions: [.init("start work from a prompt", "work.start"), .init("new chat", "chat.new")],
                    pointer: .init("Take the tour", "tutor", arguments: ["tour"]),
                    pointerText: "New to heed?"
                )
            } else {
                // The empty state offers both already, larger; with sessions, a quiet row under the header.
                starts
                sessionList(list)
            }
            Theme.line.frame(height: 1)
            HStack {
                Text("\(model.repos.count) repos · \(model.worktreeCount) worktrees").foregroundStyle(Theme.fg2)
                Spacer()
                KeyCap(text: model.keyText(for: "view.browse"))
            }
            .font(Theme.ui(12))
            .padding(.horizontal, 16)
            .frame(height: 40)
        }
        .frame(width: width)
        .background(Theme.bg2)
        .overlay(alignment: .trailing) { Theme.line.frame(width: 1) }
    }

    /// `o new session  gc new chat`: key hints, so a click runs what the key runs and the caps follow your keymap.
    /// Narrower than both labels, the short ones (`session`, `chat`), then the keys alone.
    private var starts: some View {
        // The View menu at the row's end (the header has no room for it beside the filter); the starts fit in what
        // is left.
        HStack(spacing: 8) {
            ViewThatFits(in: .horizontal) {
                startRow { $0.label }
                startRow { $0.short }
                startRow { _ in "" }
            }
            Spacer(minLength: 0)
            viewMenu
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func startRow(_ label: @escaping (SidebarStarts.Start) -> String) -> some View {
        HStack(spacing: 16) {
            ForEach(SidebarStarts.all, id: \.command) { start in
                KeyHint(start.command, label: label(start))
            }
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    /// The header's dropdown: what groups the sessions, their order, one or two lines a row. Each is a command too
    /// (`zG`, `T`, `zR`), so the keys and the menu do the same thing.
    private var viewMenu: some View {
        let view = model.sessionsView
        return DropdownMenu(view.label, size: .small) {
            Section("Group") {
                ForEach(SessionsView.Grouping.allCases, id: \.self) { grouping in
                    Button { run("sessions.group", grouping.rawValue) } label: {
                        Label(grouping.title, systemImage: view.grouping == grouping ? "checkmark" : "")
                    }
                }
            }
            Section("Sort") {
                ForEach(SessionsView.Sort.allCases, id: \.self) { sort in
                    Button { run("sessions.sort", sort.rawValue) } label: {
                        Label(sort.title, systemImage: view.sort == sort ? "checkmark" : "")
                    }
                }
            }
            Section("Rows") {
                ForEach(SessionsView.Rows.allCases, id: \.self) { rows in
                    Button { run("sessions.rows", rows.rawValue) } label: {
                        Label(rows.title, systemImage: view.rows == rows ? "checkmark" : "")
                    }
                }
            }
        }
    }

    private func run(_ name: String, _ argument: String) {
        model.perform(CommandInvocation(name: name, arguments: [argument]))
    }

    private func sessionList(_ list: SessionList) -> some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ListScroll {
                    ListStack(alignment: .leading, spacing: 0) {
                        // Needs you's asks that are not sessions: a goal's, a swarm's.
                        let asks = model.needsYouAsks
                        if !asks.isEmpty { AskRows(asks: asks) }
                        ForEach(list.sections, id: \.id) { section in
                            VStack(alignment: .leading, spacing: 0) {
                                groupHeader(section, pins: list.pins.count)
                                ForEach(section.sessions) { session in
                                    let index = list.index(of: session.id) ?? 0
                                    let group = list.groups[session.id] ?? .working
                                    SessionRow(
                                        session: session,
                                        number: list.lineNumber(of: index, cursor: model.cursor),
                                        isCursor: index == model.cursor,
                                        pinNumber: list.pinIndex(of: session.id).map { $0 + 1 },
                                        hint: model.hintLabel(for: .session(session.id)),
                                        pilot: model.pilotStatus(of: session),
                                        readyToMerge: session.trackedPRs.contains(where: model.readyToMerge),
                                        group: group,
                                        label: section.header == .canClose
                                            ? model.closeReadiness(of: session)?.reason
                                            : Self.showsLabel(group, model.sessionPilot(session))
                                            ? model.watchLabel(of: session) : nil,
                                        labelTint: section.header == .canClose ? Theme.done : nil,
                                        hostColor: session.host.flatMap { model.config.hosts[$0]?.color },
                                        hostLink: session.host.map { model.hostStatus($0) },
                                        subagents: model.liveSubagents(of: session).count,
                                        agentless: model.resumeOffer(for: session) != nil,
                                        pending: model.pendingChanges(of: session),
                                        goal: model.goals.bySession[session.id]?.title,
                                        showsTitle: model.sidebarShowsTitles,
                                        rows: list.view.rows,
                                        // Grouped by something else, a parked session stays in its group, quietly.
                                        quiet: group == .parked && section.group != .parked,
                                        hidesAgent: session.agent == model.settings.defaultAgent,
                                        // Under its repo's header, a one-repo session need not say it again.
                                        hidesRepo: list.view.grouping == .repo && session.involvedRepos.count == 1,
                                        kind: model.kind(of: session)
                                    )
                                    .axID("session-row-\(index + 1)")
                                    .contentShape(Rectangle())
                                    .onTapGesture { model.clickSession(session.id) }
                                    .simultaneousGesture(TapGesture(count: 2).onEnded {
                                        model.clickSession(session.id, insert: true)
                                    })
                                    .rightClickMenu { model.rightClickSession(session.id) } _: {
                                        model.sessionMenu(session.id)
                                    }
                                    .id(session.id)
                                    // A get it green / get it merged run working for it, under it in any group.
                                    if let run = model.workingRun(for: session) {
                                        RunChildRow(run: run, lastLine: model.lastLine(of: run))
                                            .contentShape(Rectangle())
                                            .tap { model.open(run: run) }
                                            .help("Go to the run's tab")
                                    } else if let helper = model.sessionHelper(for: session) {
                                        // A helper on its PR: no tab of its own; a click watches it under the panes.
                                        HelperChildRow(helper: helper)
                                            .clickRuns(CommandInvocation(
                                                name: "helper.watch", target: .session(session.id)
                                            ))
                                    }
                                }
                            }
                            // The tutor lights this group when it is about what needs you.
                            .shotRegion(section.group == .needsYou ? .needsYou : nil)
                        }
                    }
                }
                .onChange(of: model.cursor) {
                    if let id = model.currentSession?.id { proxy.scrollTo(id) }
                }
                .onChange(of: model.askFocus) {
                    if let id = model.askFocus { proxy.scrollTo("ask:\(id)") }
                }
            }

            Spacer(minLength: 0)
        }
    }

    /// Heed's label: in Watching and Stalled instead of the agent's line; on a pinned session whenever heed acts on
    /// its PRs or one is stalled, under the agent's line (a pinned session never moves, so yours or not does not
    /// matter there).
    static func showsLabel(_ group: SessionGroup, _ pilot: SessionPilot) -> Bool {
        switch group {
        case .watching, .stalled: true
        case .pinned:
            if case .stalled = pilot.status { true } else { pilot.acting }
        case .needsYou, .working, .chats, .parked: false
        }
    }

    /// Needs you in amber, Stalled in red, Watching in heed's working blue; the rest quiet.
    static func tint(_ group: SessionGroup) -> Color {
        switch group {
        case .needsYou: Theme.block
        case .stalled: Theme.err
        case .watching: Theme.busy
        case .pinned, .working, .chats, .parked: Theme.fg3
        }
    }

    @ViewBuilder
    private func groupHeader(_ section: SessionList.Section, pins: Int) -> some View {
        Group {
            switch section.header {
            case let .status(group):
                HStack(spacing: 6) {
                    if group == .pinned {
                        Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(Theme.fg3)
                    }
                    let count = group == .pinned ? "\(pins)/\(SessionGroup.maxPins)" : "\(section.sessions.count)"
                    SectionHeader(title: "\(group.rawValue) · \(count)", tint: Self.tint(group))
                    if group == .chats {
                        Text("no repo, no worktree").font(Theme.ui(11)).foregroundStyle(Theme.fg3).lineLimit(1)
                    }
                    Spacer()
                    if group == .pinned { KeyCap(text: "'") }
                }
            case let .repo(repo):
                HStack(spacing: 6) {
                    OrgTile(org: repo.org, color: repo.color, size: 12)
                    Text(repo.name).font(Theme.mono(11.5, weight: .semibold)).foregroundStyle(repo.color.foreground)
                        .lineLimit(1)
                    Text("· \(section.sessions.count)").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                    Spacer()
                }
            case let .campaign(campaign):
                HStack(spacing: 6) {
                    Text(campaign.title).font(Theme.ui(12, weight: .semibold)).foregroundStyle(Theme.fg2)
                        .lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 4)
                    if let stage = campaign.stage {
                        Text(stage.rawValue).font(Theme.mono(10.5)).foregroundStyle(Self.tint(stage))
                    }
                    Text("· \(section.sessions.count)").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                }
            case .unplaced:
                HStack {
                    SectionHeader(title: "Unplaced · \(section.sessions.count)")
                    Spacer()
                }
            case .all:
                EmptyView()
            case .canClose:
                HStack(spacing: 6) {
                    SectionHeader(title: "Can close · \(section.sessions.count)", tint: Theme.done)
                    Text("nothing left open").font(Theme.ui(11)).foregroundStyle(Theme.fg3).lineLimit(1)
                    Spacer()
                    KeyHint("sessions.close.ready", label: "close all")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    /// A campaign's stage: building in heed's blue, landing amber, done green, stalled red, exploring quiet.
    static func tint(_ stage: MindNode.Stage) -> Color {
        switch stage {
        case .building: Theme.busy
        case .landing: Theme.block
        case .done: Theme.done
        case .stalled: Theme.err
        case .exploring: Theme.fg3
        }
    }
}

struct SessionRow: View {
    @Environment(AppModel.self) private var model
    let session: Session
    let number: Int
    let isCursor: Bool
    let pinNumber: Int?
    let hint: String?
    /// The most urgent pilot state among the session's PRs.
    var pilot: PilotStatus?
    /// One of its PRs meets every merge requirement while get it merged is off for it.
    var readyToMerge = false
    /// The group it is shown in: in Watching the row is one line plus heed's label, unless the cursor is on it.
    var group: SessionGroup = .working
    /// What heed is doing about its PRs ("getting it merged · waiting for checks"), shown instead of the agent's line.
    var label: String?
    /// The label's colour when it is not heed's (Can close says why in green).
    var labelTint: Color?
    /// For a session on a host: its colour (`[hosts.x] color`) and how the link stands.
    var hostColor: String?
    var hostLink: HostStatus?
    /// Subagents its agent has running, appended to the agent's line.
    var subagents = 0
    /// Its agent is not running but can be resumed (`ResumeBanner`): the agent's line says so.
    var agentless = false
    /// Commits ahead and files changed over its worktrees: the `↑N` and `~N` chips.
    var pending = PendingChanges()
    /// The title of the goal it is on.
    var goal: String?
    /// Lead with the session's title instead of its worktree name.
    var showsTitle = false
    /// One line a row: only the cursor's row shows more.
    var rows: SessionsView.Rows = .two
    /// A parked session in another grouping: one line, dimmed.
    var quiet = false
    /// Its agent is the default one: the agent's line leaves the name out.
    var hidesAgent = false
    /// Its group's header names its only repo already.
    var hidesRepo = false
    /// What the work is, and how big it got (from `pending`), after its repo.
    var kind: WorkKind?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            // The selected row's number is a filled cap, like a key: the one mark that survives a glance.
            Text("\(number)")
                .font(Theme.mono(11, weight: isCursor ? .bold : .regular))
                .foregroundStyle(isCursor ? Theme.ink : Theme.fg3)
                .padding(.horizontal, 4)
                .background(RoundedRectangle(cornerRadius: 4).fill(isCursor ? Theme.inverse : .clear))
                .frame(width: 22, alignment: .trailing)
                .padding(.top, 1)
            // Unheard: the state is the last one heed heard, so it draws as a guess.
            StateGlyph(
                state: session.state.state, guessed: session.state.source == .guessed || session.unheard != nil
            )
            .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                // The title has its line to itself, so it reads; what the session holds goes on the line under it.
                HStack(spacing: 6) {
                    if session.isChat { ChatGlyph() }
                    // One line a row keeps the repo as its org's mark.
                    if folded, !hidesRepo, let repo = session.involvedRepos.first {
                        OrgTile(org: repo.org, color: repo.color, size: 12).help(repo.slug)
                    }
                    // A title reads from its start; a worktree name keeps both ends (`fix-…-redirects`).
                    // A name heed just gave it shows in heed's blue until the cursor has been on it.
                    Text(showsTitle ? session.title : session.worktreeName)
                        .font(Theme.ui(13, weight: .medium))
                        .foregroundStyle(showsTitle && !session.titleSeen ? Theme.busy : Theme.fg)
                        .lineLimit(1)
                        .truncationMode(showsTitle ? .tail : .middle)
                        .layoutPriority(1)
                        .help(showsTitle ?
                            (session.titleSeen ? session.worktreeName : "heed named it from what it is doing")
                            : session.title)
                    Spacer(minLength: 0)
                }
                if !folded {
                    // Where it works, its host and how long you have been away; the repo's name gets the room first.
                    HStack(spacing: 6) {
                        place.layoutPriority(1)
                        if let kind { WorkKindBadge(kind: kind) }
                        if let size = WorkSize.of(lines: pending.lines, files: pending.files) { SizeBars(size: size) }
                        // The personas who may look at its work, faint: nothing else while the agent works.
                        let panel = model.panelAvatars(for: session)
                        if !panel.isEmpty { PersonaStack(personas: panel, size: 14, faint: true) }
                        Spacer(minLength: 4)
                        if let host = session.host { HostChip(location: .host(host), color: hostColor) }
                        idleAge
                        if let pinNumber { KeyCap(text: model.keyText(for: "pin.jump \(pinNumber)")) }
                    }
                    // On the cursor's row, every repo it touches.
                    if isCursor, session.chat == nil, session.involvedRepos.count > 1 {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(session.involvedRepos.dropFirst(), id: \.self) { RepoChip(repo: $0) }
                        }
                    }
                    if let goal, !compact {
                        if isCursor {
                            GoalChip(session: session.id, title: goal).shotRegion(.sessionGoal)
                        } else {
                            GoalChip(session: session.id, title: goal)
                        }
                    }
                }
                // A pinned session keeps its agent's line, with heed's under it.
                if !folded, !compact, label == nil || group == .pinned {
                    // Working: the spinner says it, so just the agent, its model and how full its context is; the
                    // command it runs changes with every hook and would make the list jump. Always one line,
                    // whatever the state says. How long you have been away sits at its end.
                    // The agent's line gives way to the marks at its end.
                    HStack(spacing: 6) {
                        (session.unheard != nil ? unheardLine
                            : agentless ? Text("agent not running · resume") : agentLine)
                            .font(Theme.ui(11.5))
                            .foregroundStyle(Theme.fg3)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        marks
                    }
                }
                if let label, !folded {
                    HStack(spacing: 6) {
                        Text(label)
                            .font(Theme.ui(11.5))
                            .foregroundStyle(labelTint ?? (isStalled ? Theme.err : Theme.busy))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        // Under a pinned session's agent line, the marks are there already.
                        if group != .pinned {
                            Spacer(minLength: 4)
                            marks
                        }
                    }
                    if isStalled, !compact {
                        HStack(spacing: 6) {
                            KeyCap(text: model.keyText(for: "pilot.retry"))
                            Text("another round").foregroundStyle(Theme.fg3)
                        }
                        .font(Theme.ui(11.5))
                    }
                }
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .padding(.vertical, compact ? 6 : 9)
        // Watching asks to be left be: a little quieter than what is yours; a parked one among live work more so.
        .opacity(quiet && !isCursor ? 0.6 : compact ? 0.8 : 1)
        .rowHover(selected: isCursor)
        // A session on a host gets a rail in the host's colour: dashed while the link is down, dimmed when offline.
        .overlay(alignment: .leading) {
            if let host = session.host {
                let palette = HostPalette.color(for: host, configured: hostColor)
                if hostLink?.isConnected == false {
                    Rectangle().stroke(palette.swatch, style: StrokeStyle(lineWidth: 3, dash: [4, 4]))
                        .frame(width: 1.5).padding(.vertical, 4).opacity(0.7)
                } else {
                    palette.swatch.frame(width: 3).padding(.vertical, 4)
                }
            } else if session.isChat {
                // A chat's rail is neutral: it belongs to no repo.
                Theme.fg3.opacity(0.5).frame(width: 3).padding(.vertical, 4)
            }
        }
        .opacity(isOffline ? 0.55 : 1)
        .overlay(alignment: .topLeading) {
            if let hint { HintBadge(label: hint).padding(.leading, 8).padding(.top, 8) }
        }
        .shotRegion(.sessionRow, item: session.id)
    }

    /// `claude · model-a · ctx 38% · 2 subagents`, the percentage amber once the context is 80% full. The default
    /// agent's name is left out: it says nothing on every row.
    private var agentLine: Text {
        let line = AgentUsage.line(
            agent: hidesAgent ? "" : session.agent, working: session.state.state == .working,
            activity: session.activity, usage: session.usage, subagents: subagents
        )
        var parts: [Text] = []
        let lead = line.lead.hasPrefix(" · ") ? String(line.lead.dropFirst(3)) : line.lead
        if !lead.isEmpty { parts.append(Text(lead)) }
        if let context = line.context {
            parts.append(Text(context).foregroundStyle(line.contextIsHigh ? Theme.block : Theme.fg3))
        }
        if let count = line.subagents { parts.append(Text(count)) }
        if let activity = line.activity, !activity.isEmpty { parts.append(Text(activity)) }
        guard var text = parts.first else { return Text(session.agent) }
        for part in parts.dropFirst() {
            text = Text("\(text) · \(part)")
        }
        return text
    }

    /// Its agent pane sends what heed can't take: the line says so, short enough to stay whole beside the marks, and
    /// the key that restarts it (the strip over its panes says the rest).
    private var unheardLine: Text {
        Text("can't hear it · \(model.keyText(for: "session.reconnect", asIn: "sessions"))")
    }

    /// How long since you touched it: nothing under 15 minutes, then quiet grey, amber past an hour, rust past a day.
    private var idleAge: some View {
        // Redrawn every minute; the clock is heed's, so screenshots pin it.
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            if let text = SessionsView.idleText(since: session.touched, now: Clock.now) {
                let warmth = SessionsView.idleWarmth(since: session.touched, now: Clock.now)
                Text(text)
                    .font(Theme.mono(10.5))
                    .foregroundStyle(warmth == 0 ? Theme.fg3 : warmth == 1 ? Theme.block.opacity(0.7) : Theme.err
                        .opacity(0.7))
                    .fixedSize()
                    .help("You last touched it \(text) ago")
            }
        }
    }

    /// Where it works: its first repo (with `+N` for the others, unless the cursor is on it), or a chat's folder.
    @ViewBuilder private var place: some View {
        if let chat = session.chat {
            ChatFolderChip(chat: chat)
        } else if let repo = session.involvedRepos.first, !hidesRepo {
            HStack(spacing: 5) {
                RepoChip(repo: repo)
                if session.involvedRepos.count > 1, !isCursor {
                    Text("+\(session.involvedRepos.count - 1)").font(Theme.mono(10.5))
                        .foregroundStyle(Theme.fg3).fixedSize()
                        .help(session.involvedRepos.dropFirst().map(\.name).joined(separator: ", "))
                }
            }
        }
    }

    /// One line: the title line alone, unless the cursor is on it.
    private var folded: Bool { (rows == .one || quiet) && !isCursor }

    /// What the session holds, at the end of its agent's (or heed's) line: commits and files not yet in, a PR ready
    /// to merge or heed's mark, its PRs. Never beside the title: the title has its line to itself. A folded row shows
    /// none of them until the cursor is on it.
    private var marks: some View {
        HStack(spacing: 6) {
            PendingChips(pending: pending, hasPR: !session.trackedPRs.isEmpty)
            if readyToMerge {
                Text("✓ ready").font(Theme.mono(10.5)).foregroundStyle(Theme.done).fixedSize()
                    .help(
                        "A PR of this session is ready to merge, and get it merged is off: "
                            + "\(model.keyText(for: "pilot.merge.now")) merges it"
                    )
            } else if let pilot, pilot != .unwatched {
                PilotMark(status: pilot, compact: true)
            }
            if !session.trackedPRs.isEmpty {
                Text("\(session.trackedPRs.count) PR")
                    .font(Theme.mono(10.5))
                    .foregroundStyle(Theme.fg2)
                    .padding(.horizontal, 6)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Theme.chip))
                    .fixedSize()
            }
        }
        .fixedSize()
    }

    private var isOffline: Bool { if case .offline = hostLink { true } else { false } }
    private var isStalled: Bool { if case .stalled = pilot { true } else { false } }
    /// One line plus heed's label: Watching, unless the cursor is on it.
    private var compact: Bool { group == .watching && !isCursor }
}

/// The goal a session is on, as a chip on its row; a click goes to the goal, as `'g` does.
struct GoalChip: View {
    let session: String
    let title: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "scope").font(.system(size: 9, weight: .semibold))
            Text(title).lineLimit(1).truncationMode(.tail)
        }
        .font(Theme.mono(10.5))
        .foregroundStyle(Theme.fg2)
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(RoundedRectangle(cornerRadius: 4).fill(Theme.chip))
        .fixedSize(horizontal: false, vertical: true)
        .clickRuns(CommandInvocation(name: "goal.jump", target: .session(session)))
    }
}

/// `↑3 ~2` on a session's row: commits not pushed (amber) and files not committed, each only when there are any.
/// Commits with no PR to carry them say so on hover.
struct PendingChips: View {
    let pending: PendingChanges
    let hasPR: Bool

    var body: some View {
        if pending.ahead > 0 {
            chip("↑\(pending.ahead)", Theme.block)
                .help(hasPR
                    ? "\(pending.ahead) commit\(pending.ahead == 1 ? "" : "s") not pushed"
                    : "\(pending.ahead) commit\(pending.ahead == 1 ? "" : "s"), no PR yet")
        }
        if pending.dirty > 0 {
            chip("~\(pending.dirty)", Theme.fg2)
                .help("\(pending.dirty) file\(pending.dirty == 1 ? "" : "s") not committed")
        }
    }

    private func chip(_ text: String, _ tint: Color) -> some View {
        Text(text)
            .font(Theme.mono(10.5))
            .foregroundStyle(tint)
            .padding(.horizontal, 5)
            .background(RoundedRectangle(cornerRadius: 4).fill(tint.opacity(0.14)))
            .fixedSize()
    }
}

/// A run working for a session, under its row: `↳`, the goal and PR in heed's blue, how long, then who runs it and
/// the last line of its screen.
struct RunChildRow: View {
    let run: PilotRun
    let lastLine: String?

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Text("↳").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
            StateGlyph(state: .working, size: 10).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: "\(run.goal.rawValue) #\(run.ref.number)")
                        .font(Theme.ui(12, weight: .medium))
                        .foregroundStyle(Theme.busy)
                    Spacer(minLength: 4)
                    TimelineView(.periodic(from: run.startedAt, by: 30)) { _ in
                        Text(RunRow.duration(run)).font(Theme.mono(10.5)).foregroundStyle(Theme.fg3)
                    }
                }
                Text(verbatim: ([run.model.map { "\(run.agent) \($0)" } ?? run.agent] + [lastLine].compactMap(\.self))
                    .joined(separator: " · "))
                    .font(Theme.ui(11))
                    .foregroundStyle(Theme.fg3)
                    .truncationMode(.tail)
            }
        }
        .lineLimit(1)
        .padding(.leading, 40)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .background(Theme.busy.opacity(0.05))
        .overlay(alignment: .leading) {
            Theme.busy.opacity(0.5).frame(width: 2).padding(.vertical, 2).padding(.leading, 32)
        }
    }
}

/// A helper working on one of a session's PRs, under the session: what it is and what it does now.
struct HelperChildRow: View {
    let helper: HelperRun

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Text("↳").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
            StateGlyph(
                state: helper.phase.awaitsCloseOut ? .done : helper.permission != nil ? .asking : .working,
                size: 10
            )
            .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: "helper " + helper.headline.prefix(1).lowercased() + helper.headline.dropFirst())
                        .font(Theme.ui(12, weight: .medium))
                        .foregroundStyle(Theme.busy)
                    Spacer(minLength: 4)
                    Text(Elapsed.text((helper.endedAt ?? Clock.now).timeIntervalSince(helper.startedAt)))
                        .font(Theme.mono(10.5)).foregroundStyle(Theme.fg3)
                }
                Text(verbatim: ([helper.adapter] + [helper.now].compactMap(\.self)).joined(separator: " · "))
                    .font(Theme.ui(11))
                    .foregroundStyle(Theme.fg3)
                    .truncationMode(.tail)
            }
        }
        .lineLimit(1)
        .padding(.leading, 40)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .background(Theme.busy.opacity(0.05))
        .overlay(alignment: .leading) {
            Theme.busy.opacity(0.5).frame(width: 2).padding(.vertical, 2).padding(.leading, 32)
        }
    }
}

/// HINT mode's letter badge.
struct HintBadge: View {
    let label: String

    var body: some View {
        Text(label)
            .font(Theme.mono(11, weight: .bold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 4).fill(Theme.modeColor(.hint)))
            .shadow(color: .black.opacity(0.4), radius: 3)
    }
}

/// The collapsed sidebar: one row per session with its number, state and pin, so moving and jumping still work.
struct SessionRail: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let list = model.list
        VStack(spacing: 0) {
            CollapseButton(systemImage: "sidebar.left", key: model.keyText(for: "sidebar.toggle")) {
                model.toggleSidebar()
            }
            .padding(.vertical, 12)
            ListScroll {
                VStack(spacing: 2) {
                    ForEach(Array(list.ordered.enumerated()), id: \.element.id) { index, session in
                        let isCursor = index == model.cursor
                        VStack(spacing: 4) {
                            Text("\(list.lineNumber(of: index, cursor: model.cursor))")
                                .font(Theme.mono(10, weight: isCursor ? .bold : .regular))
                                .foregroundStyle(isCursor ? Theme.ink : Theme.fg3)
                                .padding(.horizontal, 4)
                                .background(RoundedRectangle(cornerRadius: 4).fill(isCursor ? Theme.inverse : .clear))
                            StateGlyph(state: session.state.state, guessed: session.state.source == .guessed)
                            if let pin = list.pinIndex(of: session.id) {
                                Text("'\(pin + 1)").font(Theme.mono(9)).foregroundStyle(Theme.fg3)
                            }
                        }
                        .frame(width: 44)
                        .padding(.vertical, 8)
                        .rowHover(selected: isCursor)
                        .overlay(alignment: .topLeading) {
                            if let hint = model.hintLabel(for: .session(session.id)) { HintBadge(label: hint) }
                        }
                        .help(session.title)
                        .contentShape(Rectangle())
                        .onTapGesture { model.clickSession(session.id) }
                        .simultaneousGesture(TapGesture(count: 2).onEnded {
                            model.clickSession(session.id, insert: true)
                        })
                        .rightClickMenu { model.rightClickSession(session.id) } _: { model.sessionMenu(session.id) }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: 48)
        .background(Theme.bg2)
        .overlay(alignment: .trailing) { Theme.line.frame(width: 1) }
    }
}

/// A small chevron button that collapses or expands a pane, with its key in the tooltip.
struct CollapseButton: View {
    let systemImage: String
    let key: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12))
                .foregroundStyle(Theme.fg3)
                .frame(width: 22, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(HoverButtonStyle())
        .help("collapse / expand (\(key))")
    }
}
