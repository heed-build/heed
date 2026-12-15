import Foundation
import HeedCore

/// Goals as the delete and empty-state shots need them, laid over the fake world: a goal with no plan and nothing on
/// it, one with sessions, a source and a GitHub tracker but no plan, and an archived one with a history, items, a
/// session and a GitHub issue. Plain domain values, in the in-memory store once the fake world is in it.
extension GoalsBrowser {
    static let emptyGoal = "search-ranks-exact-titles-first"
    static let busyGoal = ItemSourceFixtures.reviewGoal
    static let archivedGoal = "try-a-second-theme"

    func loadGoalDeleteFixture() {
        loadSourcesFixture()
        let now = Clock.now
        func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }

        var empty = GoalDoc.new(
            title: "Search ranks exact titles first",
            statement: "A search for a page's exact title puts that page first, ahead of pages that only mention it."
        )
        empty.doneWhen = [
            GoalDoc.Criterion("an exact title match is the first result"),
            GoalDoc.Criterion("the ranking is covered by the search tests"),
        ]
        empty.notTheGoal = ["A new search engine", "Typo tolerance"]
        let emptyGoal = HeedGoal(id: Self.emptyGoal, title: empty.title, createdAt: ago(20), updatedAt: ago(20))

        var theme = GoalDoc.new(
            title: "Try a second theme", statement: "Find out whether the docs can ship a second, lighter theme."
        )
        theme.doneWhen = [GoalDoc.Criterion("a spike of the second theme builds")]
        var themeGoal = HeedGoal(
            id: Self.archivedGoal, title: theme.title, status: .archived, createdAt: ago(40 * 24), updatedAt: ago(30),
            version: 3
        )
        themeGoal.tracker = GoalTracker(repo: "acme/planning", metaIssue: 231)
        func item(_ slug: String, _ title: String, issue: Int) -> GoalItem {
            GoalItem(
                id: "\(themeGoal.id)/\(slug)", goal: themeGoal.id, title: title, kind: .work, source: .you,
                createdAt: ago(38 * 24), issueNumber: issue
            )
        }
        let archived = GoalFixture(
            goal: themeGoal,
            versions: (1 ... 3).map {
                GoalVersion(
                    goal: themeGoal.id,
                    number: $0,
                    at: ago(Double(40 - $0 * 4) * 24),
                    text: theme.render(),
                    note: "edited"
                )
            },
            links: [GoalLink(goal: themeGoal.id, kind: .session, target: "s7", at: ago(36 * 24))],
            items: [
                item("tokens", "Colour tokens for light", issue: 232),
                item("spike", "Spike the layout", issue: 233),
            ]
        )
        let fixtures = [
            GoalFixture(
                goal: emptyGoal,
                versions: [GoalVersion(
                    goal: emptyGoal.id,
                    number: 1,
                    at: ago(20),
                    text: empty.render(),
                    note: "created"
                )],
                links: []
            ),
            archived,
        ]

        var fresh = snapshot
        let added = GoalFixtures.snapshot(fixtures)
        fresh.goals = (fresh.goals + added.goals).sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
        // The busy goal: a tracker and a source on a goal that has a session on it and no plan.
        if let index = fresh.goals.firstIndex(where: { $0.id == Self.busyGoal }) {
            fresh.goals[index].tracker = GoalTracker(repo: "acme/planning", metaIssue: nil)
        }
        fresh.items += added.items
        fresh.links += added.links
        fresh.docs.merge(added.docs) { _, new in new }
        fresh.links.append(GoalLink(goal: Self.busyGoal, kind: .session, target: "s5", at: ago(6)))
        apply(fresh)
        guard let ops else { return }
        let load = fixtureLoad
        let before = adopting
        adopting = Task {
            await load?.value
            await before?.value
            try? await ops.adopt(fixtures)
            if let snapshot = try? await ops.snapshot() { apply(snapshot) }
        }
    }
}

extension AppModel {
    /// The goals laid in, and the cursor on `goal` once the store has them (the list reorders when it does).
    func loadGoalDeleteFixture(open goal: String) {
        guard isFixture else { return }
        goals.loadGoalDeleteFixture()
        let adopting = goals.adopting
        recallPending = Task { [weak self] in
            await adopting?.value
            await self?.goals.fixtureLoad?.value
            self?.openGoalFixture(goal)
        }
    }
}
