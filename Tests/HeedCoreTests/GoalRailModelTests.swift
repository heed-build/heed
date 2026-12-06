import Foundation
@testable import HeedCore
import Testing

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func worker(_ task: String, agent: String, started: Double) -> SwarmWorker {
    SwarmWorker(
        id: "w-\(task)", task: task, owner: GoalItem.Owner(agent: agent), host: "s", repo: "acme/engine", branch: "b",
        base: "main", worktree: "/tmp/\(task)", startedAt: t0.addingTimeInterval(started * 60)
    )
}

private func board() -> SwarmBoard {
    let tasks = [
        SwarmTask(
            id: "g/a",
            title: "Resolve targets",
            phase: "Build",
            owner: GoalItem.Owner(agent: "claude"),
            estimate: 60
        ),
        SwarmTask(id: "g/b", title: "Redirects", phase: "Build", owner: GoalItem.Owner(agent: "codex"), estimate: 120),
        SwarmTask(id: "g/c", title: "Validator", phase: "Build", estimate: 60, after: ["g/b"]),
        SwarmTask(id: "g/d", title: "Docs", phase: "Verify", owner: GoalItem.Owner(agent: "claude")),
    ]
    var run = GoalSwarm(
        id: "g/swarm-1", goal: "g", number: 1, status: .running, settings: SwarmSettings(), plan: 2, approved: 2,
        startedAt: t0, runningAt: t0
    )
    run.workers = [worker("g/b", agent: "codex", started: 10)]
    let version = SwarmPlanVersion(swarm: run.id, goal: "g", number: 2, at: t0, author: .lead, note: "", tasks: tasks)
    return SwarmBoard(swarm: run, versions: [version])
}

private let states: [String: SwarmTaskStatus] = [
    "g/a": SwarmTaskStatus(.done), "g/b": SwarmTaskStatus(.working), "g/c": SwarmTaskStatus(.waiting, "after 2"),
    "g/d": SwarmTaskStatus(.pr, "#12 draft"),
]

struct GoalRailModelTests {
    @Test func theRailHasWhatIsAtWorkThePlanBarAndTheAgents() {
        let rail = GoalRailModel.build(
            board: board(), states: states, stuck: ["g/b"], doc: nil, now: t0.addingTimeInterval(70 * 60)
        )
        #expect(rail.working.count == 1)
        let row = rail.working[0]
        #expect(row.id == "g/b" && row.agent == "codex" && row.stuck && row.number == "1.2")
        // 60 minutes into a 120-minute part: half, and never full while it works.
        #expect(abs(row.progress - 0.5) < 1e-9)
        let late = GoalRailModel.build(board: board(), states: states, doc: nil, now: t0.addingTimeInterval(1000 * 60))
        #expect(late.working[0].progress == 0.95)
        #expect(rail.plan.total == 4 && rail.plan.version == 2)
        #expect(rail.plan.done == 1 && rail.plan.working == 1 && rail.plan.waiting == 1 && rail.plan.landed == 1)
        #expect(rail.plan.parts.map(\.state) == [.done, .working, .waiting, .pr])
        #expect(rail.agents == ["claude", "codex"])
    }

    @Test func pullRequestsAreCardsOfTheirPartWithTheirStateInAWord() {
        var facts: [String: SwarmTaskFacts] = [:]
        let ref = PullRef(slug: "acme/engine#12")!
        facts["g/d"] = SwarmTaskFacts(pr: .open(number: 12, branch: "b", checks: .failing), ref: ref)
        facts["g/a"] = SwarmTaskFacts(pr: .merged(number: 9), ref: PullRef(slug: "acme/engine#9"))
        let rail = GoalRailModel.build(board: board(), states: states, facts: facts, doc: nil, now: t0)
        #expect(rail.pulls.map(\.state) == ["merged", "checks failing"])
        #expect(rail.pulls.map(\.part) == ["1.1", "2.1"])
        #expect(GoalRailModel.state(of: SwarmTaskFacts(pr: .open(number: 1, branch: "b", checks: .passing))) == "green")
        #expect(GoalRailModel.state(of: SwarmTaskFacts(pr: .open(number: 1, branch: "b", checks: .draft))) == "draft")
        #expect(GoalRailModel.state(of: SwarmTaskFacts()) == "no PR")
    }

    @Test func howCloseCarriesTheCriteriaTheScoreAndTheLenses() {
        var doc = GoalDoc(title: "G")
        doc.doneWhen = [GoalDoc.Criterion("a", met: true), GoalDoc.Criterion("b", met: false)]
        let lens = GoalScore.Lens(lens: .code, bar: 7, score: 8)
        let rail = GoalRailModel.build(
            board: board(), states: states, doc: doc, lenses: [lens], score: GoalScore(value: 6, basis: "x"), now: t0
        )
        #expect(rail.close.criteriaMet == 1 && rail.close.criteriaTotal == 2)
        #expect(rail.close.lenses == [lens] && rail.close.score?.value == 6)
    }

    @Test func filteringHidesRowsNotTheBar() {
        let facts = ["g/d": SwarmTaskFacts(pr: .merged(number: 1), ref: PullRef(slug: "acme/engine#1"))]
        let rail = GoalRailModel.build(board: board(), states: states, facts: facts, doc: nil, now: t0)
        let codexOnly = rail.filtered(query: "", agents: ["codex"])
        #expect(codexOnly.plan.parts.map(\.id) == ["g/b", "g/c"])
        #expect(codexOnly.working.count == 1 && codexOnly.pulls.isEmpty)
        // The bar still counts the whole plan.
        #expect(codexOnly.plan.total == 4 && codexOnly.plan.done == 1)
        #expect(rail.filtered(query: "redir").plan.parts.map(\.id) == ["g/b"])
        #expect(rail.filtered(query: "1.1").plan.parts.map(\.id) == ["g/a"])
        #expect(rail.filtered(query: "CLAUDE").plan.parts.map(\.id) == ["g/a", "g/d"])
        #expect(rail.filtered(query: "  ") == rail)
        #expect(rail.filtered(query: "", agents: ["claude", "codex"]).plan.parts.count == 4)
    }

    // MARK: The sync line

    private func mirror() -> GoalMirrorState {
        func issue(_ number: Int, open: Bool) -> MirroredIssue {
            MirroredIssue(number: number, id: Int64(number), title: "t", body: "", open: open, attached: true)
        }
        return GoalMirrorState(
            on: true, repo: "acme/docs-planning", meta: issue(2850, open: true),
            items: ["g/a": issue(2851, open: false), "g/b": issue(2852, open: true), "g/c": issue(2853, open: false)],
            syncedAt: t0
        )
    }

    @Test func theSyncLineNamesTheTrackerTheMetaIssueTheClosedSubIssuesAndTheLastSync() {
        let now = t0.addingTimeInterval(4 * 60)
        let rail = GoalRailModel.build(board: board(), states: states, doc: nil, mirror: mirror(), now: now)
        let sync = rail.sync
        #expect(sync?.text == "docs-planning #2850 · 2/3 sub-issues closed · synced 4m ago")
        #expect(sync?.alert == nil && sync?.meta == 2850)
        var none = mirror()
        none.subIssues = .none
        let metaOnly = GoalRailModel.build(board: board(), states: states, doc: nil, mirror: none, now: now).sync
        #expect(metaOnly?.text == "docs-planning #2850 · synced 4m ago")
    }

    @Test func pendingWritesAndErrorsAreTheAmberPartAndOffHasNoLine() {
        var state = mirror()
        state.pending = 3
        #expect(GoalRailModel.sync(state, tasks: [], now: t0)?.alert == "3 writes waiting for the next sync")
        state.pending = 1
        #expect(GoalRailModel.sync(state, tasks: [], now: t0)?.alert == "1 write waiting for the next sync")
        state.error = "HTTP 502"
        #expect(GoalRailModel.sync(state, tasks: [], now: t0)?.alert == "HTTP 502")
        state.on = false
        #expect(GoalRailModel.sync(state, tasks: [], now: t0) == nil)
        #expect(GoalRailModel.sync(.off, tasks: [], now: t0) == nil)
        var fresh = mirror()
        fresh.syncedAt = nil
        #expect(GoalRailModel.sync(fresh, tasks: [], now: t0)?.text.hasSuffix("not synced yet") == true)
        let hours = GoalRailModel.Sync.ago(3 * 3600)
        #expect(hours == "3h ago" && GoalRailModel.Sync.ago(10) == "just now" && GoalRailModel.Sync
            .ago(2 * 86400) == "2d ago")
    }
}
