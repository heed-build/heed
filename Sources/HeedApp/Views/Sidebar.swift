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
            .frame(height: 28)
            // The text sits a little above the card's edge, so the space under it matches the 10 pt between islands.
            .padding(.bottom, 3)
        }
        .frame(width: width)
    }

    /// New session and new chat, from the header: a menu of what `o` and `gc` do, each with its key as bound.
    @ViewBuilder private var newMenu: some View {
        // A real button, in the style of a folded group's `› N`: raised fill, a 1 pt border, the same radius and
        // height.
        let plus = Image(systemName: "plus")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.fg2)
            .frame(width: 30, height: 24)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.hairline2))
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
                .menuStyle(.button).buttonStyle(HoverButtonStyle()).menuIndicator(.hidden).fixedSize()
                .help("New session or chat")
                .axID("sessions-new")
        }
    }

    /// Group, Sort and View, one button group under the filter: each opens its choices, which are the commands
    /// `sessions.group` (`zG`), `sessions.sort` (`T`) and `sessions.rows` (`zR`) too.
    private var controls: some View { SessionsControls() }

    private func sessionList(_ list: SessionList) -> some View {
        // Select mode: the picks, read once for the whole list.
        let selecting = model.sessionSelectActive
        let picks = selecting ? Set(model.selectedSessionIDs) : []
        return VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ListScroll {
                    ListStack(alignment: .leading, spacing: 0) {
                        // TODO(goals-design): Needs you's asks that are not sessions (`model.needsYouAsks`: a goal's
                        // proposals, a swarm's question) had a block here. It is gone from the rail; `gN` and `ga`
                        // still reach them in the center (`AskDetail`). Decide where they surface.
                        ForEach(Array(list.sections.enumerated()), id: \.element.id) { index, section in
                            VStack(alignment: .leading, spacing: 0) {
                                groupHeader(section, first: index == 0)
                                if !section.collapsed {
                                    ForEach(section.sessions) { session in
                                        sessionRows(
                                            session,
                                            in: section,
                                            list: list,
                                            selecting: selecting,
                                            picks: picks
                                        )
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
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func sessionRows(
        _ session: Session, in section: SessionList.Section, list: SessionList, selecting: Bool, picks: Set<String>
    ) -> some View {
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
            agentless: model.resumeOffer(for: session) != nil,
            showsTitle: model.sidebarShowsTitles,
            rows: list.view.rows,
            // Grouped by something else, a parked session stays in its group, quietly.
            quiet: group == .parked && section.group != .parked && section.header != .canClose,
            // Under its repo's header, the repo is not said again.
            hidesRepo: section.header == .repo(session.placeRepo ?? Repo(org: "", name: "")),
            helperOnIt: model.sessionHelper(for: session) != nil,
            picked: selecting ? picks.contains(session.id) : nil
        )
        .axID("session-row-\(index + 1)")
        .contentShape(Rectangle())
        .rowCardHover(session.id)
        .tap(hover: false) { model.clickSession(session.id) }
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

    /// A group's header, the same for every group: a tile, the name, a count and the quiet idle time, and the chevron
    /// that folds it. Dense draws it on one short line.
    @ViewBuilder
    private func groupHeader(_ section: SessionList.Section, first: Bool) -> some View {
        let folded: Bool? = section.foldable ? section.collapsed : nil
        let dense = model.sessionsView.rows == .dense
        let count = section.sessions.count
        VStack(spacing: 0) {
            // The space above a group is a spacer with a hairline in it, outside the header's hit and hover area.
            GroupGapHairline(
                gap: SessionListLayout.gapAbove(first: first, dense: dense),
                hairline: SessionListLayout.hasHairline(first: first)
            )
            header(section, count: count, folded: folded, dense: dense)
                .padding(.horizontal, 6)
                .tap(radius: SessionListLayout.hoverRadius) { if section.foldable { model.toggleFold(section.id) } }
                .help(section.foldable ? (section.collapsed ? "Open the group" : "Fold the group") : "")
            Color.clear.frame(height: dense ? 0 : 2)
        }
    }

    @ViewBuilder
    private func header(_ section: SessionList.Section, count: Int, folded: Bool?, dense: Bool) -> some View {
        Group {
            switch section.header {
            case let .status(group):
                SessionGroupHeader(
                    title: group.rawValue, tile: Self.tile(group), count: count, note: nil,
                    keyCap: group == .pinned ? "'" : nil, folded: folded, dense: dense,
                    tone: group == .needsYou ? .warn : group == .stalled ? .bad : .plain,
                    needing: group == .chats ? section.needing : 0, blocked: group == .chats ? section.blocked : 0
                )
            case let .repo(repo):
                SessionGroupHeader(
                    title: repo.name, tile: .repo(repo), count: count, note: idleNote(section, dense: dense),
                    folded: folded,
                    dense: dense, needing: section.needing, blocked: section.blocked
                )
            case let .goal(title):
                SessionGroupHeader(
                    title: title ?? "No goal", tile: .symbol("flag.fill", Theme.fg3), count: count,
                    note: idleNote(section, dense: dense), folded: folded, dense: dense,
                    needing: section.needing, blocked: section.blocked
                )
            case .all:
                EmptyView()
            case .canClose:
                SessionGroupHeader(
                    title: "Can close", tile: .symbol("checkmark", Theme.done), count: count, note: "merged",
                    closeAll: true, folded: folded, dense: dense
                )
            }
        }
    }

    /// Needs you is a violet hand, Pinned a pin; the rest a small glyph in their own tint.
    private static func tile(_ group: SessionGroup) -> GroupTileKind {
        switch group {
        case .needsYou: .symbol("hand.raised.fill", Theme.ask)
        case .pinned: .symbol("pin.fill", Theme.fg2)
        case .stalled: .symbol("exclamationmark", Theme.err)
        case .watching: .symbol("eye.fill", Theme.busy)
        case .working: .symbol("bolt.fill", Theme.busy)
        case .chats: .symbol("bubble.left.fill", Theme.fg3)
        case .parked: .symbol("moon.fill", Theme.fg3)
        }
    }

    /// Sorted by idle, and then only, a group's header says how long its quietest session has been left alone.
    private func idleNote(_ section: SessionList.Section, dense: Bool) -> String? {
        guard model.sessionsView.sort == .idle, section.group == nil,
              let oldest = section.sessions.map(\.touched).min()
        else { return nil }
        return SessionsView.idleText(since: oldest, now: Clock.now).map { dense ? $0 : "idle \($0)" }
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
    /// Its agent is not running but can be resumed (`ResumeBanner`): the phrase says so.
    var agentless = false
    /// Lead with the session's title instead of its worktree name.
    var showsTitle = false
    /// Quiet: a second line when it has something to say; Dense: one line.
    var rows: SessionsView.Rows = .quiet
    /// A parked session in another grouping: dimmed.
    var quiet = false
    /// Its group's header names its repo already.
    var hidesRepo = false
    /// A helper works on one of its PRs.
    var helperOnIt = false
    /// Select mode: nil when it is off, else whether this row is picked. The glyph column shows a box, and a picked
    /// row tints amber.
    var picked: Bool?

    private var light: SessionRowText.Light {
        SessionRowText.light(state: session.state.state, unheard: session.unheard != nil)
    }

    var body: some View {
        HStack(alignment: .top, spacing: SessionListLayout.glyphGap) {
            // The relative number is for counts (`5j`). In HINT the two-letter ids are the only labels, so it is not
            // drawn there; it shows only where keys always do.
            if keyVisibility == .always {
                Text("\(number)")
                    .font(Theme.mono(11, weight: isCursor ? .bold : .regular))
                    .foregroundStyle(isCursor ? Theme.ink : Theme.fg3)
                    .padding(.horizontal, 4)
                    .background(RoundedRectangle(cornerRadius: 4).fill(isCursor ? Theme.inverse : .clear))
                    .frame(width: 22, alignment: .trailing)
                    .padding(.top, 1)
                    .padding(.trailing, 10 - SessionListLayout.glyphGap)
            }
            // Unheard: the state is the last one heed heard, so it draws as a guess.
            if let picked {
                SelectBox(on: picked).frame(width: SessionListLayout.glyphColumn).padding(.top, 2)
            } else {
                StateGlyph(
                    state: session.state.state, guessed: session.state.source == .guessed || session.unheard != nil
                )
                .frame(width: SessionListLayout.glyphColumn)
                .padding(.top, 3)
            }
            VStack(alignment: .leading, spacing: 4) {
                titleLine
                if !folded { phraseLine }
            }
        }
        .padding(.leading, SessionListLayout.leadingInset)
        .padding(.trailing, 12)
        .padding(.vertical, folded ? 0 : 10)
        .frame(height: folded ? 28 : nil)
        .opacity(quiet && !isCursor ? 0.6 : 1)
        .litRow(selected: isCursor)
        .background {
            if picked == true {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.block.opacity(0.13))
            }
        }
        .overlay {
            if picked == true {
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.block.opacity(0.4))
            }
        }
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
        .padding(.horizontal, 6)
        .shotRegion(.sessionRow, item: session.id)
    }

    /// Its title, then on the right whether it is pinned and how long: you last touched it, or it has waited on you.
    private var titleLine: some View {
        HStack(spacing: 6) {
            if session.isChat { ChatGlyph() }
            // A title reads from its start; a worktree name keeps both ends (`fix-…-redirects`).
            // A name heed just gave it gets a blue dot until the cursor has been on it; the title keeps one weight and
            // colour.
            // A title that is still the prompt reads its links as chips do: `#88 docs-toolkit`, not the address.
            Text(showsTitle ? PromptExcerpt.line(session.title) : session.worktreeName)
                .font(Theme.ui(13.5, weight: .regular))
                .foregroundStyle(Theme.fg)
                .lineLimit(light == .none || folded ? 1 : 2)
                .truncationMode(showsTitle ? .tail : .middle)
                .layoutPriority(1)
                .help(showsTitle ?
                    (session.titleSeen ? session.worktreeName : "heed named it from what it is doing")
                    : session.title)
            if showsTitle, !session.titleSeen {
                Circle().fill(Theme.busy).frame(width: 6, height: 6).help("heed gave it this name just now")
            }
            // Started from work by someone heed does not trust: its setup was held back, and a reopen holds it back
            // too.
            if let origin = session.origin {
                ExternalMark(
                    help: "Started from work by \(origin.work.who), an external contributor: no installs or setup ran."
                )
            }
            Spacer(minLength: 4)
            if session.pinned {
                Image(systemName: "pin").font(.system(size: 10)).foregroundStyle(Theme.fg3)
                    .help("Pinned")
            }
            if let pinNumber { KeyCap(text: model.keyText(for: "pin.jump \(pinNumber)")) }
            if let host = session.host { HostChip(location: .host(host), color: hostColor) }
            if folded { denseGlance }
            age
            idChip
        }
    }

    /// Its constant id (`SessionIDs`), a quiet mono chip that is always there. In HINT it is the label: lit, and once
    /// a letter is typed only the ids that letter starts stay lit.
    @ViewBuilder private var idChip: some View {
        if let id = session.shortID {
            SessionIDChip(id: id, hint: hint != nil, typed: model.hintText, selected: isCursor)
        } else {
            // No id yet: the column stays, so the ages above it do not shift.
            Color.clear.frame(width: SessionIDChip.columnWidth, height: 1)
        }
    }

    /// `waiting 2 h` while it waits on you, else how long since you touched it (nothing under 15 minutes). Grey: colour
    /// means state, so only a lit blocked or asking row takes its state's colour.
    @ViewBuilder private var age: some View {
        // Redrawn every minute; the clock is heed's, so screenshots pin it.
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            if let waited = SessionRowText.waited(
                state: session.state.state,
                since: session.lastActivity,
                now: Clock.now
            ) {
                Text(waited).font(Theme.ui(12)).foregroundStyle(ageColor).fixedSize()
                    .help("Waiting on you since its agent last did anything")
            } else if let text = SessionsView.idleText(since: session.touched, now: Clock.now) {
                Text(text).font(Theme.ui(12)).foregroundStyle(Theme.fg3).fixedSize()
                    .help("You last touched it \(text) ago")
            }
        }
    }

    private var ageColor: Color {
        switch light {
        case .none: Theme.fg3
        case .blocked: Theme.block
        case .asking: Theme.ask
        }
    }

    /// Its repo's tile and name, then what its PRs are doing as pips or counts, the other repos as a pill, and the few
    /// words that have no glyph (`SessionRowText.note`). No sentence says what a lit row, a PR or a helper already
    /// shows.
    @ViewBuilder private var phraseLine: some View {
        let note = SessionRowText.note(.init(
            state: session.state.state, unheard: session.unheard != nil, agentless: agentless,
            activity: session.activity, reason: session.state.reason, stalledRounds: stalledRounds, heedLabel: label,
            closeReason: closeReason, readyToMerge: readyToMerge, helperOnIt: helperOnIt
        ))
        let strip = session.chat == nil ? PullGlance.strip(model.glancePips(of: session)) : .empty
        if hasPlace || note != nil || strip != .empty {
            HStack(spacing: 8) {
                place
                if strip != .empty { PullStrip(session: session, strip: strip) }
                if extraRepos > 0 { RepoPill(session: session) }
                if let note {
                    Text(note.text).foregroundStyle(Self.color(note.tone)).lineLimit(1).truncationMode(.tail)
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

    /// Where it works, on the second line only, never before the title: its best repo's tile and name
    /// (`Session.placeRepo`), a chat's folder. Under its own repo's header the repo is not said again, and a session in
    /// more repos has a pill of their tiles (`RepoPill`).
    private var extraRepos: Int { session.chat == nil ? max(session.involvedRepos.count - 1, 0) : 0 }
    private var hasPlace: Bool { session.chat != nil || (session.placeRepo != nil && !hidesRepo) || extraRepos > 0 }

    @ViewBuilder private var place: some View {
        if let chat = session.chat {
            ChatFolderChip(chat: chat)
        } else if let repo = session.placeRepo, !hidesRepo {
            HStack(spacing: 5) {
                OrgTile(org: repo.org, color: repo.color, size: 14)
                Text(repo.name).lineLimit(1).truncationMode(.middle)
            }
            .layoutPriority(1)
        }
    }

    /// Dense: one 28 pt line, whoever has the cursor. Quiet's second line is gone; what it held that has a glyph stays.
    private var folded: Bool { rows == .dense }

    /// Dense's PRs as bare glyphs, then the other repos as `+N`; a click on either opens its popover.
    @ViewBuilder private var denseGlance: some View {
        let strip = session.chat == nil ? PullGlance.strip(model.glancePips(of: session)) : .empty
        if strip != .empty { PullStrip(session: session, strip: strip, bare: true) }
        if extraRepos > 0 {
            Text("+\(extraRepos)").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).fixedSize()
                .tap(radius: 5) { model.openGlance(session, pulls: false) }
                .help(RepoGlance.names(Array(session.involvedRepos.dropFirst())))
        }
    }

    private var isOffline: Bool { if case .offline = hostLink { true } else { false } }
}

/// What a session's row no longer carries, quietly, under the inspector's summary: every repo (the worktrees' first,
/// then those of PRs it opened elsewhere), what kind of work it is, how big it got, and commits or files not yet in.
/// The check in the glyph column in select mode: an amber box with a check when picked, an outline when not.
struct SelectBox: View {
    let on: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(on ? Theme.block : .clear)
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(
                on ? .clear : Theme.fg4,
                lineWidth: 1.2
            ))
            .overlay {
                if on {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(Theme.ink)
                }
            }
            .frame(width: 14, height: 14)
    }
}

struct SessionFacts: View {
    @Environment(AppModel.self) private var model
    let session: Session

    var body: some View {
        let repos = session.chat == nil ? session.involvedRepos : []
        let kind = model.kind(of: session)
        let pending = model.pendingChanges(of: session)
        let size = WorkSize.of(lines: pending.lines, files: pending.files)
        if !repos.isEmpty || kind != nil || size != nil || pending.ahead > 0 || pending.dirty > 0 {
            FlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(repos, id: \.self) { RepoChip(repo: $0).fixedSize() }
                if let kind { WorkKindBadge(kind: kind) }
                if let size { SizeBars(size: size) }
                PendingChips(pending: pending, hasPR: !session.trackedPRs.isEmpty)
            }
        }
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
/// A session's id: plain mono text on its row and in the status card's crumb. In HINT (`hint`) it turns the hint
/// colour; with `typed` letters, an id they do not start dims and one they do shows them quiet and the rest in full.
struct SessionIDChip: View {
    /// Plain mono text at 600, no box. The column is one width on every row, so the ids line up at the right edge
    /// whatever the density; two letters fit it.
    static let fontSize: CGFloat = 12
    static let columnWidth: CGFloat = 28
    let id: String
    var hint = false
    var typed = ""
    /// The cursor's row: its key reads a little stronger.
    var selected = false

    var body: some View {
        let matches = typed.isEmpty || id.hasPrefix(typed.lowercased())
        let edge: Color = hint ? Theme.hint.opacity(0.35) : Theme.fg.opacity(selected ? 0.22 : 0.10)
        // A keycap: a quiet filled capsule with a hairline. In HINT the same capsule takes HINT's colour, and the typed
        // letters fade and the rest reads in full (`HintTypedText`, as every hint label does).
        Group {
            if hint {
                HintTypedText(label: id, typed: typed)
            } else {
                Text(id)
            }
        }
        .font(Theme.mono(SessionIDChip.fontSize, weight: .semibold))
        .foregroundStyle(hint ? Theme.hint : selected ? Theme.fg : Theme.idInk)
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(Capsule().fill(hint ? Theme.hint.opacity(0.12) : Theme.fg.opacity(selected ? 0.13 : 0.06)))
        .overlay(Capsule().strokeBorder(edge, lineWidth: 1))
        .frame(width: SessionIDChip.columnWidth, alignment: .trailing)
        .opacity(hint && !matches ? 0.35 : 1)
        .help("This session's id: F then \(id), or :go \(id)")
        .axID("session-id")
    }
}

struct HintBadge: View {
    let label: String
    @Environment(\.hintTyped) private var typed

    var body: some View {
        HintTypedText(label: label, typed: typed, faded: Theme.ink.opacity(0.45))
            .font(Theme.mono(11, weight: .bold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 5)
            .frame(minWidth: 20, minHeight: 20)
            .background(RoundedRectangle(cornerRadius: 5).fill(Theme.hint))
            .shadow(color: Theme.shadow(0.4), radius: 3, y: 2)
            .opacity(typed.isEmpty || label.hasPrefix(typed) ? 1 : 0.35)
    }
}

/// The collapsed sidebar: one row per session with its number, state and pin, so moving and jumping still work.
struct SessionRail: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let list = model.list
        let selecting = model.sessionSelectActive
        let picks = selecting ? Set(model.selectedSessionIDs) : []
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
                            if selecting {
                                SelectBox(on: picks.contains(session.id))
                            } else {
                                StateGlyph(state: session.state.state, guessed: session.state.source == .guessed)
                            }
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
                        .tap(hover: false) { model.clickSession(session.id) }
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
