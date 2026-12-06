import Foundation
import HeedCore

/// Step 4, Split (`wizardsplit`), and the goal's page with a board (`page.*`): the split call, assignment, the board's
/// cursor and a part's actions, defining a part with its agent over ACP (read-only), and the live board of a goal that
/// builds. The domain is HeedCore's (`SplitDraft`, `SplitAssign`, `SplitSchedule`, `PartDefinition`, `GoalPage`);
/// this gathers inputs, runs calls and the ACP session off the main actor, and saves the wizard after every change.
extension AppModel {
    func performSplit(_ command: CommandInvocation) -> Bool {
        let words = command.arguments
        switch command.name {
        case "page.move": movePage(words.first ?? "l")
        case "page.fold": foldPage(words.first == "in")
        case "page.steer": steerPagePart()
        case "page.answer": beginSplitTyping(.nextStep)
        case "page.pick": answerNextStep(option: Int(words.first ?? "") ?? 1)
        default: return false
        }
        updateScope()
        return true
    }

    // MARK: What the board reads

    /// The split on the wizard that shows.
    var openSplit: (goal: String, draft: SplitDraft)? {
        guard let goal = goals.wizard.open, let draft = goals.wizard.current?.split, draft.drafted else { return nil }
        return (goal, draft)
    }

    /// The agents' rows: the agents with parts, in board order; the fleet's entry for each (a bare one when heed has
    /// none, so a part on an agent you no longer have still shows).
    func splitRows(_ draft: SplitDraft) -> [FleetAgent] {
        let used = Set(draft.active.compactMap(\.agent))
        let fleet = goals.wizard.fleet
        let known = fleet.filter { used.contains($0.id) }
        let missing = used.subtracting(known.map(\.id)).map { FleetAgent(id: $0) }
        return AgentFleet.sorted(known + missing)
    }

    func splitNumbers(_ draft: SplitDraft) -> [String: Int] {
        Dictionary(draft.parts.enumerated().map { ($0.element.id, $0.offset + 1) }) { first, _ in first }
    }

    func splitSchedule(_ draft: SplitDraft) -> SplitSchedule {
        SplitSchedule.make(draft.parts, numbers: splitNumbers(draft))
    }

    // MARK: Your agents

    /// Folders an agent keeps its sign-in in: an agent installed without one has never been signed in here.
    static let signInFolders: [String: [String]] = [
        "claude": [".claude"], "codex": [".codex"], "gemini": [".gemini"],
        "opencode": [".local/share/opencode", ".config/opencode"], "cursor": [".cursor"],
    ]

    /// Gathers the board's agents off the main actor: those installed and signed in, Copilot's coding agent when one
    /// of the goal's repos allows it, with what the ledger and live sessions reported. The fake world's are fixed.
    func refreshFleet() {
        if isFixture {
            goals.wizard.fleet = SplitFixtures.fleet(now: Clock.now)
            goals.wizard.records = SplitFixtures.records
            return
        }
        let agents = settings.agents.map { ($0.name, $0.command, $0.model) }
        let ledger = Array(ledger.entries.values)
        let live = sessions.compactMap { session in session.usage.map { (session.agent, session.lastActivity, $0) } }
        let goal = goals.wizard.open
        let slugs = goal.map { goalRepoSlugs($0) } ?? []
        let copilot = repos
            .contains { record in slugs.contains(record.repo.slug) && copilotAvailable(record.repo) == true }
        Task {
            var installed: [String: String?] = [:]
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            for (name, command, model) in agents {
                let executable = ACPAgents.words(command).first ?? name
                guard await ToolLocator.shared.executable(executable).path != nil else { continue }
                let folders = Self.signInFolders[name] ?? []
                let signedIn = folders.isEmpty || folders.contains {
                    FileManager.default.fileExists(atPath: "\(home)/\($0)")
                }
                if signedIn { installed[name] = model }
            }
            let fleet = AgentFleet.build(
                installed: installed, copilot: copilot, ledger: ledger, live: live, now: Clock.now
            )
            goals.wizard.fleet = fleet
            goals.wizard.records = AgentFleet.records(ledger)
        }
    }

    /// `org/name` of the repos the goal's planner reads.
    func goalRepoSlugs(_ goal: String) -> [String] {
        let paths = Set(planRepos(goal))
        return repos.filter { paths.contains($0.path) }.map(\.repo.slug)
    }

    // MARK: The split call

    /// Splits the agreed plan and its done-when once, at the finest level (a cheap call); the granularity slider
    /// coarsens it from there, and the distribution puts the parts on agents.
    func runSplit(_ goal: String) {
        guard let wizard = goals.wizard.wizard(of: goal), let plan = wizard.plan.current else {
            return say("no plan to split yet")
        }
        if goals.wizard.fleet.isEmpty { refreshFleet() }
        let calls = wizardCalls
        let criteria = wizard.criteria.criteria.map(\.text)
        let slugs = goalRepoSlugs(goal)
        let version = goals.snapshot.goal(goal)?.version
        busy(goal, "splitting the plan into parts")
        Task {
            do {
                var (draft, cost) = try await calls.splitFinest(
                    plan: plan, criteria: criteria, repos: slugs, goal: goal, version: version
                )
                draft.lead = draft.lead ?? GoalItem.Owner(agent: settings.defaultAgent, model: PlanTalk.strongest(
                    agent: settings.defaultAgent
                ))
                draft.balance = wizard.split?.balance ?? .credits
                change(goal) { wizard in
                    wizard.split = draft
                    wizard.spent(cost)
                }
                goals.wizard.part = nil
                goals.wizard.folded = false
                busy(goal, nil)
            } catch {
                failed(goal, error)
            }
        }
    }

    /// Changes the open split; `reassign` runs assignment after (parts you placed stay).
    func editSplit(reassign: Bool = false, _ edit: (inout SplitDraft) -> Void) {
        guard let (goal, _) = openSplit else { return }
        let fleet = goals.wizard.fleet
        let records = goals.wizard.records
        change(goal) { wizard in
            guard var draft = wizard.split else { return }
            edit(&draft)
            if reassign { draft = SplitAssign.assign(draft, fleet: fleet, records: records) }
            wizard.split = draft
        }
    }

    // MARK: Placing a part

    /// Puts a part on an agent by hand (a drop, a click on who could do it): it stays there when assignment runs again.
    func place(_ id: String, on agent: FleetAgent) {
        editSplit { draft in
            draft.update(id) { part in
                part.task.owner = GoalItem.Owner(agent: agent.id, model: agent.onGitHub ? nil : agent.model)
                part.pinned = true
            }
        }
        goals.wizard.part = id
        say("on \(agent.name)")
    }

    // MARK: Typing

    func beginSplitTyping(_ kind: WizardBrowser.Typing.Kind) {
        guard kind == .nextStep else { return }
        guard let goal = goals.selected, goalPage(goal.id)?.next != nil else { return say("nothing asks you here") }
        goals.wizard.typing = WizardBrowser.Typing(kind: kind, text: "")
        textInputActive = true
    }

    /// Typing that belongs to the goal's page; false for the wizard's own.
    func submitSplitTyping(_ kind: WizardBrowser.Typing.Kind, _ text: String) -> Bool {
        guard kind == .nextStep else { return false }
        guard !text.isEmpty else { return true }
        answerNextStep(text: text)
        return true
    }

    // MARK: The goal's page

    /// The goal's page with a board: for a goal split in the wizard, or one whose swarm has an approved plan. Nil
    /// keeps the overview as it was.
    func goalPage(_ goal: String) -> GoalPage? {
        if isFixture, goal == SplitFixtures.complexID,
           goals.wizard.wizard(of: goal)?.finished == true
        {
            return SplitFixtures.page(now: Clock.now)
        }
        let wizard = goals.wizard.wizard(of: goal)
        let board = goals.board.flatMap { $0.swarm.goal == goal ? $0 : nil }
        var draft: SplitDraft
        if let split = wizard?.split, split.drafted, wizard?.completed.contains(.split) == true {
            draft = split
        } else if let board, !runTasks(board).isEmpty {
            draft = SplitDraft(parts: GoalPage.parts(runTasks(board), workers: board.swarm.workers))
            draft.lead = board.swarm.settings.lead
        } else {
            return nil
        }
        var states: [String: PartState] = [:]
        if let board {
            let schedule = swarmSchedule(board)
            // A Thorough goal's parts with an open PR show as under review.
            let facts = board.swarm.settings.care == .thorough ? swarmFacts(board, tasks: runTasks(board)) : [:]
            for part in draft.active {
                let live = liveWorker(on: part.id)
                let map = SwarmMap.state(
                    schedule?.states[part.id], worker: live.flatMap { runStates[$0.paneID] },
                    stuck: stuckSignal(part.id, board: board)?.strong == true
                )
                var prOpen = false
                if case .open? = facts[part.id]?.pr { prOpen = true }
                states[part.id] = PartState.of(
                    schedule?.states[part.id] == nil ? nil : map, startedAt: live?.startedAt, minutes: part.minutes,
                    now: Clock.now
                ).reviewing(prOpen: prOpen, care: board.swarm.settings.care)
            }
        }
        let numbers = splitNumbers(draft)
        let done = draft.active.count { states[$0.id]?.isDone == true }
        let spent = board.map { SwarmUsageRollup.of($0.swarm, now: Clock.now).dollars }
        return GoalPage(
            draft: draft, states: states, startedAt: board?.swarm.runningAt, now: Clock.now,
            journey: GoalJourney.of(
                wizard: wizard, done: done, total: draft.active.count, swarm: board?.swarm,
                goalDone: goals.snapshot.goal(goal)?.status == .done
            ),
            next: board.flatMap { GoalNextStep.from($0.steering, numbers: numbers) }, spent: spent
        )
    }

    /// Whether the overview under the cursor is a page with a board.
    var pageShows: Bool {
        view == .goals && goals.pane == .overview && goals.sub == .board && goals.wizard.open == nil
            && goals.selected.map { goalPage($0.id) != nil } == true
    }

    func movePage(_ direction: String) {
        guard pageShows, let goal = goals.selected, let page = goalPage(goal.id),
              goals.wizard.pagePart != nil || ["h", "l"].contains(direction)
        else {
            let fallback = ["h": "pane.left", "l": "pane.right", "j": "row.next", "k": "row.prev"][direction]
            if let fallback { perform(CommandInvocation(name: fallback)) }
            return
        }
        let rows = splitRowsOnPage(page).map(\.id)
        goals.wizard.pagePart = SplitCursor.move(
            from: goals.wizard.pagePart, direction, schedule: page.schedule, rows: rows
        )
    }

    func splitRowsOnPage(_ page: GoalPage) -> [FleetAgent] {
        if goals.wizard.fleet.isEmpty, isFixture { refreshFleet() }
        return splitRows(page.draft)
    }

    func foldPage(_ inward: Bool) {
        guard pageShows, goals.wizard.pagePart != nil else {
            if inward { perform(CommandInvocation(name: "overlay.close")) } else {
                perform(CommandInvocation(name: "goal.open"))
            }
            return
        }
        if inward {
            if goals.wizard.pageFolded { goals.wizard.pageFolded = false } else { goals.wizard.pagePart = nil }
        } else {
            goals.wizard.pageFolded.toggle()
        }
    }

    /// `page.steer`: the running part's worker, in its tab (its live helper, where steering happens).
    func steerPagePart() {
        guard let id = goals.wizard.pagePart else { return say("no part here: h l pick one") }
        if isFixture { return say("steering opens its worker; nothing runs in the fake world") }
        // A helper worker: its helper, in a split, where its steer box is.
        if let live = liveWorker(on: id), live.paneID.hasPrefix("helper:") {
            view = .watch
            return openHelper(String(live.paneID.dropFirst("helper:".count)))
        }
        guard let live = liveWorker(on: id),
              let index = layouts[live.sessionID]?.tabs.firstIndex(where: { $0.id == live.tabID })
        else { return say("nothing works on it now") }
        select(sessionID: live.sessionID)
        selectTab(index)
    }

    func answerNextStep(option: Int) {
        guard let goal = goals.selected, let next = goalPage(goal.id)?.next,
              next.options.indices.contains(option - 1)
        else { return say("no option \(option)") }
        answerNextStep(text: next.options[option - 1])
    }

    func answerNextStep(text: String) {
        guard let goal = goals.selected, let next = goalPage(goal.id)?.next else { return }
        guard let question = next.question else { return say("answered “\(text)” (the fake world keeps no answers)") }
        answerSwarm([text], question: question)
    }
}

// MARK: The fake world

extension AppModel {
    /// Shots: the complex goal's page while it builds.
    func loadSplitFixture(_: SplitFixture) {
        guard isFixture else { return }
        let id = SplitFixtures.complexID
        let wizard = SplitFixtures.started(id, now: Clock.now)
        goals.loadWizardFixture(SplitFixtures.goal(id, now: Clock.now), wizard: wizard)
        refreshFleet()
        view = .goals
        goals.point(to: id)
        goals.wizard.resetCursors()
        goals.wizard.open = nil
        goals.show(.overview)
        updateScope()
    }

    enum SplitFixture {
        case page
    }
}
