import Foundation
import HeedCore

/// The Getting it done stage: the three sliders (how granular, max budget, autonomy), the live distribution under them,
/// the lead's tier, Track on GitHub, and Get it done. The pure parts are HeedCore's (`GettingItDone`,
/// `SplitDistribution`, `LeadSuggestion`, `LaunchMoment`, `GoLaunch`, `GoalOps.go`); this keeps the choices on the
/// wizard
/// and starts the swarm.
extension AppModel {
    func performGo(_ command: CommandInvocation) -> Bool {
        let words = command.arguments
        switch command.name {
        case "go.row": moveGoRow(words.first ?? "1")
        case "go.pick": pickGo(words)
        case "go.step": stepGo(Int(words.first ?? "") ?? 1)
        case "go.part": pickGoPart(words.first ?? "next")
        case "go.pin": pinGoPart(words.first)
        case "go.unpin": unpinGoPart()
        case "go.tracker": beginTracker(words.first)
        case "go.sub": toggleSubIssues()
        case "go.lead": toggleLeadSuggestion()
        case "go.start": startGoal()
        case "go.save": saveGoalForLater()
        default: return false
        }
        updateScope()
        return true
    }

    // MARK: What the page reads

    /// What is riding on the goal, as its quality record has it (nil: heed has not worked it out).
    func goalProfile(_ goal: String) -> GoalProfile? {
        if isFixture, goal == SplitFixtures.complexID { return SplitFixtures.profile }
        return goals.qualities[goal]?.profile?.profile
    }

    /// The level the autonomy slider comes to.
    func careLevel(_ goal: String) -> CareLevel {
        goals.wizard.wizard(of: goal)?.settings.care ?? .standard
    }

    func carePlan(_ goal: String) -> CarePlan {
        CarePlan.of(careLevel(goal), profile: goalProfile(goal), table: config.goals.bars)
    }

    /// The finest split with the parts you pinned on the agents you pinned them to.
    func gettingFinest(_ goal: String) -> SplitDraft? {
        guard var draft = goals.wizard.wizard(of: goal)?.split, draft.drafted else { return nil }
        for (id, agent) in goals.wizard.pins {
            let model = goals.wizard.fleet.first { $0.id == agent }.flatMap { $0.onGitHub ? nil : $0.model }
            draft.update(id) { part in
                part.task.owner = GoalItem.Owner(agent: agent, model: model)
                part.pinned = true
            }
        }
        return draft
    }

    /// The live distribution at `settings`: pure and cheap, redrawn on every tick of a slider.
    func gettingDistribution(_ goal: String, settings sliders: GettingItDone) -> SplitDistribution? {
        guard let finest = gettingFinest(goal) else { return nil }
        let fleet = goals.wizard.fleet.isEmpty && isFixture ? SplitFixtures.fleet(now: Clock.now) : goals.wizard.fleet
        return SplitDistribution.make(
            finest: finest, settings: sliders, fleet: fleet, records: goals.wizard.records,
            care: CarePlan.of(sliders.care, profile: goalProfile(goal), table: config.goals.bars)
        )
    }

    /// The lead tier a complex plan is offered, when it is.
    func leadSuggestion(_ goal: String, settings sliders: GettingItDone) -> LeadSuggestion? {
        guard let plan = goals.wizard.wizard(of: goal)?.plan.current else { return nil }
        let complexity = PlanComplexity(
            plan: plan, repos: max(goalRepoSlugs(goal).count, 1), stakes: goalProfile(goal)?.stakes
        )
        return LeadSuggestion.of(complexity, current: sliders.lead)
    }

    /// When the swarm Go started began running; nil before Go.
    func goStartedAt(_ goal: String) -> Date? {
        guard let id = goals.wizard.wizard(of: goal)?.swarm else { return nil }
        return goals.snapshot.swarms.first { $0.id == id }?.runningAt
    }

    // MARK: The sliders

    private func edit(_ goal: String, _ change: (inout GettingItDone) -> Void) {
        var sliders = goals.wizard.wizard(of: goal)?.settings ?? GettingItDone()
        change(&sliders)
        let value = sliders
        self.change(goal) { $0.gettingItDone = value }
    }

    /// `go.row <delta|name>`: the row under the cursor moves, or is named.
    private func moveGoRow(_ word: String) {
        let rows = GettingItDone.Row.allCases
        if let row = GettingItDone.Row(word: word) {
            goals.wizard.goRow = row
        } else if let delta = Int(word) {
            let index = min(max(goals.wizard.goRow.rawValue + delta, 0), rows.count - 1)
            goals.wizard.goRow = rows[index]
        }
    }

    /// The numbers the keys 1 to 5 mean on the budget row: its notches.
    static let budgetPicks = [10.0, 25, 50, 75, 100]

    /// `go.pick [row] <n>`: with a row, its value (granularity or autonomy notch, dollars, 0 or 1 for GitHub);
    /// without, the key `n` on the row under the cursor (the budget's n-th notch).
    private func pickGo(_ words: [String]) {
        guard let goal = goals.wizard.open else { return }
        var row = goals.wizard.goRow
        var value: Int
        if words.count >= 2, let named = GettingItDone.Row(word: words[0]), let number = Int(words[1]) {
            row = named
            value = number
        } else if let number = Int(words.first ?? "") {
            value = number
            if row == .budget { value = Int(Self.budgetPicks[min(max(number, 1), Self.budgetPicks.count) - 1]) }
        } else {
            return
        }
        goals.wizard.goRow = row
        if row == .granularity, goals.wizard.wizard(of: goal)?.settings.granularity != value {
            goals.wizard.pins = [:]
        }
        if row == .tracking {
            return value != 0 ? turnTrackingOn(goal) : edit(goal) { $0.tracking.on = false }
        }
        edit(goal) { $0.set(row, to: value) }
    }

    /// `go.step <1|-1>`: the next or previous notch on the row; the GitHub row flips.
    private func stepGo(_ delta: Int) {
        guard let goal = goals.wizard.open else { return }
        let row = goals.wizard.goRow
        if row == .granularity { goals.wizard.pins = [:] }
        if row == .tracking {
            let on = goals.wizard.wizard(of: goal)?.settings.tracking.on ?? false
            return on ? edit(goal) { $0.tracking.on = false } : turnTrackingOn(goal)
        }
        edit(goal) { $0.step(row, by: delta) }
    }

    // MARK: Parts on the board

    /// The parts as the board draws them, in time order: what `go.part` walks.
    private func boardParts(_ goal: String) -> [String] {
        guard let sliders = goals.wizard.wizard(of: goal)?.settings,
              let distribution = gettingDistribution(goal, settings: sliders)
        else { return [] }
        return distribution.draft.active.sorted {
            (distribution.schedule.slots[$0.id]?.start ?? 0, $0.id) < (
                distribution.schedule.slots[$1.id]?.start ?? 0,
                $1.id
            )
        }.map(\.id)
    }

    /// `go.part <next|prev|n>`: the part picked on the board.
    private func pickGoPart(_ word: String) {
        guard let goal = goals.wizard.open else { return }
        let parts = boardParts(goal)
        guard !parts.isEmpty else { return }
        let current = goals.wizard.goPart.flatMap(parts.firstIndex(of:))
        switch word {
        case "next": goals.wizard.goPart = parts[((current ?? -1) + 1) % parts.count]
        case "prev": goals.wizard.goPart = parts[((current ?? 0) - 1 + parts.count) % parts.count]
        default:
            if let number = Int(word), parts.indices.contains(number - 1) { goals.wizard.goPart = parts[number - 1] }
        }
    }

    /// `go.pin [agent]`: the picked part on that agent, or on the next one that could do it. It stays there.
    private func pinGoPart(_ name: String?) {
        guard let goal = goals.wizard.open, let part = goals.wizard.goPart,
              let sliders = goals.wizard.wizard(of: goal)?.settings,
              let distribution = gettingDistribution(goal, settings: sliders),
              let placed = distribution.draft.part(part)
        else { return say("no part picked: J picks one") }
        let ranked = SplitAssign.candidates(
            for: placed, fleet: goals.wizard.fleet, records: goals.wizard.records, draft: distribution.draft
        )
        guard !ranked.isEmpty else { return say("heed knows none of your agents yet") }
        let target: FleetAgent? = if let name {
            ranked.first { $0.agent.id == name.lowercased() }?.agent
        } else {
            ranked[((ranked.firstIndex { $0.agent.id == placed.agent } ?? -1) + 1) % ranked.count].agent
        }
        guard let target else { return say("no agent \(name ?? "") here") }
        goals.wizard.pins[part] = target.id
        say("part \(distribution.draft.number(of: part) ?? 0) on \(target.name)")
    }

    private func unpinGoPart() {
        guard let part = goals.wizard.goPart, goals.wizard.pins[part] != nil else { return say("nothing pinned here") }
        goals.wizard.pins[part] = nil
    }

    // MARK: The lead and GitHub

    /// `go.lead`: the lead on the tier the plan's complexity suggests (again: back on the standard one).
    private func toggleLeadSuggestion() {
        guard let goal = goals.wizard.open, let sliders = goals.wizard.wizard(of: goal)?.settings else { return }
        if sliders.lead != .default { return edit(goal) { $0.lead = .default } }
        guard let suggestion = leadSuggestion(goal, settings: sliders) else { return say("the plan is not complex") }
        edit(goal) { $0.lead = suggestion.tier }
    }

    /// `go.sub`: a sub-issue for each part, or none.
    private func toggleSubIssues() {
        guard let goal = goals.wizard.open else { return }
        edit(goal) { $0.tracking.subIssues = $0.tracking.subIssues == .perPart ? .none : .perPart }
    }

    /// `go.tracker [org/name]`: the tracker repo, typed (or as given).
    private func beginTracker(_ word: String?) {
        guard let goal = goals.wizard.open else { return }
        if let word { return setTracker(goal, word) }
        let current = goals.wizard.wizard(of: goal)?.settings.tracking.repo ?? ""
        goals.wizard.goRow = .tracking
        goals.wizard.typing = WizardBrowser.Typing(kind: .tracker, text: current)
        textInputActive = true
    }

    private func setTracker(_ goal: String, _ word: String) {
        guard let repo = TrackerCheck.slug(word) else { return say("\(word) is not org/name") }
        edit(goal) { $0.tracking.repo = repo }
        if goals.wizard.wizard(of: goal)?.settings.tracking.on == true { askToTrack(goal) }
    }

    /// Typing that belongs to Getting it done.
    func submitGoTyping(_ kind: WizardBrowser.Typing.Kind, _ text: String) -> Bool {
        guard kind == .tracker else { return false }
        guard let goal = goals.wizard.open, !text.isEmpty else { return true }
        setTracker(goal, text)
        return true
    }

    /// Turning tracking on is the one confirmation: it publishes. Without a repo yet, the field comes first.
    private func turnTrackingOn(_ goal: String) {
        let repo = goals.wizard.wizard(of: goal)?.settings.tracking.repo
            ?? config.goals.mirror.tracker(for: goalRepoSlugs(goal).first)
        edit(goal) { sliders in
            sliders.tracking.on = true
            if sliders.tracking.repo == nil { sliders.tracking.repo = repo.flatMap(TrackerCheck.slug) }
        }
        if goals.wizard.wizard(of: goal)?.settings.tracking.repo == nil { return beginTracker(nil) }
        askToTrack(goal)
    }

    private func askToTrack(_ goal: String) {
        guard let wizard = goals.wizard.wizard(of: goal), let line = wizard.settings.tracking
            .preview(parts: gettingDistribution(goal, settings: wizard.settings)?.draft.active.count ?? 0)
        else { return }
        ask(Confirmation(
            title: "Track on GitHub?", lines: [line, "It starts when you press Get it done."], accept: "Track it",
            destructive: false, action: {}, onCancel: { [weak self] in
                self?.edit(goal) { $0.tracking.on = false }
            }
        ))
    }

    /// `S`: the wizard keeps the choices and its place; the goal waits in the list until `↩` comes back.
    private func saveGoalForLater() {
        guard goals.wizard.open != nil else { return }
        leaveWizard()
        say("saved: the goal waits at Getting it done; ↩ on it, then ⌘↩ gets it done")
    }

    // MARK: Get it done

    /// `⌘↩` on Getting it done: the choices on the goal, the swarm started on the distribution (approved, running), its
    /// lead started, GitHub tracking turned on when asked, and the goal's page once the launch moment has played.
    func startGoal() {
        guard let goal = goals.wizard.open, let wizard = goals.wizard.wizard(of: goal) else { return }
        guard goals.wizard.launching == nil else { return }
        let sliders = wizard.settings
        guard let distribution = gettingDistribution(goal, settings: sliders), !distribution.draft.active.isEmpty else {
            return say("nothing to start: the plan has no parts yet")
        }
        if let swarm = wizard.swarm { return say("it started already: \(swarm)") }
        if let problem = sliders.tracking.problem { return say(problem) }
        let care = carePlan(goal)
        let launch = sliders.launch(
            distribution: distribution, care: care, repos: goalRepoSlugs(goal), defaultAgent: settings.defaultAgent
        )
        let table = config.goals.bars
        let now = Clock.now
        let moment = WizardBrowser.Launch(at: now, agents: distribution.agents.count, tracking: sliders.tracking.on)
        let tracking = sliders.tracking
        goals.wizard.launching = moment
        goals.run { ops in
            let swarm = try await ops.go(goal: goal, launch: launch, care: care, now: now, table: table)
            if tracking.on { try await ops.apply(tracking: tracking, goal: goal, now: now) }
            return swarm
        } done: { [weak self] result in
            guard let self else { return }
            switch result {
            case let .success(swarm):
                Task {
                    // The agents light up one by one before the page opens.
                    let steps = LaunchMoment.steps(agents: moment.agents, tracking: moment.tracking)
                    let last = (steps.last?.at ?? 0) + 0.6
                    try? await Task.sleep(for: .seconds(ShotMode.active ? 0 : last))
                    self.launched(goal, wizard: wizard, sliders: sliders, swarm: swarm, now: now)
                }
            case let .failure(error):
                goals.wizard.launching = nil
                failed(goal, error)
            }
        }
    }

    private func launched(_ goal: String, wizard: GoalWizard, sliders: GettingItDone, swarm: GoalSwarm, now: Date) {
        var done = wizard
        done.gettingItDone = sliders
        done.finishStage(at: now)
        for step in WizardStage.allCases.flatMap(\.steps) {
            done.complete(step)
        }
        done.swarm = swarm.id
        goals.wizard.set(done)
        goals.wizard.launching = nil
        goals.wizard.open = nil
        goals.wizard.resetCursors()
        goals.wizard.pins = [:]
        goals.point(to: goal)
        goals.show(.overview)
        updateScope()
        observeTutorNow()
        startLead(swarm)
        tickSwarms()
        if sliders.tracking.on {
            goals.reloadMirrors()
            syncGoalMirrors(only: goal)
        }
        say("started: what needs you lands in Needs you and gy")
    }
}

// MARK: The goals list

extension AppModel {
    /// A goal with a page's row in the list, from the page: its agents and its swarm, its parts and criteria, and the
    /// page's one next step. Nil: the row as any goal's.
    struct PageRow {
        var subline: String
        var progress: String
        var next: GoalNextStep?
    }

    func pageRow(_ goal: HeedGoal) -> PageRow? {
        guard goals.wizard.wizard(of: goal.id)?.swarm != nil, let page = goalPage(goal.id) else { return nil }
        let agents = Set(page.draft.active.compactMap(\.agent)).count
        let swarm = goals.snapshot.activeSwarm(of: goal.id)
        var subline = ["\(agents) agent\(agents == 1 ? "" : "s")"]
        if let swarm { subline.append("swarm \(swarm.status.rawValue)") }
        subline.append("v\(goal.version)")
        let progress = goals.progress(of: goal)
        let criteria = progress.criteria.isEmpty ? "no criteria"
            : "\(progress.criteriaMet)/\(progress.criteria.count) criteria"
        return PageRow(
            subline: subline.joined(separator: " · "), progress: "\(page.done)/\(page.total) parts · \(criteria)",
            next: page.next
        )
    }
}

// MARK: Workers as helpers

extension AppModel {
    /// A swarm worker as a helper (`SwarmSettings.helpers`): the helper starts in the worktree the swarm made, and the
    /// worker is recorded as any other, its "pane" the helper (`helper:<id>`), so the goal's page and the scheduler
    /// read it the same way. Its PR is found by its branch when it opens one.
    func startWorkerHelper(
        swarm: GoalSwarm, goal: HeedGoal, task: SwarmTask, number: String, owner: GoalItem.Owner, record: RepoRecord,
        branch: String, base: String, stackedOn: String?, worktree: String, setup: [String], session: String?,
        prompt: Prompt, now: Date
    ) async {
        let id = UUID().uuidString.lowercased()
        let started = await startPartHelper(
            agent: owner.agent, model: owner.model, record: record, title: "\(number) \(task.title)", branch: branch,
            worktree: worktree,
            setup: setup, sessionID: session, worker: id, prompt: prompt
        )
        let worker = SwarmWorker(
            id: id, task: task.id, owner: owner, host: session ?? swarm.lead ?? "", repo: record.repo.slug,
            branch: branch, base: base, stackedOn: stackedOn, worktree: worktree, startedAt: now
        )
        switch started {
        case let .failure(error):
            _ = await goalOp { ops in
                try await ops.startWorker(swarm: swarm.id, worker, text: "\(number) \(task.title): no helper", now: now)
                return try await ops.endWorker(
                    swarm: swarm.id, worker: id, outcome: .failed(error.text), cost: nil, now: now
                )
            }
            say("swarm \(swarm.number): \(task.title) did not start: \(error.text)")
        case let .success(helper):
            let pane = "helper:\(helper)"
            liveWorkers[id] = LiveWorker(
                id: id, swarm: swarm.id, goal: goal.id, task: task.id, sessionID: session ?? "", tabID: "",
                paneID: pane, agent: owner.agent, worktree: worktree, startedAt: now
            )
            runStates[pane] = .working
            let text = "\(number) \(task.title): \(owner.label) as a helper, from \(base)"
            _ = await goalOp { try await $0.startWorker(swarm: swarm.id, worker, text: text, now: now) }
            say("swarm \(swarm.number): \(text)")
        }
    }
}
