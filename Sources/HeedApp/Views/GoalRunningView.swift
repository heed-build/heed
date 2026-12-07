import HeedCore
import SwiftUI

/// A goal with a swarm: its three pages and the header over them. The header is the Lead, Board and Plan group on the
/// first row with the state at the right (the working glyph, `running · 3 agents · 7h`, and an amber `N need you` chip
/// that jumps to the card); the title is 20 pt below it and never cut. No breadcrumb, no tab strip.
struct GoalRunningView: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal

    var body: some View {
        if let running = model.runningGoal(goal) {
            VStack(alignment: .leading, spacing: 12) {
                RunningHeader(running: running).shotRegion(.goalRunHeader).padding(.horizontal, 10)
                switch model.goals.sub {
                case .lead: LeadPage(running: running)
                case .board: BoardPage(running: running).shotRegion(.goalBoardPage)
                case .plan: GoalPlanPane(goal: goal).shotRegion(.goalPlanPage)
                }
            }
            .padding(.top, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            NoPlanView(goal: goal)
        }
    }
}

// MARK: Header

private struct RunningHeader: View {
    @Environment(AppModel.self) private var model
    let running: AppModel.RunningGoal

    var body: some View {
        let goals = model.goals
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                ButtonGroup(
                    items: GoalSubPage.allCases.map { page in
                        ButtonGroupItem(
                            id: page.rawValue, title: page.title, key: model.keyText(for: page.command, in: "goals"),
                            help: Commands.spec(page.command)?.summary
                        )
                    },
                    selection: goals.sub.rawValue,
                    select: { id in
                        if let page = GoalSubPage(rawValue: id) {
                            model.perform(CommandInvocation(name: page.command))
                        }
                    }
                )
                Spacer(minLength: 8)
                HStack(spacing: 7) {
                    PhaseMark(phase: running.phase)
                    Text(running.header.text).font(Theme.ui(12)).foregroundStyle(phaseTint)
                }
                if let chip = running.header.chip {
                    HStack(spacing: 6) {
                        Circle().fill(Theme.block).frame(width: 7, height: 7)
                        Text(chip).font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.block)
                    }
                    .padding(.horizontal, 11).frame(height: 28)
                    .background(Capsule().fill(Theme.block.opacity(0.10)))
                    .overlay(Capsule().strokeBorder(Theme.block.opacity(0.5)))
                    .contentShape(Capsule())
                    .clickRuns(CommandInvocation(name: "lead.jump"))
                    .help("Go to what waits for you")
                    .axID("need-you-chip")
                }
            }
            Text(running.goal.title).font(Theme.ui(CalmType.pageTitle)).foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var phaseTint: Color {
        switch running.phase {
        case .running, .needsYou: Theme.busy
        case .stalled: Theme.block
        case .failed: Theme.err
        case .done: Theme.done
        default: Theme.fg2
        }
    }
}

// MARK: Pages

/// The Lead page: the chat on the left, the rail on the right.
private struct LeadPage: View {
    @Environment(AppModel.self) private var model
    let running: AppModel.RunningGoal

    /// A goal that was led from a terminal, with no chat started on it yet (never while one is starting).
    private var showsLegacy: Bool {
        let swarm = running.board.swarm
        let lead = model.leadModel(swarm.id)
        return LeadChoice.ranInATerminal(swarm.leadKind) && !model.fixtureChatLeads.contains(swarm.id)
            && !lead.starting && !lead.isRunning
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            if model.goals.showSummary, let summary = model.summaryShown(running.board) {
                ListScroll { SwarmSummaryView(board: running.board, summary: summary).shotRegion(.swarmSummary) }
            } else if showsLegacy {
                LegacyLeadFeed(running: running)
            } else {
                LeadChatView(swarm: running.board.swarm, goal: running.goal, running: running)
            }
            GoalRightRail(running: running)
        }
        .padding(.bottom, 14)
    }
}

/// The lead of a goal that started before the chat did ran in a terminal: the page shows what it did (the steering log,
/// as event lines), the notice when the goal is not simply running, and, while the goal is still going, one calm
/// message with the one action that starts the chat lead from the plan and the log. Nothing switches by itself.
private struct LegacyLeadFeed: View {
    @Environment(AppModel.self) private var model
    let running: AppModel.RunningGoal

    var body: some View {
        let lines = LeadEvents.lines(running.board.steering, after: nil)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Lead").font(Theme.ui(13, weight: .bold)).foregroundStyle(Theme.fg)
                Text("ran in a terminal").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                Spacer()
            }
            .padding(.horizontal, 14).frame(height: 40)
            Theme.hairline2.frame(height: 1)
            ListScroll {
                VStack(alignment: .leading, spacing: 8) {
                    if running.board.swarm.status.active {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(LeadChoice.terminalNote).font(Theme.prose(13)).foregroundStyle(Theme.fg)
                            if let failure = model.leadModel(running.board.swarm.id).failure {
                                Text(failure).font(Theme.ui(12)).foregroundStyle(Theme.block)
                            }
                            CommandChip(label: "Start the lead chat", command: "lead.restart", primary: true)
                        }
                    }
                    AttachAskCards(goal: running.goal.id)
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Circle().fill(Theme.fg3).frame(width: 3, height: 3).offset(y: -2)
                            Text(line.text).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                        }
                    }
                    if let notice = running.notice {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(notice.title).font(Theme.ui(13, weight: .bold)).foregroundStyle(Theme.fg)
                            Text(notice.message).font(Theme.prose(13)).foregroundStyle(Theme.fg)
                            FlowLayout(spacing: 8, lineSpacing: 8) {
                                ForEach(notice.actions) { action in
                                    CommandChip(
                                        label: action.label, command: action.command, arguments: action.arguments,
                                        primary: action.primary
                                    )
                                }
                            }
                        }
                        .padding(.top, 8)
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.wellFill.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.hairline2))
        .shotRegion(.goalLead)
    }
}

/// The Board page: who does what (lanes, the time ruler, the now line, parts filling, what a part waits on on hover,
/// dependency lines) over the parts grouped Working, Planned, Done. A click on a row or a block highlights it in both.
private struct BoardPage: View {
    @Environment(AppModel.self) private var model
    let running: AppModel.RunningGoal

    var body: some View {
        let browser = model.goals.wizard
        ListScroll {
            VStack(alignment: .leading, spacing: 22) {
                if let page = running.page {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text("Who does what").font(Theme.ui(12.5, weight: .bold)).foregroundStyle(Theme.fg)
                            Text("\(page.done) of \(page.total) done"
                                + (page.hoursLeft >= 1 / 12 ? " · about \(SplitSchedule.text(page.hoursLeft))" : ""))
                                .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                        }
                        SplitBoardView(
                            draft: page.draft, rows: model.splitRowsOnPage(page), schedule: page.schedule,
                            selected: browser.pagePart, folded: browser.pageFolded, states: page.states,
                            now: page.now, live: true
                        ) { part, _ in
                            // A part that has started shows its worker; one that has not, what it would do.
                            if let glance = model.workerGlance(running, part: part.id),
                               ![.waiting, .ready, .paused].contains(glance.state)
                            {
                                WorkerBoardCard(glance: glance)
                            } else {
                                PartFoldCard(part: part, draft: page.draft, live: page.states[part.id] ?? .planned)
                            }
                        }
                        .zIndex(20)
                    }
                }
                PartsList(parts: running.rail.plan.parts)
            }
            .padding(.bottom, 20)
        }
    }
}

private struct PartsList: View {
    @Environment(AppModel.self) private var model
    let parts: [GoalRailModel.Part]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Parts").font(Theme.ui(12.5, weight: .bold)).foregroundStyle(Theme.fg)
            ForEach(Array(BoardGroups.of(parts).groups.enumerated()), id: \.offset) { _, entry in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text(entry.group.rawValue).foregroundStyle(Theme.fg2)
                        Text("\(entry.parts.count)").foregroundStyle(Theme.fg3)
                    }
                    .font(Theme.ui(11.5)).padding(.bottom, 6)
                    ForEach(entry.parts) { part in
                        let picked = model.goals.wizard.pagePart == part.id
                        HStack(spacing: 14) {
                            Text(part.number).font(Theme.ui(12)).foregroundStyle(Theme.fg3).frame(
                                width: 22,
                                alignment: .leading
                            )
                            Text(part.title).font(Theme.ui(12.5, weight: picked ? .bold : .regular))
                                .foregroundStyle(entry.group == .done ? Theme.fg2 : Theme.fg).lineLimit(1)
                            if let waits = PartWords.waits(part), entry.group != .done {
                                Text(waits).font(Theme.ui(11)).foregroundStyle(Theme.fg3).lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            if let agent = part.agent { AgentTile(id: agent, size: 20) }
                        }
                        .padding(.vertical, 7)
                        .overlay(alignment: .bottom) { Theme.hairline2.frame(height: 1) }
                        .background(picked ? Theme.fg.opacity(0.05) : .clear)
                        .contentShape(Rectangle())
                        .clickRuns(CommandInvocation(name: "board.pick", arguments: [part.id]))
                        .axID("part-\(part.number)")
                    }
                }
                .padding(.bottom, 8)
            }
        }
    }
}

// MARK: No plan

/// A goal with no swarm and no plan: it is planned in the wizard, which this opens (its own pages are the wizard's).
private struct NoPlanView: View {
    @Environment(AppModel.self) private var model
    let goal: HeedGoal

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(goal.title).font(Theme.ui(CalmType.pageTitle)).foregroundStyle(Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            Text("This goal has no plan yet. Planning it starts a short talk with the planner; once you start the "
                + "work, the lead takes it from there.")
                .font(Theme.prose(13)).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                CommandChip(label: "Plan it", command: "goal.wizard", arguments: [goal.id], primary: true)
                CommandChip(label: "GOAL.md", command: "goal.doc")
            }
            .padding(.bottom, 6)
            // What a goal with no plan still has: the sessions and chats on it, where its items come from and its
            // GitHub mirror.
            let overview = model.goalOverview(goal)
            OnTheGoal(rows: overview.rows)
            let sources = model.goals.snapshot.sources(of: goal.id)
            if !sources.sources.isEmpty || sources.proposal != nil {
                GoalSourcesPanel(goal: goal).shotRegion(.goalSources)
            }
            GoalMirrorPanel(goal: goal).shotRegion(.goalMirror)
        }
        .padding(24).frame(maxWidth: 640, maxHeight: .infinity, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .shotRegion(.goalsOverview)
    }
}

/// The sessions and chats on the goal, newest first: ⇥ moves the cursor here, ↩ goes to one.
struct OnTheGoal: View {
    @Environment(AppModel.self) private var model
    let rows: [GoalOverview.Row]

    var body: some View {
        let goals = model.goals
        GoalPanel(title: "On this goal", note: "\(rows.count)") {
            if rows.isEmpty {
                Quiet("Nothing yet. On a session, 'g… :goal.attach puts it here, or right-click it.")
            }
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    let isCursor = goals.focus == .links && index == goals.linkCursor
                    HStack(spacing: 10) {
                        if let state = row.state { StateGlyph(state: state) } else {
                            Circle().strokeBorder(Theme.line, lineWidth: 1.5).frame(width: 12, height: 12)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.title).font(Theme.ui(13, weight: .medium)).lineLimit(1)
                            Text([row.place, row.link.kind == .chat ? "chat" : nil, row.open ? nil : "closed"]
                                .compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · "))
                                .font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        if isCursor {
                            KeyHint("goal.open", scope: "goals", label: row.open ? "go there" : "closed")
                        }
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 44)
                    .heedSelected(isCursor, radius: 8)
                    .hint(goals.focus == .links ? model.hintLabel(for: .row(.goals, index)) : nil)
                    .contentShape(Rectangle())
                    .tap { model.clickGoalLink(index) }
                    .simultaneousGesture(TapGesture(count: 2).onEnded { model.clickGoalLink(index, open: true) })
                    .rightClickMenu {
                        guard model.clicksReachLists else { return false }
                        model.clickGoalLink(index)
                        return true
                    } _: { model.goalLinkMenu(index) }
                }
            }
        }
    }
}
