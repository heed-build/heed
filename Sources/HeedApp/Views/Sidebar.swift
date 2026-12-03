import HeedCore
import SwiftUI

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    var width: CGFloat = 330

    var body: some View {
        let list = model.list
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Sessions").font(Theme.ui(14, weight: .semibold)).foregroundStyle(Theme.fg)
                Text("\(model.sessions.count)").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                Spacer()
                CollapseButton(systemImage: "sidebar.left", key: model.keyText(for: "sidebar.toggle")) {
                    model.toggleSidebar()
                }
                newMenu
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)
            FacetFilterBar(view: .sessions, stacked: true)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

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
                controls
                sessionList(list)
            }
            HStack {
                Text("\(model.repos.count) repos · \(model.worktreeCount) worktrees").foregroundStyle(Theme.fg3)
                Spacer()
                KeyCap(text: model.keyText(for: "view.browse"))
            }
            .font(Theme.ui(12))
            .padding(.horizontal, 16)
            .frame(height: 40)
        }
        .frame(width: width)
    }

    /// New session and new chat, from the header: a menu of what `o` and `gc` do, each with its key as bound.
    @ViewBuilder private var newMenu: some View {
        let plus = Image(systemName: "plus")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.fg2)
            .frame(width: 24, height: 22)
            .contentShape(Rectangle())
        if ShotMode.active {
            plus
        } else {
            Menu {
                ForEach(SidebarStarts.all, id: \.command) { start in
                    Button("\(start.label)  \(model.keyText(for: start.command))") {
                        model.perform(CommandInvocation(name: start.command))
                    }
                }
            } label: { plus }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help("New session or chat")
                .axID("sessions-new")
        }
    }

    /// Group and Sort, visible under the title: each opens the menu of the view's choices, which are the commands
    /// `sessions.group` (`zG`), `sessions.sort` (`T`) and `sessions.rows` (`zR`) too.
    private var controls: some View {
        let view = model.sessionsView
        return HStack(spacing: 8) {
            CalmMenuPill(label: "Group", value: view.grouping.title) { viewMenu }
            CalmMenuPill(label: "Sort", value: view.sort.short) { viewMenu }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }

    @ViewBuilder private var viewMenu: some View {
        let view = model.sessionsView
        Section("Group by (\(model.keyText(for: "sessions.group", asIn: "sessions")))") {
            ForEach(SessionsView.Grouping.allCases, id: \.self) { grouping in
                Button { run("sessions.group", grouping.rawValue) } label: {
                    Label(grouping.title, systemImage: view.grouping == grouping ? "checkmark" : "")
                }
            }
        }
        Section("Sort by (\(model.keyText(for: "sessions.sort", asIn: "sessions")))") {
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
                                if !section.collapsed {
                                    ForEach(section.sessions) { session in
                                        sessionRows(session, in: section, list: list)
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

    @ViewBuilder
    private func sessionRows(_ session: Session, in section: SessionList.Section, list: SessionList) -> some View {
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
            label: section.header != .canClose && Self.showsLabel(group, model.sessionPilot(session))
                ? model.watchLabel(of: session) : nil,
            closeReason: section.header == .canClose ? model.closeReadiness(of: session)?.reason : nil,
            hostColor: session.host.flatMap { model.config.hosts[$0]?.color },
            hostLink: session.host.map { model.hostStatus($0) },
            subagents: model.liveSubagents(of: session).count,
            agentless: model.resumeOffer(for: session) != nil,
            pending: model.pendingChanges(of: session),
            goal: model.goals.bySession[session.id]?.title,
            showsTitle: model.sidebarShowsTitles,
            rows: list.view.rows,
            // Grouped by something else, a parked session stays in its group, quietly.
            quiet: group == .parked && section.group != .parked && section.header != .canClose,
            hidesAgent: session.agent == model.settings.defaultAgent,
            // Under its repo's header, a one-repo session need not say it again.
            hidesRepo: list.view.grouping == .repo && session.involvedRepos.count == 1,
            kind: model.kind(of: session),
            helperOnIt: model.sessionHelper(for: session) != nil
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

    /// A group's header: a chevron that folds it, its name, a quiet count and a quiet note on the right.
    @ViewBuilder
    private func groupHeader(_ section: SessionList.Section, pins: Int) -> some View {
        let folded: Bool? = section.foldable ? section.collapsed : nil
        let count = "\(section.sessions.count)"
        Group {
            switch section.header {
            case let .status(group):
                CalmGroupHeader(
                    title: group.rawValue,
                    count: group == .pinned ? "\(pins) of \(SessionGroup.maxPins)" : count,
                    tone: group == .needsYou ? .warn : group == .stalled ? .bad : .plain, folded: folded,
                    lead: { EmptyView() },
                    note: group == .chats ? "no repo, no worktree" : nil,
                    trail: { if group == .pinned { KeyCap(text: "'") } }
                )
            case let .repo(repo):
                CalmGroupHeader(
                    title: repo.name, count: count, folded: folded,
                    lead: { OrgTile(org: repo.org, color: repo.color, size: 14) },
                    note: idleNote(section), trail: { EmptyView() }
                )
            case let .campaign(campaign):
                CalmGroupHeader(
                    title: campaign.title, count: count, folded: folded, lead: { EmptyView() },
                    note: campaign.stage?.rawValue, trail: { EmptyView() }
                )
            case .unplaced:
                CalmGroupHeader(title: "Unplaced", count: section.sessions.count)
            case .all:
                EmptyView()
            case .canClose:
                CalmGroupHeader(
                    title: "Can close", count: count, folded: folded, lead: { EmptyView() }, note: "nothing left open",
                    trail: { KeyHint("sessions.close.ready", label: "close all") }
                )
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
        .tap { if section.foldable { model.toggleFold(section.id) } }
        .help(section.foldable ? (section.collapsed ? "Open the group" : "Fold the group") : "")
    }

    /// Sorted by idle, a repo's header says how long its quietest session has been left alone.
    private func idleNote(_ section: SessionList.Section) -> String? {
        guard model.sessionsView.sort == .idle,
              let oldest = section.sessions.map(\.touched).min(),
              let text = SessionsView.idleText(since: oldest, now: Clock.now)
        else { return nil }
        return "idle \(text)"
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
    @Environment(\.keyVisibility) private var keyVisibility
    let session: Session
    let number: Int
    let isCursor: Bool
    let pinNumber: Int?
    let hint: String?
    /// The most urgent pilot state among the session's PRs.
    var pilot: PilotStatus?
    /// One of its PRs meets every merge requirement while get it merged is off for it.
    var readyToMerge = false
    /// The group it is shown in: in Watching the row is two lines at most, and the cursor shows the rest.
    var group: SessionGroup = .working
    /// What heed is doing about its PRs ("getting it merged · waiting for checks"), the phrase's first words.
    var label: String?
    /// Why it can close (the Can close band), in green.
    var closeReason: String?
    /// For a session on a host: its colour (`[hosts.x] color`) and how the link stands.
    var hostColor: String?
    var hostLink: HostStatus?
    /// Subagents its agent has running, appended to the agent's line.
    var subagents = 0
    /// Its agent is not running but can be resumed (`ResumeBanner`): the phrase says so.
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
    /// What the work is, and how big it got (from `pending`), on the cursor's detail line.
    var kind: WorkKind?
    /// A helper works on one of its PRs.
    var helperOnIt = false

    private var light: SessionRowText.Light {
        SessionRowText.light(state: session.state.state, unheard: session.unheard != nil)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // The relative number is a key's: it shows while keys do (HINT), as `3j` counts by it.
            if keyVisibility != .hidden {
                Text("\(number)")
                    .font(Theme.mono(11, weight: isCursor ? .bold : .regular))
                    .foregroundStyle(isCursor ? Theme.ink : Theme.fg3)
                    .padding(.horizontal, 4)
                    .background(RoundedRectangle(cornerRadius: 4).fill(isCursor ? Theme.inverse : .clear))
                    .frame(width: 22, alignment: .trailing)
                    .padding(.top, 1)
            }
            // Unheard: the state is the last one heed heard, so it draws as a guess.
            StateGlyph(
                state: session.state.state, guessed: session.state.source == .guessed || session.unheard != nil
            )
            .shadow(color: glow, radius: 4)
            .frame(width: 14)
            .padding(.top, 3)
            VStack(alignment: .leading, spacing: 4) {
                titleLine
                if !folded { phraseLine }
                if isCursor { detail }
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 10)
        .padding(.vertical, folded ? 6 : 9)
        .opacity(quiet && !isCursor ? 0.6 : 1)
        .litRow(light, selected: isCursor)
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
        .padding(.horizontal, 6)
        .shotRegion(.sessionRow, item: session.id)
    }

    /// The soft glow behind a lit row's glyph.
    private var glow: Color {
        switch light {
        case .none: .clear
        case .blocked: Theme.block.opacity(0.55)
        case .asking: Theme.ask.opacity(0.55)
        }
    }

    /// Its title, then on the right whether it is pinned and how long: you last touched it, or it has waited on you.
    private var titleLine: some View {
        HStack(spacing: 6) {
            if session.isChat { ChatGlyph() }
            // One line a row keeps the repo as its org's mark.
            if folded, !hidesRepo, let repo = session.involvedRepos.first {
                OrgTile(org: repo.org, color: repo.color, size: 12).help(repo.slug)
            }
            // A title reads from its start; a worktree name keeps both ends (`fix-…-redirects`).
            // A name heed just gave it shows in heed's blue until the cursor has been on it.
            Text(showsTitle ? session.title : session.worktreeName)
                .font(Theme.ui(13.5, weight: .regular))
                .foregroundStyle(showsTitle && !session.titleSeen ? Theme.busy : Theme.fg)
                .lineLimit(light == .none ? 1 : 2)
                .truncationMode(showsTitle ? .tail : .middle)
                .layoutPriority(1)
                .help(showsTitle ?
                    (session.titleSeen ? session.worktreeName : "heed named it from what it is doing")
                    : session.title)
            Spacer(minLength: 4)
            if session.pinned {
                Image(systemName: "pin").font(.system(size: 10)).foregroundStyle(Theme.fg3)
                    .help("Pinned")
            }
            if let pinNumber { KeyCap(text: model.keyText(for: "pin.jump \(pinNumber)")) }
            if let host = session.host { HostChip(location: .host(host), color: hostColor) }
            age
        }
    }

    /// `waiting 2 h` while it waits on you, else how long since you touched it (nothing under 15 minutes).
    @ViewBuilder private var age: some View {
        // Redrawn every minute; the clock is heed's, so screenshots pin it.
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            if let waited = SessionRowText.waited(
                state: session.state.state,
                since: session.lastActivity,
                now: Clock.now
            ) {
                Text(waited).font(Theme.ui(12)).foregroundStyle(Theme.fg3).fixedSize()
                    .help("Waiting on you since its agent last did anything")
            } else if let text = SessionsView.idleText(since: session.touched, now: Clock.now) {
                let warmth = SessionsView.idleWarmth(since: session.touched, now: Clock.now)
                Text(text)
                    .font(Theme.ui(12))
                    .foregroundStyle(warmth == 0 ? Theme.fg3 : warmth == 1 ? Theme.block.opacity(0.7) : Theme.err
                        .opacity(0.7))
                    .fixedSize()
                    .help("You last touched it \(text) ago")
            }
        }
    }

    /// Its repo's tile and name, a dot, and the one phrase: what it wants, what heed does, what it is doing.
    @ViewBuilder private var phraseLine: some View {
        let phrase = SessionRowText.phrase(.init(
            state: session.state.state, unheard: session.unheard != nil, agentless: agentless,
            activity: session.activity, reason: session.state.reason, stalledRounds: stalledRounds, heedLabel: label,
            closeReason: closeReason, readyToMerge: readyToMerge, helperOnIt: helperOnIt
        ))
        if hasPlace || phrase != nil {
            HStack(spacing: 6) {
                place
                if hasPlace, phrase != nil { Text("·").foregroundStyle(Theme.fg4) }
                if let phrase {
                    Text(phrase.text).foregroundStyle(Self.color(phrase.tone)).lineLimit(1).truncationMode(.tail)
                }
            }
            .font(Theme.ui(12))
            .foregroundStyle(Theme.fg3)
        }
    }

    private static func color(_ tone: SessionRowText.Tone) -> Color {
        switch tone {
        case .busy: Theme.busy
        case .blocked: Theme.block
        case .asking: Theme.ask
        case .bad: Theme.err
        case .done: Theme.done
        case .quiet: Theme.fg3
        }
    }

    private var stalledRounds: Int? { if case let .stalled(rounds) = pilot { rounds } else { nil } }

    /// Where it works: its first repo's tile and name, a chat's folder; the repo is left out under its own header.
    private var hasPlace: Bool { session.chat != nil || (session.involvedRepos.first != nil && !hidesRepo) }

    @ViewBuilder private var place: some View {
        if let chat = session.chat {
            ChatFolderChip(chat: chat)
        } else if let repo = session.involvedRepos.first, !hidesRepo {
            HStack(spacing: 5) {
                OrgTile(org: repo.org, color: repo.color, size: 14)
                Text(repo.name).lineLimit(1).truncationMode(.middle)
                if session.involvedRepos.count > 1, !isCursor {
                    Text("+\(session.involvedRepos.count - 1)").font(Theme.mono(10.5)).foregroundStyle(Theme.fg4)
                        .fixedSize()
                        .help(session.involvedRepos.dropFirst().map(\.name).joined(separator: ", "))
                }
            }
            .layoutPriority(1)
        }
    }

    /// The cursor's row says the rest, quietly: every repo, the kind and size of the work, the personas who may look at
    /// it, its goal, then the agent's line with what the session holds (commits not pushed, PRs, heed's mark).
    @ViewBuilder private var detail: some View {
        if session.chat == nil, session.involvedRepos.count > 1 {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(session.involvedRepos.dropFirst(), id: \.self) { RepoChip(repo: $0) }
            }
        }
        HStack(spacing: 6) {
            if let kind { WorkKindBadge(kind: kind) }
            if let size = WorkSize.of(lines: pending.lines, files: pending.files) { SizeBars(size: size) }
            // The personas who may look at its work, faint: nothing else while the agent works.
            let panel = model.panelAvatars(for: session)
            if !panel.isEmpty { PersonaStack(personas: panel, size: 14, faint: true) }
            Spacer(minLength: 0)
        }
        if let goal {
            GoalChip(session: session.id, title: goal).shotRegion(.sessionGoal)
        }
        HStack(spacing: 6) {
            (session.unheard != nil ? unheardLine : agentLine)
                .font(Theme.ui(11.5))
                .foregroundStyle(Theme.fg3)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            marks
        }
        if isStalled {
            HStack(spacing: 6) {
                KeyCap(text: model.keyText(for: "pilot.retry"))
                Text("another round").foregroundStyle(Theme.fg3)
            }
            .font(Theme.ui(11.5))
        }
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

    /// One line a row: the title line alone, unless the cursor is on it.
    private var folded: Bool { (rows == .one || quiet) && !isCursor }

    /// What the session holds, at the end of its agent's line: commits and files not yet in, a PR ready to merge or
    /// heed's mark, its PRs.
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
            .frame(minWidth: 20, minHeight: 20)
            .background(RoundedRectangle(cornerRadius: 5).fill(Theme.hint))
            .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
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
