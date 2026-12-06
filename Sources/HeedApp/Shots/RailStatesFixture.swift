import HeedCore

/// The Goals list with a goal in each of the eight states (`GoalPhaseFixtures`), as plain domain values: shots of the
/// rail
/// quiet, dense, with a group folded and with the rail collapsed all read from this one world.
extension AppModel {
    func loadRailStatesFixture(dense: Bool = false, fold: GoalPhase? = nil, shut: Bool = false) {
        guard isFixture else { return }
        let now = Clock.now
        let titles: [GoalPhase: [(String, Int, Int, Double?)]] = [
            .needsYou: [("Anchors survive page moves", 8, 3, 7.4), ("Docs build under two minutes", 6, 4, 8.1)],
            .running: [("Link checker covers assemblies", 12, 5, 6.2), ("Redirects for retired pages", 5, 1, nil)],
            .planning: [("Search ranks exact titles first", 0, 0, nil)],
            .stalled: [("Sample site keeps its anchors", 7, 2, 5.1)],
            .failed: [("Move the changelog into the repo", 4, 1, 3.4)],
            .paused: [("Split the editor rules package", 9, 4, 6.8)],
            .done: [("Cross-link validator in CI", 6, 6, 9.2)],
            .archived: [("Try a second theme", 0, 0, nil)],
        ]
        var goalsList: [HeedGoal] = []
        var glances: [String: GoalGlance] = [:]
        var index = 0
        for phase in GoalPhase.allCases {
            for (title, total, done, score) in titles[phase] ?? [] {
                index += 1
                var goal = GoalPhaseFixtures.goal(phase, now: now)
                goal.id = "rail-\(index)"
                goal.title = title
                goal.score = score
                goal.createdAt = now.addingTimeInterval(-Double(index) * 7200)
                goal.updatedAt = now.addingTimeInterval(-Double(index) * 1800)
                var glance = GoalGlance(goal: goal, facts: GoalPhaseFixtures.facts(phase, now: now))
                glance.total = total
                glance.done = done
                goalsList.append(goal)
                glances[goal.id] = glance
            }
        }
        goals.apply(GoalSnapshot(goals: goalsList))
        goals.describe = { goal in
            let glance = glances[goal.id] ?? GoalGlance(goal: goal, facts: .init(now: now))
            return GoalsListView.Entry(goal: goal, glance: glance, repo: "docs-toolkit")
        }
        goals.listView.rows = dense ? .dense : .quiet
        goals.refilter()
        view = .goals
        if let fold {
            perform(CommandInvocation(
                name: "rail.toggle",
                arguments: [RailCollapse.groupKey(rail: "goals", group: fold.rawValue)]
            ))
        }
        if shut { perform(CommandInvocation(name: "rail.toggle", arguments: ["goals"])) }
        updateScope()
    }
}

extension AppModel {
    /// Goals with the cursor on a goal's page: what a shot starts from, whatever order the list is in.
    func openGoalFixture(_ id: String) {
        guard isFixture else { return }
        view = .goals
        goals.point(to: id)
        goals.show(.overview)
        updateScope()
    }
}
