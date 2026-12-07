import AppKit
import Foundation
import HeedCore

/// The new-goal wizard (`goal.wizard`, and `n` in Goals): its three stages here (Plan, Done when; Getting it done in
/// `AppModel+GoalGo`), and the TL;DR (`goal.tldr`). The pure parts are in HeedCore (`GoalWizard`, `PlanTalk`,
/// `PlanReadiness`, `WizardPrompt`, `DoneDraft`, `TLDRInputs`); this runs the model calls off the main actor and saves
/// the wizard after every change, so leaving and coming back resumes it.
extension AppModel {
    /// Handles the wizard's and the TL;DR's commands; false for any other.
    func performWizard(_ command: CommandInvocation) -> Bool {
        let words = command.arguments
        switch command.name {
        case "goal.wizard": openWizard(words)
        case "goal.tldr": toggleTLDR()
        case "wizard.leave": leaveWizard()
        case "wizard.discard": confirmDiscard()
        case "wizard.next": wizardNext()
        case "wizard.keep": keepPlanning()
        case "wizard.step": showWizardStage(words.first ?? "next")
        case "wizard.row": goals.wizard.moveRow(Int(words.first ?? "") ?? 1)
        case "wizard.pick": wizardPick(Int(words.first ?? "") ?? 1)
        case "wizard.answer": beginWizardTyping()
        case "wizard.expand": expandPlanItem()
        case "wizard.raw": goals.wizard.raw.toggle()
        case "wizard.invite": invitePlanReviewer(words)
        case "wizard.invite.pick": pickInvite()
        case "wizard.add": beginLine(editing: false)
        case "wizard.edit": beginLine(editing: true)
        case "wizard.remove": removeLine()
        case "wizard.use": useReplacement()
        case "wizard.define": defineCriterion(words.first.flatMap(Int.init))
        case "wizard.handoff.edit": editHandoff()
        case "tldr.copy": copyTLDR()
        case "tldr.act": actOnTLDR()
        default: return false
        }
        updateScope()
        return true
    }

    // MARK: Opening and leaving

    /// `goal.wizard [goal]`: the goal's wizard (the one under the cursor without a word), made at Plan when it has
    /// none, else where it was left.
    func openWizard(_ words: [String]) {
        let query = words.joined(separator: " ")
        let goal = query.isEmpty ? goals.selected : goals.snapshot.find(query)
        guard let goal else {
            return say(query.isEmpty ? "no goal here: n makes one" : "no goal \(query): :goal.wizard ⇥ lists them")
        }
        startWizard(goal.id, firstMessage: nil)
    }

    /// The goal's wizard shows; a new one starts with `firstMessage` (the ask, in your words) and heed's first
    /// question.
    func startWizard(_ goal: String, firstMessage: String?) {
        view = .goals
        goals.point(to: goal)
        let now = Clock.now
        let known = goals.wizard.wizard(of: goal)
        let doc = goals.snapshot.docs[goal]
        goals.run { ops in
            var wizard = try await ops.startWizard(goal: goal, now: now)
            if wizard.plan.turns.isEmpty {
                let ask = firstMessage ?? [doc?.title, doc?.goal].compactMap(\.self).filter { !$0.isEmpty }
                    .joined(separator: ": ")
                wizard.plan.answer(ask)
                try await ops.save(wizard: wizard)
            }
            return wizard
        } done: { [weak self] result in
            guard let self else { return }
            switch result {
            case let .success(wizard):
                goals.wizard.set(known ?? wizard)
                goals.wizard.open = goal
                goals.wizard.resetCursors()
                updateScope()
                observeTutorNow()
                continueWizard(goal)
            case let .failure(error): say("no wizard: \(error)")
            }
        }
    }

    /// `goal.open` on a goal whose wizard is not finished: back into it. False when there is none.
    func resumeWizardIfUnfinished() -> Bool {
        guard view == .goals, goals.focus == .goals, let goal = goals.selected, goals.wizard.unfinished(goal.id)
        else { return false }
        startWizard(goal.id, firstMessage: nil)
        return true
    }

    /// `wizard.leave`: back to the goals list; the wizard keeps its place.
    func leaveWizard() {
        guard let goal = goals.wizard.open else { return }
        goals.wizard.open = nil
        goals.wizard.resetCursors()
        textInputActive = false
        let step = goals.wizard.wizard(of: goal)?.step.title ?? ""
        say("the wizard waits at \(step): ↩ on the goal or :goal.wizard comes back")
    }

    /// `wizard.discard`: asks, saying what will happen: a goal nothing is attached to is deleted for good, any other
    /// is archived (`a` in the Goals list brings it back).
    func confirmDiscard() {
        guard let goal = goals.wizard.open else { return }
        let title = goals.snapshot.goal(goal)?.title ?? goal
        let facts = GoalDiscard(goal: goal, in: goals.snapshot, wizard: goals.wizard.wizard(of: goal))
        let deleting = facts.outcome == .delete
        let now = Clock.now
        ask(Confirmation(
            title: deleting ? "Delete \(title)?" : "Archive \(title)?",
            lines: deleting
                ? ["deletes the goal, its wizard and its GOAL.md for good: it has nothing attached"]
                : [
                    "archives the goal: it has \(facts.attached) attached",
                    "a brings it back in the Goals list",
                ],
            accept: deleting ? "Delete" : "Archive", destructive: deleting
        ) { [weak self] in
            guard let self else { return }
            // A plan turn running stops, and nothing it brings back is written to the goal.
            let (allowed, running) = goals.wizard.activity[goal, default: .idle].discard()
            guard allowed else { return say("\(title) is being discarded") }
            if let running {
                goals.wizard.planTurns.removeValue(forKey: running)?.cancel()
                busy(goal, nil)
            }
            goals.run { ops in
                // Refused when the store would now do something else than the dialog said.
                try await ops.discard(goal: goal, expecting: facts.outcome, now: now)
            } done: { [weak self] result in
                guard let self else { return }
                switch result {
                case let .success(outcome):
                    goals.wizard.activity[goal] = nil
                    goals.wizard.open = nil
                    goals.wizard.resetCursors()
                    textInputActive = false
                    updateScope()
                    say(outcome == .delete ? "\(title) deleted" : "\(title) archived: a brings it back")
                case let .failure(error):
                    goals.wizard.activity[goal]?.discardFailed()
                    say("not discarded: \(error)")
                }
            }
        })
    }

    /// What the stage that shows needs and has not had: the planner's next question, the done-when draft, the split.
    func continueWizard(_ goal: String) {
        guard let wizard = goals.wizard.wizard(of: goal), goals.wizard.busy[goal] == nil else { return }
        switch wizard.stage {
        case .plan: if wizard.plan.open == nil, !wizard.completedStages.contains(.plan) { runPlanTurn(goal) }
        case .doneWhen: if !wizard.criteria.drafted { draftDone(goal) }
        case .gettingItDone:
            refreshFleet()
            if wizard.split?.drafted != true { runSplit(goal) }
        }
    }

    func change(_ goal: String, _ edit: (inout GoalWizard) -> Void) {
        guard var wizard = goals.wizard.wizard(of: goal) else { return }
        edit(&wizard)
        wizard.updatedAt = Clock.now
        goals.wizard.set(wizard)
        let saved = wizard
        goals.run { ops in try await ops.save(wizard: saved) }
        observeTutorNow()
    }

    func busy(_ goal: String, _ what: String?) {
        goals.wizard.busy[goal] = what
        if what != nil { goals.wizard.problem[goal] = nil }
    }

    func failed(_ goal: String, _ error: Error) {
        busy(goal, nil)
        let text = "\(error)"
        goals.wizard.problem[goal] = text
        say(text)
    }

    /// The step's calls through heed's model calls; scripted in the fake world.
    var wizardCalls: WizardCalls {
        if isFixture { return WizardCalls(run: WizardFixtures.calls) }
        return WizardCalls { [weak self] request in
            guard let self else { throw LLMError.disabled }
            return try await runLLM(request)
        }
    }

    /// The big model's turns: your default agent on its strongest model, headless and read-only; scripted in the fake
    /// world.
    private func planTalker() -> PlanTalker? {
        if isFixture {
            return PlanTalker(agent: "claude", command: "claude", model: "opus", exec: WizardFixtures.planner)
        }
        let name = settings.defaultAgent
        guard let agent = settings.agent(name) else { return nil }
        let model = PlanTalk.strongest(agent: name)
        return PlanTalker(
            agent: name, command: agent.command, model: model, prices: config.usage.prices,
            exec: headlessExec(caller: "goals.wizard.plan")
        )
    }

    /// Runs a headless agent command (arguments, stdin, working directory) off the main actor and returns its stdout:
    /// the run `PlanTalker` is given, shared with the session panel's strong look.
    func headlessExec(caller: String) -> PlanTalker.Exec {
        { arguments, stdin, directory in
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("heed-plan-\(UUID().uuidString)")
            try stdin.write(to: file, atomically: true, encoding: .utf8)
            defer { try? FileManager.default.removeItem(at: file) }
            let (path, pathVariable) = await ToolLocator.shared.executable(arguments[0])
            let result = try await ProcessRunner.run(
                path ?? arguments[0], Array(arguments.dropFirst()), in: directory,
                environment: ["PATH": pathVariable], timeout: .seconds(Int64(PlanTalk.timeout)), input: file,
                caller: caller
            )
            guard result.succeeded || !result.stdout.isEmpty else {
                throw LLMOutputError(result.stderr.split(whereSeparator: \.isNewline).first.map(String.init)
                    ?? "exit \(result.status)")
            }
            return result.stdout
        }
    }

    /// The folders the planner reads: the goal's sessions' worktrees, and the repos the ask names.
    func planRepos(_ goal: String) -> [String] {
        let linked = goals.snapshot.links(of: goal).compactMap { link in
            sessions.first { $0.id == link.target && $0.host == nil }
        }
        .flatMap(\.worktreePaths)
        let doc = goals.snapshot.docs[goal]
        let ask = goals.wizard.wizard(of: goal)?.plan.turns.first?.text ?? ""
        let text = [doc?.title ?? "", doc?.goal ?? "", ask].joined(separator: " ")
        let records = repos.filter(\.location.isLocal).map { (slug: $0.repo.slug, path: $0.path) }
        return PlanTalk.repos(text: text, linked: linked, records: records)
    }

    // MARK: Step 1, Plan

    /// One turn: the planner reads the conversation (and the repos), asks its next question and updates the plan; the
    /// plan is saved as a GOAL.md version; a cheap call scores the meters.
    func runPlanTurn(_ goal: String) {
        guard let wizard = goals.wizard.wizard(of: goal), let talker = planTalker() else {
            return say("no default agent to plan with: Settings › Agents")
        }
        let title = goals.snapshot.goal(goal)?.title ?? goal
        let statement = goals.snapshot.docs[goal]?.goal ?? ""
        let repos = planRepos(goal)
        let conversation = wizard.plan
        let handoff = SessionHandoff.read(from: goals.snapshot.docs[goal])?.promptText
        guard let turn = goals.wizard.activity[goal, default: .idle].think() else { return }
        busy(goal, "heed is thinking")
        goals.wizard.planTurns[turn] = Task {
            defer { goals.wizard.planTurns[turn] = nil }
            do {
                let result = try await talker.turn(
                    title: title, statement: statement, conversation: conversation, repos: repos, handoff: handoff
                )
                // Discarded meanwhile: nothing is written to the goal.
                guard goals.wizard.activity[goal]?.thought(turn) == true else { return }
                await planTurnDone(goal, result)
            } catch {
                guard goals.wizard.activity[goal]?.thought(turn) == true else { return }
                failed(goal, error)
            }
        }
    }

    private func planTurnDone(_ goal: String, _ result: PlanTurnResult) async {
        let reply = result.reply
        var plan = reply.plan
        if plan.title.isEmpty { plan.title = goals.snapshot.goal(goal)?.title ?? goal }
        let doc = plan.apply(to: goals.snapshot.docs[goal] ?? GoalDoc(title: plan.title))
        let now = Clock.now
        let saved = await withCheckedContinuation { continuation in
            goals.run { ops in
                try await ops.save(goal: goal, doc: doc, note: "plan", author: .heed, now: now)?.number
            } done: { result in
                continuation.resume(returning: (try? result.get()) ?? nil)
            }
        }
        guard goals.wizard.activity[goal] != .discarding else { return }
        change(goal) { wizard in
            wizard.plan.turns.append(PlanTurn(
                role: .heed, text: reply.question, options: reply.options, model: result.cost.model
            ))
            wizard.plan.add(plan, goalVersion: saved)
            wizard.spent(result.cost)
        }
        busy(goal, nil)
        if reply.complete { say("heed thinks the plan is complete enough: ⌘↩ moves on") }
        scorePlan(goal)
        reviewPlanRound(goal)
    }

    private func scorePlan(_ goal: String) {
        guard let wizard = goals.wizard.wizard(of: goal), let plan = wizard.plan.current else { return }
        let calls = wizardCalls
        let turns = wizard.plan.turns
        Task {
            guard let (completeness, cost) = try? await calls.score(plan: plan, turns: turns) else { return }
            change(goal) { wizard in
                wizard.plan.completeness = completeness
                wizard.spent(cost)
            }
        }
    }

    /// `wizard.pick n`: Plan answers the planner's question with option n; Done when answers its question the same
    /// way, else highlights replacement n.
    func wizardPick(_ number: Int) {
        guard let goal = goals.wizard.open, let wizard = goals.wizard.current else { return }
        switch wizard.stage {
        case .plan:
            guard goals.wizard.busy[goal] == nil else { return say("heed is still thinking") }
            var picked = wizard.plan
            guard let text = picked.pick(number - 1) else { return say("no option \(number) to pick") }
            // The planner's reviewer question: "Invite both" takes its suggestions.
            if text.lowercased().hasPrefix("invite") {
                for suggestion in wizard.plan.current?.reviewers ?? [] {
                    invite(goal, kind: suggestion.kind)
                }
            }
            change(goal) { $0.plan = picked }
            runPlanTurn(goal)
        case .doneWhen:
            if let last = wizard.doneTurns?.last, last.role == .heed, !last.options.isEmpty, last.picked.isEmpty,
               last.options.indices.contains(number - 1)
            {
                let text = last.options[number - 1]
                change(goal) { wizard in
                    guard var turns = wizard.doneTurns, !turns.isEmpty else { return }
                    turns[turns.count - 1].picked = [number - 1]
                    wizard.doneTurns = turns
                }
                if text.lowercased().hasPrefix("looks right") { return wizardNext() }
                if text.lowercased().hasPrefix("add") { return beginWizardTyping() }
                return sayToDoneWhen(goal, text)
            }
            let count = wizard.criteria.replacements(for: goals.wizard.row)?.count ?? 0
            guard number >= 1, number <= count else { return say("no replacement \(number)") }
            goals.wizard.pick = number - 1
        case .gettingItDone:
            break
        }
    }

    /// `wizard.handoff.edit`: the session's handoff is GOAL.md's Handoff section, so GOAL.md opens in its editor; the
    /// wizard waits where it is, and the planner reads whatever you save on its next turn.
    func editHandoff() {
        guard let wizard = goals.wizard.current,
              SessionHandoff.read(from: goals.snapshot.docs[wizard.goal]) != nil
        else {
            return say("no handoff on this goal")
        }
        leaveWizard()
        editGoal()
    }

    /// `wizard.answer`: type to the planner (Plan, and Done when).
    func beginWizardTyping() {
        guard let wizard = goals.wizard.current else { return }
        switch wizard.stage {
        case .plan: goals.wizard.typing = WizardBrowser.Typing(kind: .answer)
        case .doneWhen: goals.wizard.typing = WizardBrowser.Typing(kind: .doneChat)
        case .gettingItDone: return
        }
        textInputActive = true
    }

    /// `wizard.add` and `wizard.edit`: a line of the done-when, typed.
    func beginLine(editing: Bool) {
        guard let wizard = goals.wizard.current, wizard.stage == .doneWhen else { return }
        var text = ""
        if editing {
            let lines = wizard.criteria.criteria
            guard lines.indices.contains(goals.wizard.row) else { return say("no line here") }
            text = lines[goals.wizard.row].text
        }
        goals.wizard.typing = WizardBrowser.Typing(kind: editing ? .editLine : .addLine, text: text)
        textInputActive = true
    }

    /// Keys while something is typed in the wizard: ↩ or ⌘↩ sends, ⎋ leaves it.
    func answerWizardText(_ stroke: KeyStroke) -> Bool {
        guard goals.wizard.typing != nil else { return false }
        switch stroke {
        case .escape:
            goals.wizard.typing = nil
            goals.wizard.itemEditing = nil
            textInputActive = false
        case KeyStroke("CR", .command), KeyStroke("CR"): submitWizardTyping()
        default: return false
        }
        return true
    }

    func submitWizardTyping() {
        guard let typing = goals.wizard.typing else { return }
        let text = typing.text.trimmingCharacters(in: .whitespacesAndNewlines)
        goals.wizard.typing = nil
        textInputActive = false
        if typing.kind == .itemEdit, let id = goals.wizard.itemEditing {
            submitItemEdit(id, text)
            return updateScope()
        }
        if submitSplitTyping(typing.kind, text) { return updateScope() }
        if submitGoTyping(typing.kind, text) { return updateScope() }
        guard let goal = goals.wizard.open else { return }
        switch typing.kind {
        case .answer:
            guard !text.isEmpty else { return }
            if ["good enough", "enough", "done", "continue"].contains(text.lowercased()) { return wizardNext() }
            change(goal) { $0.plan.answer(text) }
            runPlanTurn(goal)
        case .doneChat:
            guard !text.isEmpty else { return }
            sayToDoneWhen(goal, text)
        case .addLine:
            guard !text.isEmpty else { return }
            change(goal) { $0.criteria.criteria.append(DoneCriterion(text)) }
            goals.wizard.row = max((goals.wizard.current?.criteria.criteria.count ?? 1) - 1, 0)
            fetchReplacements(goal)
        case .editLine:
            guard !text.isEmpty else { return }
            let row = goals.wizard.row
            change(goal) { wizard in
                guard wizard.criteria.criteria.indices.contains(row) else { return }
                wizard.criteria.replace(row, with: text)
            }
        case .tracker, .nextStep, .itemEdit:
            break
        }
        updateScope()
    }

    // MARK: ⌘↩

    /// `wizard.next`: Plan's Continue (or Start anyway), Done when's Continue; on Getting it done it launches.
    func wizardNext() {
        guard let goal = goals.wizard.open, let wizard = goals.wizard.current else { return }
        guard goals.wizard.busy[goal] == nil else { return say("\(goals.wizard.busy[goal] ?? "busy")…") }
        switch wizard.stage {
        case .plan:
            guard wizard.plan.current != nil else { return say("no plan yet: answer heed's question first") }
            advance(goal)
        case .doneWhen:
            guard wizard.criteria.drafted else { return draftDone(goal) }
            writeDoneWhen(goal)
            advance(goal)
        case .gettingItDone:
            startGoal()
        }
    }

    /// `wizard.keep`: another round with the planner: it reads the plan again and asks what is left.
    func keepPlanning() {
        guard let goal = goals.wizard.open, let wizard = goals.wizard.current, wizard.stage == .plan else { return }
        guard goals.wizard.busy[goal] == nil else { return say("heed is still thinking") }
        if wizard.plan.open != nil { return beginWizardTyping() }
        change(goal) { $0.plan.answer("Keep going: what would make this plan better?") }
        runPlanTurn(goal)
    }

    private func advance(_ goal: String) {
        change(goal) { $0.finishStage(at: Clock.now) }
        goals.wizard.resetCursors()
        continueWizard(goal)
    }

    /// `wizard.step <prev|next|plan|done|go>`: a stage already reached.
    func showWizardStage(_ word: String) {
        guard let goal = goals.wizard.open, let wizard = goals.wizard.current else { return }
        let target: WizardStage? = switch word.lowercased() {
        case "prev": wizard.stage.previous
        case "next": wizard.stage.next
        default: WizardStage(word: word)
        }
        guard let target, target <= wizard.reachStage else { return say("not there yet: ⌘↩ moves on") }
        if target != wizard.stage { change(goal) { $0.showStage(target, at: Clock.now) } }
        goals.wizard.resetCursors()
        continueWizard(goal)
    }

    /// The reviewers' lines, the plan's scores and the readiness of the plan that shows: what the Plan stage draws.
    func planReadiness(_ wizard: GoalWizard) -> PlanReadiness {
        let goal = wizard.goal
        let quality = goals.qualities[goal]
        let scores = PlanScores.scores(
            wizard.plan.current ?? WizardPlan(title: ""), objections: planObjections(goal), reviewed: planReviewed(goal)
        )
        return PlanReadiness.of(
            plan: wizard.plan.current, working: goals.wizard.busy[goal] != nil, completeness: wizard.plan.completeness,
            plannerComplete: wizard.plan.open == nil, scores: scores, lenses: quality?.lenses ?? []
        )
    }

    /// The objections of the reviewers reading the plan (the plan critic's, with the items they name).
    func planObjections(_ goal: String) -> [Objection] {
        (goals.qualities[goal]?.reviewers ?? []).filter { $0.config.kind == .planCritic }.flatMap(\.objections)
    }

    /// A review of the plan came back: items without an objection are a clean 10.
    func planReviewed(_ goal: String) -> Bool {
        (goals.qualities[goal]?.reviewers ?? []).contains { $0.config.kind == .planCritic && $0.lastReview != nil }
    }

    // MARK: Plan items and reviewers

    /// `wizard.expand`: the plan item under the cursor opens (again: folds).
    func expandPlanItem() {
        guard let wizard = goals.wizard.current, wizard.stage == .plan else { return }
        let items = wizard.plan.current?.itemsOrSteps ?? []
        guard items.indices.contains(goals.wizard.row) else { return say("no item here") }
        let id = items[goals.wizard.row].id
        if goals.wizard.expanded.contains(id) {
            goals.wizard.expanded.remove(id)
        } else {
            goals.wizard.expanded.insert(id)
        }
    }

    /// `wizard.invite [reviewer]`: the picker, or that reviewer straight on (at most three).
    func invitePlanReviewer(_ words: [String]) {
        guard let goal = goals.wizard.open, let wizard = goals.wizard.current, wizard.stage == .plan else { return }
        let invited = wizard.invited ?? []
        if goals.wizard.inviting != nil, words.isEmpty {
            goals.wizard.inviting = nil
            return
        }
        guard PlanReviewerLine.canInvite(invited) else { return say("three reviewers are on the plan already") }
        let offered = PlanReviewerLine.offered(invited: invited, suggestions: wizard.plan.current?.reviewers ?? [])
        if words.isEmpty {
            guard !offered.isEmpty else { return say("every reviewer heed has is on the plan") }
            goals.wizard.inviting = offered
            goals.wizard.inviteRow = 0
            return
        }
        let name = words.joined(separator: " ").lowercased().filter(\.isLetter)
        guard let kind = offered.first(where: {
            $0.rawValue.filter(\.isLetter) == name || $0.title.lowercased().filter(\.isLetter) == name
        }) else { return say("no reviewer \(words.joined(separator: " ")) to invite") }
        invite(goal, kind: kind)
    }

    func pickInvite() {
        guard let goal = goals.wizard.open, let offered = goals.wizard.inviting,
              offered.indices.contains(goals.wizard.inviteRow)
        else { return }
        goals.wizard.inviting = nil
        invite(goal, kind: offered[goals.wizard.inviteRow])
    }

    func invite(_ goal: String, kind: ReviewerKind) {
        guard PlanReviewerLine.canInvite(goals.wizard.wizard(of: goal)?.invited ?? []) else {
            return say("three reviewers are on the plan already")
        }
        change(goal) { wizard in
            var invited = wizard.invited ?? []
            if !invited.contains(kind) { invited.append(kind) }
            wizard.invited = invited
        }
        say("\(kind.title) reads the plan")
        // The round that follows seats the reviewer and starts it; the fake world has no round, so it seats it here.
        if isFixture || tutor != nil {
            let now = Clock.now
            let table = config.goals.bars
            goals.run { ops in
                try await ops.spawn(ReviewerConfig(id: kind.rawValue, kind: kind), goal: goal, now: now, table: table)
            }
        } else {
            reviewPlanRound(goal, only: kind)
        }
    }

    // MARK: Step 3, Done looks like

    func draftDone(_ goal: String) {
        guard let wizard = goals.wizard.wizard(of: goal), let plan = wizard.plan.current else { return }
        let calls = wizardCalls
        let version = wizard.plan.versions.last?.number
        busy(goal, "heed drafts what done looks like")
        Task {
            do {
                let (draft, cost) = try await calls.draftDone(plan: plan, version: version)
                change(goal) { wizard in
                    wizard.criteria = draft
                    if draft.notTheGoal.isEmpty { wizard.criteria.notTheGoal = plan.outOfScope }
                    if wizard.doneTurns?.isEmpty ?? true {
                        wizard.doneTurns = [PlanTurn(
                            role: .heed,
                            text: "The plan is agreed. Here is what I think must be true when it is done, and what is "
                                + "out of scope. Anything to add?",
                            options: ["Looks right", "Add one"], model: cost.model
                        )]
                    }
                    wizard.spent(cost)
                }
                busy(goal, nil)
                fetchReplacements(goal)
            } catch {
                failed(goal, error)
            }
        }
    }

    /// What you said to the planner on Done when: it changes the lines and answers in a sentence.
    func sayToDoneWhen(_ goal: String, _ text: String) {
        guard let wizard = goals.wizard.wizard(of: goal), let plan = wizard.plan.current else { return }
        guard goals.wizard.busy[goal] == nil else { return say("heed is still thinking") }
        let calls = wizardCalls
        let draft = wizard.criteria
        change(goal) { $0.doneTurns = ($0.doneTurns ?? []) + [PlanTurn(role: .you, text: text)] }
        busy(goal, "checking the lines can be tested")
        Task {
            do {
                let (revised, reply, cost) = try await calls.reviseDone(draft, message: text, plan: plan)
                change(goal) { wizard in
                    wizard.criteria = revised
                    wizard.doneTurns = (wizard.doneTurns ?? []) + [PlanTurn(
                        role: .heed,
                        text: reply,
                        model: cost.model
                    )]
                    wizard.spent(cost)
                }
                busy(goal, nil)
                fetchReplacements(goal)
            } catch {
                failed(goal, error)
            }
        }
    }

    /// `wizard.remove`: the line under the cursor goes.
    func removeLine() {
        guard let goal = goals.wizard.open, let wizard = goals.wizard.current, wizard.stage == .doneWhen else { return }
        let row = goals.wizard.row
        guard wizard.criteria.criteria.indices.contains(row) else { return say("no line here") }
        change(goal) { $0.criteria.drop(row) }
        goals.wizard.row = min(row, max((goals.wizard.current?.criteria.criteria.count ?? 1) - 1, 0))
    }

    /// Measurable replacements for every criterion nothing checks yet, once each.
    private func fetchReplacements(_ goal: String) {
        guard let wizard = goals.wizard.wizard(of: goal), let plan = wizard.plan.current else { return }
        let calls = wizardCalls
        for (index, criterion) in wizard.criteria.criteria.enumerated()
            where criterion.check.kind == .none && wizard.criteria.replacements(for: index) == nil
        {
            Task {
                guard let (options, cost) = try? await calls.replacements(for: criterion.text, plan: plan)
                else { return }
                change(goal) { wizard in
                    guard wizard.criteria.criteria.indices.contains(index),
                          wizard.criteria.criteria[index].text == criterion.text
                    else { return }
                    wizard.criteria.set(replacements: options, for: index)
                    wizard.spent(cost)
                }
            }
        }
    }

    /// `wizard.use`: the criterion under the cursor becomes the highlighted replacement ("drop it: …" drops it).
    func useReplacement() {
        guard let goal = goals.wizard.open, let wizard = goals.wizard.current, wizard.stage == .doneWhen else { return }
        let row = goals.wizard.row
        guard let options = wizard.criteria.replacements(for: row), options.indices.contains(goals.wizard.pick) else {
            return say("nothing to use here: a criterion nothing checks gets replacements")
        }
        let chosen = options[goals.wizard.pick]
        change(goal) { wizard in
            if chosen.lowercased().hasPrefix("drop it") {
                wizard.criteria.drop(row)
            } else {
                wizard.criteria.replace(row, with: chosen)
            }
        }
        goals.wizard.pick = 0
        goals.wizard.row = min(row, max((goals.wizard.current?.criteria.criteria.count ?? 1) - 1, 0))
    }

    /// `wizard.define [n]`: "define it with an agent". Until heed opens an agent beside the step for this, the plan's
    /// read-only agent reads the repos and proposes checks it could run; they join the criterion's replacements.
    func defineCriterion(_ number: Int?) {
        guard let goal = goals.wizard.open, let wizard = goals.wizard.current else { return }
        if wizard.stage != .doneWhen {
            change(goal) { $0.showStage(.doneWhen, at: Clock.now) }
            goals.wizard.tldr = nil
        }
        let index = number.map { $0 - 1 } ?? goals.wizard.row
        guard let fresh = goals.wizard.current, fresh.criteria.criteria.indices.contains(index),
              let talker = planTalker()
        else { return say("no criterion \(number.map(String.init) ?? "") to define") }
        goals.wizard.row = index
        let criterion = fresh.criteria.criteria[index].text
        let title = goals.snapshot.goal(goal)?.title ?? goal
        var conversation = fresh.plan
        conversation.answer(
            "Propose how to check this criterion with something you can run in these repos (a test, a CI step or a "
                + "command): \"\(criterion)\". Ask which one as your question; give each as an option."
        )
        let repos = planRepos(goal)
        busy(goal, "an agent reads the repo for a check")
        Task {
            do {
                let result = try await talker.turn(
                    title: title, statement: "", conversation: conversation, repos: repos
                )
                change(goal) { wizard in
                    let known = wizard.criteria.replacements(for: index) ?? []
                    wizard.criteria.set(replacements: Array((result.reply.options + known).prefix(4)), for: index)
                    var cost = result.cost
                    cost.step = .done
                    wizard.spent(cost)
                }
                goals.wizard.pick = 0
                busy(goal, nil)
            } catch {
                failed(goal, error)
            }
        }
    }

    /// The criteria into GOAL.md's Done when, as a new version.
    private func writeDoneWhen(_ goal: String) {
        guard let draft = goals.wizard.wizard(of: goal)?.criteria else { return }
        let doc = draft.apply(to: goals.snapshot.docs[goal] ?? GoalDoc(title: goal))
        let now = Clock.now
        goals.run { ops in
            try await ops.save(goal: goal, doc: doc, note: "done looks like", author: .heed, now: now)
        }
    }

    // MARK: TL;DR

    /// The goal the TL;DR is of: the wizard's, else the one under the cursor.
    private var tldrGoal: String? { goals.wizard.open ?? (view == .goals ? goals.selected?.id : nil) }

    /// What a TL;DR is written from; a goal that never went through the wizard is read from its GOAL.md.
    func tldrInputs(_ goal: String) -> TLDRInputs {
        let doc = goals.snapshot.docs[goal]
        let version = goals.snapshot.goal(goal)?.version ?? 1
        if let wizard = goals.wizard.wizard(of: goal) {
            return TLDRInputs.build(
                wizard, doc: doc, goalVersion: version, care: carePlan(goal), fleet: goals.wizard.fleet,
                now: goStartedAt(goal) ?? Clock.now
            )
        }
        var loose = GoalWizard(goal: goal, at: .distantPast)
        if let doc {
            loose.plan.add(WizardPlan.read(doc), goalVersion: version)
            loose.criteria.criteria = doc.doneWhen.map(DoneDraft.read)
        }
        // Its open points have nowhere to act yet: the wizard has not seen the goal.
        var inputs = TLDRInputs.build(loose, doc: doc, goalVersion: version)
        inputs.open = inputs.open.map { WizardOpenPoint($0.text) }
        return inputs
    }

    /// The TL;DR that shows: the cached one while it is fresh, else heed's own while the model writes.
    func shownTLDR(_ goal: String) -> WizardTLDR {
        let inputs = tldrInputs(goal)
        if var cached = goals.wizard.wizard(of: goal)?.tldr ?? goals.wizard.looseTLDRs[goal],
           cached.fresh(for: inputs)
        {
            // Where it's going is heed's numbers, from now: never the cached ones.
            cached.going = inputs.going
            return cached
        }
        return WizardTLDR.plain(inputs, at: Clock.now)
    }

    /// `goal.tldr`: opens the TL;DR (again, or ⎋: closes it). Written by a cheap model when what it is written from
    /// changed since it was last.
    func toggleTLDR() {
        if goals.wizard.tldr != nil {
            goals.wizard.tldr = nil
            return
        }
        guard let goal = tldrGoal else { return say("no goal here") }
        goals.wizard.tldr = goal
        let inputs = tldrInputs(goal)
        let seen = inputs.seen
        if goals.wizard.wizard(of: goal) != nil {
            if goals.wizard.wizard(of: goal)?.tldrSeen != seen { change(goal) { $0.tldrSeen = seen } }
        } else {
            goals.wizard.looseSeen[goal] = seen
        }
        let cached = goals.wizard.wizard(of: goal)?.tldr ?? goals.wizard.looseTLDRs[goal]
        guard cached?.fresh(for: inputs) != true, !goals.wizard.writing.contains(goal) else { return }
        let calls = wizardCalls
        goals.wizard.writing.insert(goal)
        Task {
            let now = Clock.now
            let written = await (try? calls.tldr(inputs, now: now))?.0 ?? WizardTLDR.plain(inputs, at: now)
            goals.wizard.writing.remove(goal)
            if goals.wizard.wizard(of: goal) != nil {
                change(goal) { $0.tldr = written }
            } else {
                goals.wizard.looseTLDRs[goal] = written
            }
        }
    }

    /// The TL;DR's entry for a goal: nil until there is something to summarise, else its news and open points.
    func tldrBadge(_ goal: String) -> TLDRBadge? {
        let wizard = goals.wizard.wizard(of: goal)
        guard TLDRInputs.available(wizard, doc: goals.snapshot.docs[goal]) else { return nil }
        return tldrInputs(goal).badge(since: wizard?.tldrSeen ?? goals.wizard.looseSeen[goal])
    }

    /// `tldr.copy`: the TL;DR as markdown on the clipboard.
    func copyTLDR() {
        guard let goal = goals.wizard.tldr else { return }
        let tldr = shownTLDR(goal)
        let title = tldrInputs(goal).title
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(tldr.markdown(title: title), forType: .string)
        say("TL;DR copied as markdown")
    }

    /// `tldr.act`: the first open point's action (define a criterion, back to the panel or the plan).
    func actOnTLDR() {
        guard let goal = goals.wizard.tldr else { return }
        guard let action = shownTLDR(goal).open.compactMap(\.action).first else { return say("nothing open to act on") }
        goals.wizard.tldr = nil
        if goals.wizard.open != goal { startWizard(goal, firstMessage: nil) }
        let (name, arguments) = action.command
        perform(CommandInvocation(name: name, arguments: arguments))
    }

    // MARK: The fake world

    /// Shots: the designs' goal in the wizard at `step`, open.
    /// A goal made from a session with a handoff, at the Plan step: its card above the planner's first question.
    func loadHandoffFixture() {
        guard isFixture, let handoff = WizardFixtures.handoff else { return }
        var fixture = WizardFixtures.goal()
        let doc = handoff.apply(to: GoalDoc.parse(fixture.versions[0].text))
        fixture.versions[0].text = doc.render()
        goals.loadWizardFixture(fixture, wizard: WizardFixtures.handoffWizard())
        var snapshot = goals.snapshot
        snapshot.docs[fixture.goal.id] = doc
        goals.apply(snapshot)
        view = .goals
        goals.point(to: fixture.goal.id)
        goals.wizard.open = fixture.goal.id
        goals.wizard.resetCursors()
        updateScope()
    }

    func loadWizardFixture(_ stage: WizardStage) {
        guard isFixture else { return }
        let fixture = WizardFixtures.goal()
        var wizard = WizardFixtures.wizard(stage: stage)
        if stage == .gettingItDone { wizard.tldr = nil }
        goals.loadWizardFixture(fixture, wizard: wizard)
        goals.loadQuality(WizardFixtures.goalID, WizardFixtures.reviewerRecords())
        view = .goals
        goals.point(to: fixture.goal.id)
        goals.wizard.open = fixture.goal.id
        goals.wizard.resetCursors()
        goals.wizard.fleet = SplitFixtures.fleet(now: Clock.now)
        goals.wizard.records = SplitFixtures.records
        updateScope()
    }

    /// Shots: the plan's quality under the bar (the prompt says Not ready yet, and offers Start anyway).
    func loadWizardNotReady() {
        guard isFixture, let goal = goals.wizard.open, var wizard = goals.wizard.wizard(of: goal) else { return }
        wizard.plan.completeness = Completeness([
            .scope: 90,
            .constraints: 82,
            .risks: 40,
            .audience: 80,
            .outOfScope: 88,
        ])
        goals.wizard.set(wizard)
    }

    /// Shots: Getting it done with Track on GitHub on.
    func loadWizardTracking() {
        guard isFixture, let goal = goals.wizard.open, var wizard = goals.wizard.wizard(of: goal) else { return }
        wizard.gettingItDone = GettingItDone(tracking: GoalTracking(on: true, repo: "acme/docs-planning"))
        goals.wizard.set(wizard)
    }
}
