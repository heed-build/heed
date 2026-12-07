import Foundation
import HeedCore

/// The running goal's Plan page lists the plan's items, which open in place as they do in the wizard; changing an
/// item's
/// description splits it again. Only the parts of the item that have not started are replaced, the confirmation says
/// what the change does to the finish and the spend (the numbers an added task shows), and a part that has started is
/// never touched.
extension AppModel {
    /// The items of the plan the goal was started from.
    func planItems(of goal: String) -> [PlanItem] {
        goals.wizard.wizard(of: goal)?.plan.current?.itemsOrSteps ?? []
    }

    /// The tasks that have started: a worker has had them, or they are done.
    func startedTasks(_ board: SwarmBoard) -> Set<String> {
        let states = swarmSchedule(board)?.states ?? [:]
        let done = board.tasks.filter { states[$0.id]?.state == .done }.map(\.id)
        return Set(board.swarm.workers.map(\.task)).union(done)
    }

    /// `item.expand <id>`: the item opens in place (again: folds).
    func expandRunningItem(_ id: String?) {
        guard let id else { return }
        if goals.wizard.expanded.contains(id) {
            goals.wizard.expanded.remove(id)
        } else {
            goals.wizard.expanded.insert(id)
        }
    }

    /// `item.edit <id>`: the item's description is typed over; ↩ splits it again, ⎋ leaves it.
    func beginItemEdit(_ id: String?) {
        guard let goal = goals.selected, let board = goals.board, board.swarm.goal == goal.id,
              let item = planItems(of: goal.id).first(where: { $0.id == id })
        else { return say("no plan item here") }
        if let refusal = ItemResplit.check(
            item: item.id, title: item.title, tasks: runTasks(board), started: startedTasks(board)
        ) { return say("\(refusal)") }
        goals.wizard.expanded.insert(item.id)
        goals.wizard.itemEditing = item.id
        goals.wizard.typing = WizardBrowser.Typing(kind: .itemEdit, text: item.summary)
        textInputActive = true
    }

    /// ↩ on the typed description: the item splits again, and the confirmation says what that does.
    func submitItemEdit(_ id: String, _ text: String) {
        goals.wizard.itemEditing = nil
        guard let goal = goals.selected, let board = goals.board, board.swarm.goal == goal.id,
              let wizard = goals.wizard.wizard(of: goal.id), var plan = wizard.plan.current,
              let index = plan.itemsOrSteps.firstIndex(where: { $0.id == id })
        else { return }
        if plan.items.isEmpty { plan.items = plan.itemsOrSteps }
        var item = plan.itemsOrSteps[index]
        guard !text.isEmpty, text != item.summary else { return }
        item.summary = text
        plan.items[index] = item
        guard !isFixture else { return say("the fake world makes no model calls") }
        let tasks = runTasks(board)
        let started = startedTasks(board)
        let states = swarmSchedule(board)?.states ?? [:]
        let done = Set(tasks.filter { states[$0.id]?.state == .done }.map(\.id))
        let kept = ItemResplit.parts(of: id, in: tasks).filter { started.contains($0.id) }
        let calls = wizardCalls
        let swarm = board.swarm.id
        let autonomy = board.swarm.settings.autonomy
        let rate = agentRate(board)
        let goalID = goal.id
        let title = item.title
        busy(goalID, "heed splits \(title) again")
        Task {
            do {
                let (parts, cost) = try await calls.resplit(
                    item: item, plan: plan, started: kept.map { SplitPart(task: $0) }, goal: goalID
                )
                busy(goalID, nil)
                change(goalID) { $0.spent(cost) }
                switch ItemResplit.apply(
                    item: id, title: title, new: parts.map(\.task), to: tasks, done: done, started: started,
                    autonomy: autonomy, dollarsPerHour: rate
                ) {
                case let .failure(refusal): say("\(refusal)")
                case let .success(outcome):
                    confirmResplit(
                        goal: goalID, swarm: swarm, plan: plan, item: item, outcome: outcome, kept: kept
                    )
                }
            } catch {
                busy(goalID, nil)
                say("\(title) was not split again: \(error)")
            }
        }
    }

    private func confirmResplit(
        goal: String, swarm: String, plan: WizardPlan, item: PlanItem, outcome: ItemResplit.Outcome, kept: [SwarmTask]
    ) {
        let now = Clock.now
        ask(Confirmation(
            title: "Split \(item.title) again?",
            lines: [outcome.text] + outcome.preview.lines,
            kept: kept.map { "\($0.title): it has started, so it stays as it is" },
            accept: "Split it again", destructive: false
        ) { [weak self] in
            guard let self else { return }
            let doc = plan.apply(to: goals.snapshot.docs[goal] ?? GoalDoc(title: plan.title))
            goals.run { ops in
                _ = try await ops.save(goal: goal, doc: doc, note: "plan item changed", author: .you, now: now)
                return try await ops.changePlan(
                    swarm: swarm, tasks: outcome.tasks, kind: .edit, text: outcome.text, now: now
                )
            } done: { [weak self] result in
                guard let self else { return }
                switch result {
                case .success:
                    change(goal) { wizard in
                        wizard.plan.add(plan, goalVersion: goals.snapshot.goal(goal)?.version)
                    }
                    say("\(item.title) is split again: \(outcome.text)")
                case let .failure(error): say("\(error)")
                }
            }
        })
    }
}
