import Foundation
import HeedCore

/// The running goal's pages (Lead, Board, Plan) read one value, `RunningGoal`, built here from what heed already knows:
/// the swarm's board and schedule, the PRs, the stuck signals, GOAL.md and the mirror. The views draw it and act only
/// through named commands.
extension AppModel {
    struct RunningGoal {
        var goal: HeedGoal
        var board: SwarmBoard
        var rail: GoalRailModel
        var phase: GoalPhase
        var header: GoalHeaderStatus
        var notice: GoalStateNotice?
        /// Hours the plan has run, and its schedule's lanes for the Board page.
        var page: GoalPage?
        /// The first stalled part's id, for the retry button.
        var stalledPart: String?
        /// `$6 of $25 spent`.
        var spend: String?
        /// The goal's first word, for the dock's tab.
        var dockName: String {
            goal.title.lowercased().split(separator: " ").first.map(String.init) ?? "goal"
        }
    }

    /// The goal's running view: nil for a goal with no swarm (it is planned in the wizard) or one not selected.
    func runningGoal(_ goal: HeedGoal) -> RunningGoal? {
        guard let board = goals.board, board.swarm.goal == goal.id else { return nil }
        let now = Clock.now
        let tasks = runTasks(board)
        let schedule = swarmSchedule(board)
        let states = schedule?.states ?? [:]
        let facts = tasks.isEmpty ? [:] : swarmFacts(board, tasks: tasks)
        var stuck: Set<String> = []
        for task in tasks where stuckSignal(task.id, board: board)?.strong == true {
            stuck.insert(task.id)
        }
        let progress = goals.progress(of: goal)
        let rail = GoalRailModel.build(
            board: board, states: states, facts: facts, stuck: stuck, doc: goals.snapshot.docs[goal.id],
            lenses: progress.lenses, score: progress.confidence, mirror: goals.mirror(of: goal.id), now: now
        )
        let lead = leadModels[board.swarm.id]
        var lost = false
        if case .lost? = lead?.phase { lost = true }
        let phaseFacts = GoalPhaseFacts.build(
            goal: goal, board: board, states: states, wizard: goals.wizard.wizard(of: goal.id),
            doc: goals.snapshot.docs[goal.id], leadLost: lost, now: now
        )
        let phase = isFixture ? fixturePhase ?? GoalPhase.of(phaseFacts) : GoalPhase.of(phaseFacts)
        let glance = GoalGlance(goal: goal, facts: phaseFacts, states: states, tasks: tasks)
        let questions = waitingOnYou(board).count
        // The chat's cards and the steering rows are one list (a card is its row), so the larger count is the count.
        var cards = 0
        var proposals = 0
        var approvals = 0
        for item in lead?.items ?? [] {
            if case let .question(question) = item, question.answer == nil { cards += 1 }
            if case let .proposal(proposal) = item, proposal.state == .pending { proposals += 1 }
            if case let .approval(_, _, state) = item, state == "waiting" { approvals += 1 }
        }
        let needYou = max(questions, cards) + proposals + approvals + (board.swarm.held == nil ? 0 : 1)
            + (board.pending == nil ? 0 : 1) + attachAsks(for: goal.id).count
        let agents = Set(board.swarm.liveWorkers.map(\.owner.agent)).count
        let started = board.swarm.runningAt ?? board.swarm.startedAt
        let header = GoalHeaderStatus(
            phase: phase, agents: agents, elapsed: now.timeIntervalSince(started), needYou: needYou
        )
        let stalledPart = rail.plan.parts.first { $0.state == .stalled }?.id
        return RunningGoal(
            goal: goal, board: board, rail: rail, phase: phase, header: header,
            notice: GoalStateNotice.of(
                phase, line: glance.line, leadLost: lost, stalledPart: stalledPart, summary: summaryShown(board) != nil
            ), page: goalPage(goal.id), stalledPart: stalledPart,
            spend: spend(board.swarm)
        )
    }

    private func spend(_ swarm: GoalSwarm) -> String? {
        let dollars = swarmRollup(swarm).dollars
        let limit = swarm.settings.limits.dollars
        guard dollars > 0 || limit > 0 else { return nil }
        let spent = String(format: "$%.0f", dollars)
        return limit > 0 ? "\(spent) of $\(String(format: "%g", limit)) spent" : "\(spent) spent"
    }

    /// What an agent hour has cost on this goal so far; nil before there is a rate to speak of.
    func agentRate(_ board: SwarmBoard) -> Double? {
        let rollup = swarmRollup(board.swarm)
        let hours = rollup.agentTime / 3600
        return hours > 0.05 && rollup.dollars > 0 ? rollup.dollars / hours : nil
    }

    /// What adding the task being typed would do to the finish and the spend: the same numbers the lead's confirm chip
    /// carries (`LeadImpact`), computed from what has finished and what has started. Nil until it has a title and a
    /// number of minutes.
    func addTaskImpact(_ draft: PlanDraft) -> ImpactPreview? {
        guard case .add = draft.kind, let board = goals.board,
              !draft.fields.title.trimmingCharacters(in: .whitespaces).isEmpty,
              let minutes = Int(draft.fields.estimate.trimmingCharacters(in: .whitespaces)), minutes > 0
        else { return nil }
        let states = swarmSchedule(board)?.states ?? [:]
        let done = Set(board.tasks.filter { states[$0.id]?.state == .done }.map(\.id))
        let started = Set(board.swarm.workers.map(\.task)).union(done)
        let rate = agentRate(board)
        let after = draft.fields.after.split(whereSeparator: { ", ".contains($0) }).map(String.init)
        return LeadImpact.preview(
            .addTask(title: draft.fields.title, minutes: minutes, after: after), tasks: board.tasks, done: done,
            started: started, autonomy: board.swarm.settings.autonomy, dollarsPerHour: rate
        )
    }

    // MARK: The fake world

    /// What a shot of the running goal's page lays out (`loadRunningGoalFixture`).
    enum RunningGoalShot: Sendable {
        case running, proposal, typing, lost, stalled, paused, done, terminal, worker, attach
    }

    /// The anchors goal running, its lead a chat with a feed laid in (the lead of the real thing is a model), on the
    /// page the shot asks for. Nothing runs.
    func loadRunningGoalFixture(_ shot: RunningGoalShot = .running, page: GoalSubPage = .lead) {
        guard isFixture else { return }
        fixturePhase = nil
        fixtureChatLeads = []
        guard let swarm = loadRunningSwarmFixture(shot == .done ? .done : .running) else { return }
        if shot != .terminal { fixtureChatLeads.insert(swarm) }
        let lead = leadModel(swarm)
        lead.phase = .ready
        lead.spend = 0.42
        lead.items = shot == .terminal ? [] : RunningGoalFeed.items(shot)
        lead.pulse = LeadPulse(done: 1, total: 4, barsMet: 4, barsTotal: 7, finishHours: 16, spend: 5)
        if shot ==
            .done { lead.pulse = LeadPulse(done: 4, total: 4, barsMet: 7, barsTotal: 7, finishHours: nil, spend: 11) }
        switch shot {
        case .typing:
            lead.editing = true
            lead.input.set("Hold part 7 until the redirect rules are written")
        case .lost: lead.phase = .lost("the claude adapter is not installed")
        case .stalled: fixturePhase = .stalled
        case .paused: fixturePhase = .paused
        case .done: fixturePhase = .done
        default: break
        }
        // The plan the goal was started from, whose items the Plan page opens in place; and what the workers did.
        var wizard = GoalWizard(goal: SwarmFixtures.anchors, at: Clock.now.addingTimeInterval(-26 * 3600))
        wizard.plan.add(SwarmFixtures.planItems(), goalVersion: nil)
        for step in WizardStep.allCases {
            wizard.complete(step)
        }
        wizard.swarm = swarm
        goals.wizard.set(wizard)
        workerActivity = RunningGoalFeed.activity(now: Clock.now)
        if shot == .worker { goals.workerOpen = "\(SwarmFixtures.anchors)/validator-speed" }
        goals.sub = page
        view = .goals
        goals.point(to: goals.snapshot.swarms.first { $0.id == swarm }?.goal ?? "")
        goals.show(.overview)
        goals.setSub()
        goals.refilter()
        updateScope()
        if shot == .attach {
            // heed is not sure a chat belongs to this goal: its ask is a question here too.
            let subject = AttachSubject(
                kind: .chat, id: "f-slugs", title: "Do renamed headings keep their old ids?",
                prompt: "When a heading is renamed, should the old anchor id still resolve?", at: Clock.now
            )
            goals.attach.load(
                decisions: [AttachDecision(
                    subject: subject, trigger: .prompt,
                    verdict: AttachVerdict(
                        action: .ask, goal: SwarmFixtures.anchors, confidence: 0.7,
                        reason: "its words are about anchors and moved pages", basis: .signals
                    ),
                    at: Clock.now
                )], rules: AttachRules(), linked: []
            )
        }
    }

    // MARK: Commands

    /// `goal.lead`, `goal.board`, `goal.swarm`: the goal's page, on that sub-page (again on the one shown: the Lead).
    func showGoalSub(_ page: GoalSubPage) {
        view = .goals
        guard goals.selected != nil else { return }
        let again = goals.pane == .overview && goals.sub == page && page != .lead
        openGoalPage(again ? .lead : page)
    }

    /// The goal's page on `page`, whatever shows now.
    func openGoalPage(_ page: GoalSubPage) {
        view = .goals
        endGoalEditing()
        if goals.pane != .overview { goals.show(.overview) }
        goals.sub = page
        goals.showSummary = false
        goals.setSub()
        updateScope()
    }

    /// `lead.jump`: the Lead page, scrolled to the first question or proposal that waits.
    func jumpToLeadAsk() {
        showGoalSub(.lead)
        guard let swarm = goals.board?.swarm else { return }
        let lead = leadModel(swarm.id)
        // The first card that waits, whatever it asks: a question, an approval or a proposal.
        for item in lead.items {
            switch item {
            case let .question(question) where question.answer == nil:
                lead.scrollTo = "question-\(question.id)"
                return
            case let .approval(id, _, state) where state == "waiting":
                lead.scrollTo = "approval-\(id)"
                return
            case let .proposal(proposal) where proposal.state == .pending:
                lead.scrollTo = "proposal-\(proposal.id)"
                return
            default: break
            }
        }
    }

    /// `lead.open`: the terminal lead's tab.
    func openLeadTab() {
        guard let id = goals.board?.swarm.lead else { return say("this goal's lead is a chat, not a tab") }
        view = .sessions
        select(sessionID: id)
    }

    /// `lead.restart`: the lead of the selected goal's swarm starts again (the chat, from its saved feed).
    func restartSelectedLead() {
        guard let swarm = goals.board?.swarm else { return say("no goal is running here") }
        restartLead(swarm, higher: false)
    }

    /// `lead.terminal`: the selected goal's lead moves to a terminal.
    func useSelectedTerminalLead() {
        guard let swarm = goals.board?.swarm else { return say("no goal is running here") }
        useTerminalLead(swarm)
    }

    /// `swarm.task.retry <task>`: a stalled part starts again (its worker ended without a PR).
    func retryTask(_ id: String?) {
        let stalled = goals.selected.flatMap { runningGoal($0)?.stalledPart }
        guard let board = goals.board, let id = id ?? stalled, let task = board.tasks.first(where: { $0.id == id })
        else { return say("no part to retry") }
        let swarm = board.swarm.id
        let now = Clock.now
        goals.run { ops in
            try await ops.pauseTask(swarm: swarm, task: task.id, title: task.title, paused: false, now: now)
        } done: { [weak self] _ in
            self?.say("retrying \(task.title)")
            self?.tickSwarms()
        }
    }

    /// `goal.summary`: a done goal's end-of-build summary, in place of its done message (again: back).
    func toggleGoalSummary() {
        guard view == .goals, let board = goals.board, summaryShown(board) != nil else { return say("no summary yet") }
        goals.showSummary.toggle()
    }

    /// `rail.agent <name>`: an agent toggled in the right rail's filter.
    func toggleRailAgent(_ agent: String) {
        if goals.railOff.contains(agent) { goals.railOff.remove(agent) } else { goals.railOff.insert(agent) }
    }

    /// `rail.fold <section>`: a section of the right rail folds or opens.
    func toggleRailSection(_ name: String) {
        if goals.railFolded.contains(name) { goals.railFolded.remove(name) } else { goals.railFolded.insert(name) }
    }

    /// `rail.filter`: type into the right rail's filter (⎋ clears it, ↩ keeps it).
    func beginRailFilter() {
        goals.railTyping = true
        updateScope()
    }

    /// Keys while the rail's filter is typed into.
    func typeGoalRailFilter(_ stroke: KeyStroke) {
        var input = goals.railFilter
        switch stroke {
        case .escape:
            input.set("")
            goals.railTyping = false
        case KeyStroke("CR"): goals.railTyping = false
        case KeyStroke("BS") where input.isEmpty: goals.railTyping = false
        default:
            guard !(stroke.modifiers.contains(.option) && !stroke.isNamed) else { return }
            guard input.handle(stroke) else { return }
        }
        goals.railFilter = input
    }

    /// `lead.say [text]`: type to the lead (the field takes the keyboard; ⎋ leaves it, ↩ sends).
    func beginLeadTyping(_ words: [String]) {
        guard view == .goals, let swarm = goals.board?.swarm else { return }
        if goals.sub != .lead { showGoalSub(.lead) }
        let lead = leadModel(swarm.id)
        if let first = words.first, !first.isEmpty { lead.input.set(first) }
        lead.editing = true
        updateScope()
    }

    /// Keys while the lead's field is typed into.
    func answerLeadText(_ stroke: KeyStroke) -> Bool {
        guard let swarm = goals.board?.swarm else { return false }
        let lead = leadModel(swarm.id)
        guard lead.editing else { return false }
        switch stroke {
        case .escape: lead.editing = false
        case KeyStroke("CR"): lead.send()
        default:
            var input = lead.input
            guard !(stroke.modifiers.contains(.option) && !stroke.isNamed) else { return true }
            guard input.handle(stroke) else { return !stroke.modifiers.contains(.command) }
            lead.input = input
        }
        return true
    }

    /// An approval card's button: the ask is answered once, and its hook hears it.
    func answerLeadApproval(_ id: String, allow: Bool) {
        resolvePermission(id, PermissionAnswer(allow ? .allow : .deny))
    }

    /// A click on a Working-on row or a lane block: the Board shows it, and the part is highlighted there.
    func pickBoardPart(_ id: String?) {
        goals.wizard.pagePart = goals.wizard.pagePart == id ? nil : id
        if id != nil, goals.sub != .board { showGoalSub(.board) }
    }
}
