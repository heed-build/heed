import Foundation
import HeedCore

/// The Goals list rail: each goal's glance (its phase, the line that says why, parts done, confidence, repo) built from
/// what the app knows, and the commands of the controls bar. The grouping, sorting and filtering are HeedCore's
/// (`GoalsListView`); the rail draws what `goals.sections` says.
extension AppModel {
    func performGoalsList(_ command: CommandInvocation) -> Bool {
        let word = command.arguments.first ?? ""
        var view = goals.listView
        let control: GoalsListView.Control
        switch command.name {
        case "goals.group": control = .group
        case "goals.sort": control = .sort
        case "goals.show": control = .show
        case "goals.rows": control = .rows
        case "goals.fold":
            foldGoalsGroup()
            return true
        default: return false
        }
        if word.isEmpty {
            view.next(control)
        } else if !view.set(control, to: word) {
            say("\(control.title.lowercased()): \(Self.choices(control))")
            return true
        }
        goals.listView = view
        say("goals: \(control.title.lowercased()) \(view.value(control).lowercased())")
        return true
    }

    private static func choices(_ control: GoalsListView.Control) -> String {
        switch control {
        case .group: GoalsListView.Grouping.allCases.map(\.rawValue).joined(separator: ", ")
        case .sort: GoalsListView.Sort.allCases.map(\.rawValue).joined(separator: ", ")
        case .show: "all, needs, running"
        case .rows: "quiet, dense"
        }
    }

    /// `goals.fold` (`za`): the group the cursor's goal is in, folded or opened.
    private func foldGoalsGroup() {
        guard view == .goals, let goal = goals.selected,
              let section = goals.sections.first(where: { $0.entries.contains { $0.id == goal.id } }),
              goals.listView.grouping != .none
        else { return say("no group to fold here") }
        perform(CommandInvocation(
            name: "rail.toggle", arguments: [RailCollapse.groupKey(rail: "goals", group: section.key)]
        ))
    }

    /// The folded groups of the Goals list.
    var foldedGoalGroups: Set<String> {
        Set(goals.sections.map(\.key).filter { isRailGroupFolded(rail: "goals", group: $0) })
    }

    /// Wires the list's pieces to the app: how a goal is described, and opening a folded group the cursor lands in.
    func connectGoalsList() {
        goals.describe = { [weak self] goal in
            guard let self else { return GoalsListView.Entry(
                goal: goal,
                glance: GoalGlance(goal: goal, facts: .init(now: Clock.now))
            ) }
            return goalEntry(goal)
        }
        goals.reveal = { [weak self] entry in
            guard let self, goals.listView.grouping != .none else { return }
            let key = goals.sections.first { $0.entries.contains { $0.id == entry.id } }?.key
            if let key, isRailGroupFolded(rail: "goals", group: key) {
                perform(CommandInvocation(
                    name: "rail.toggle", arguments: [RailCollapse.groupKey(rail: "goals", group: key)]
                ))
            }
        }
    }

    /// A goal as the list shows it. The glance reads the swarm's board and the task states heed already has; a goal
    /// still in the wizard is planning, one with sessions and no swarm runs by hand.
    func goalEntry(_ goal: HeedGoal) -> GoalsListView.Entry {
        let swarms = goals.snapshot.swarms(of: goal.id)
        let swarm = goals.snapshot.activeSwarm(of: goal.id) ?? swarms.last
        var board = swarm.flatMap { goals.boards[$0.id] }
        if let swarm { board?.swarm = swarm }
        let tasks = board.map { runTasks($0) } ?? []
        let states = board.flatMap { swarmSchedule($0)?.states } ?? [:]
        let wizard = goals.wizard.wizard(of: goal.id)
        let working = !goals.snapshot.links(of: goal.id).isEmpty && !(wizard.map { !$0.finished } ?? false)
        let facts = GoalPhaseFacts.build(
            goal: goal, board: board, states: states, wizard: wizard, doc: goals.snapshot.docs[goal.id],
            hasWork: working, now: Clock.now
        )
        var glance = GoalGlance(goal: goal, facts: facts, states: states, tasks: tasks)
        // A shot of the goal's page in a state (stalled, paused...) shows that state in the list as well.
        if isFixture, let phase = fixturePhase, goals.board?.swarm.goal == goal.id {
            glance.phase = phase
            glance.line = GoalGlance(goal: goal, facts: GoalPhaseFixtures.facts(phase)).line
        }
        let repo = isFixture ? Self.fixtureRepo(goal.id) : goalRepoSlugs(goal.id).first
            .flatMap { $0.split(separator: "/").last.map(String.init) }
        return GoalsListView.Entry(goal: goal, glance: glance, repo: repo)
    }

    /// The fake world's goals each have a repo, so Group by Repo shows something.
    private static func fixtureRepo(_ goal: String) -> String? {
        let hash = goal.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 1000 }
        return ["docs-toolkit", "mermaider", "docs-website"][hash % 3]
    }
}
