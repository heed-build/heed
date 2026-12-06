import Foundation
@testable import HeedCore
import Testing

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func board() -> SwarmBoard {
    let tasks = [
        SwarmTask(
            id: "g/a",
            title: "Resolve targets",
            phase: "Foundation",
            owner: GoalItem.Owner(agent: "claude"),
            estimate: 60
        ),
        SwarmTask(id: "g/b", title: "Redirects", phase: "Build", owner: GoalItem.Owner(agent: "codex"), estimate: 120),
        SwarmTask(id: "g/c", title: "Validator", phase: "Build", estimate: 60, after: ["g/b"]),
        SwarmTask(id: "g/d", title: "Docs", phase: "Verify", owner: GoalItem.Owner(agent: "claude"), estimate: 30),
    ]
    var run = GoalSwarm(
        id: "g/swarm-1", goal: "g", number: 1, status: .running, settings: SwarmSettings(), plan: 2, approved: 2,
        startedAt: t0, runningAt: t0
    )
    run.workers = [SwarmWorker(
        id: "w-b", task: "g/b", owner: GoalItem.Owner(agent: "codex"), host: "s", repo: "acme/engine", branch: "b",
        base: "main", worktree: "/tmp/b", startedAt: t0
    )]
    let version = SwarmPlanVersion(swarm: run.id, goal: "g", number: 2, at: t0, author: .lead, note: "", tasks: tasks)
    return SwarmBoard(swarm: run, versions: [version])
}

private let states: [String: SwarmTaskStatus] = [
    "g/a": SwarmTaskStatus(.done), "g/b": SwarmTaskStatus(.working), "g/c": SwarmTaskStatus(.waiting, "after 2"),
    "g/d": SwarmTaskStatus(.waiting),
]

struct GoalRunningTests {
    // MARK: Header

    @Test func theHeaderStatusSaysTheStateTheAgentsAndHowLong() {
        let running = GoalHeaderStatus(phase: .running, agents: 3, elapsed: 7 * 3600 + 40 * 60, needYou: 0)
        #expect(running.text == "running · 3 agents · 7h 40m")
        #expect(running.chip == nil)
        // A goal that needs you is still running: the word stays, the chip says what waits.
        let asking = GoalHeaderStatus(phase: .needsYou, agents: 1, elapsed: 3600, needYou: 1)
        #expect(asking.text == "running · 1 agent · 1h")
        #expect(asking.chip == "1 needs you")
        #expect(GoalHeaderStatus(phase: .needsYou, agents: 2, elapsed: 60, needYou: 3).chip == "3 need you")
        // Nobody is at work when it is stalled, failed or paused: the agents leave the line.
        #expect(GoalHeaderStatus(phase: .stalled, agents: 2, elapsed: 90 * 60, needYou: 0).text == "stalled · 1h 30m")
        #expect(GoalHeaderStatus(phase: .paused, agents: 0, elapsed: nil, needYou: 0).text == "paused")
    }

    @Test func durationsKeepTheTwoBiggestUnits() {
        #expect(GoalHeaderStatus.duration(10) == "1m")
        #expect(GoalHeaderStatus.duration(45 * 60) == "45m")
        #expect(GoalHeaderStatus.duration(2 * 3600) == "2h")
        #expect(GoalHeaderStatus.duration(26 * 3600) == "1d 2h")
        #expect(GoalHeaderStatus.duration(48 * 3600) == "2d")
    }

    @Test func theSubPagesAreLeadBoardPlanEachWithItsOwnCommand() {
        #expect(GoalSubPage.allCases.map(\.title) == ["Lead", "Board", "Plan"])
        for page in GoalSubPage.allCases {
            #expect(Commands.spec(page.command) != nil, "\(page.command)")
        }
    }

    // MARK: The state screens

    @Test func aRunningOrAskingGoalHasNoNoticeBecauseTheChatIsThePage() {
        for phase in [GoalPhase.running, .needsYou, .planning, .archived] {
            #expect(GoalStateNotice.of(phase, line: "") == nil, "\(phase)")
        }
    }

    @Test func aStalledGoalSaysWhatStalledAndOffersTheRetryFirst() throws {
        let notice = try #require(GoalStateNotice.of(.stalled, line: "quiet for 74 min", stalledPart: "g/b"))
        #expect(notice.message.contains("quiet for 74 min"))
        let first = try #require(notice.actions.first)
        #expect(first.command == "swarm.task.retry" && first.arguments == ["g/b"] && first.primary)
        #expect(notice.actions.filter(\.primary).count == 1)
        // Without a part that stopped there is nothing to retry; the lead is the way on.
        let none = try #require(GoalStateNotice.of(.stalled, line: "nothing left can move"))
        #expect(!none.actions.contains { $0.command == "swarm.task.retry" })
        #expect(none.actions.contains { $0.command == "goal.lead" })
    }

    @Test func aFailedGoalWithALostLeadOffersToRestartIt() throws {
        let lost = try #require(GoalStateNotice.of(.failed, line: "the lead was lost", leadLost: true))
        #expect(lost.actions.map(\.command) == ["lead.restart", "lead.terminal", "goal.doc"])
        #expect(lost.actions[0].primary && lost.actions.filter(\.primary).count == 1)
        let stopped = try #require(GoalStateNotice.of(.failed, line: "stopped with the done-when unmet"))
        #expect(stopped.actions.first?.command == "swarm.followup")
        #expect(!stopped.actions.contains { $0.command == "lead.restart" })
    }

    @Test func aPausedGoalResumesWithTheSameCommandThatPausedIt() throws {
        let paused = try #require(GoalStateNotice.of(.paused, line: "paused by you"))
        #expect(paused.actions.first?.command == "swarm.pause" && paused.actions.first?.label == "Resume")
    }

    @Test func aDoneGoalOpensItsSummaryWhenThereIsOneAndAlwaysClosesTheGoal() throws {
        let with = try #require(GoalStateNotice.of(.done, line: "", summary: true))
        #expect(with.actions.map(\.label) == ["Open the summary", "Close the goal"])
        #expect(with.actions[0].primary && !with.actions[1].primary)
        let without = try #require(GoalStateNotice.of(.done, line: "", summary: false))
        #expect(without.actions.map(\.label) == ["Close the goal"] && without.actions[0].primary)
    }

    @Test func everyActionOfEveryNoticeIsANamedCommand() {
        for phase in GoalPhase.allCases {
            for lost in [true, false] {
                for notice in [GoalStateNotice.of(phase, line: "x", leadLost: lost, stalledPart: "g/a", summary: true)]
                    .compactMap(\.self)
                {
                    for action in notice.actions {
                        #expect(Commands.spec(action.command) != nil, "\(phase): \(action.command)")
                    }
                }
            }
        }
    }

    // MARK: The board's parts list

    @Test func partsAreGroupedWorkingPlannedDoneAndEachOnce() {
        let rail = GoalRailModel.build(board: board(), states: states, doc: nil, now: t0)
        let groups = BoardGroups.of(rail.plan.parts).groups
        #expect(groups.map(\.group) == [.working, .planned, .done])
        #expect(groups.map { $0.parts.map(\.id) } == [["g/b"], ["g/c", "g/d"], ["g/a"]])
        #expect(groups.flatMap(\.parts).count == rail.plan.parts.count)
        // A PR open and a stalled worker are still at work, not planned.
        var other = states
        other["g/c"] = SwarmTaskStatus(.stalled)
        other["g/d"] = SwarmTaskStatus(.pr)
        let again = BoardGroups.of(GoalRailModel.build(board: board(), states: other, doc: nil, now: t0).plan.parts)
        #expect(again.groups.map(\.group) == [.working, .done])
        // Empty groups are left out.
        #expect(BoardGroups.of([]).groups.isEmpty)
    }

    // MARK: What the rail adds

    @Test func thePlanCarriesItsPhasesTheirCountsAndTheHoursLeft() {
        let rail = GoalRailModel.build(board: board(), states: states, doc: nil, now: t0)
        #expect(rail.plan.phases.map(\.name) == ["Foundation", "Build", "Verify"])
        #expect(rail.plan.phases.map(\.done) == [1, 0, 0] && rail.plan.phases.map(\.total) == [1, 2, 1])
        #expect(rail.plan.currentPhase == "Build")
        #expect(rail.plan.phaseLine == "Foundation ✓  Build 0/2  Verify 0/1")
        // The sum of the estimates of what is not done: 120 + 60 + 30 minutes.
        #expect(abs(rail.plan.hoursLeft - 3.5) < 1e-9)
    }

    @Test func aPartKnowsWhatItWaitsForAndWhenItEnds() throws {
        let rail = GoalRailModel.build(board: board(), states: states, doc: nil, now: t0 + 3600)
        let validator = try #require(rail.plan.parts.first { $0.id == "g/c" })
        #expect(validator.after == [rail.plan.parts[1].number] && validator.estimate == 60)
        #expect(PartWords.waits(validator) == "waits for \(rail.plan.parts[1].number)")
        #expect(PartWords.eta(minutes: 60) == "~60 min" && PartWords.eta(minutes: 150) == "~2.5 h")
        #expect(PartWords.eta(minutes: nil) == nil)
        // 60 of 120 minutes in: an hour left on the part at work.
        #expect(abs(rail.working[0].hoursLeft - 1) < 1e-9)
    }

    @Test func aFilterDimsTheOutlineInsteadOfDroppingParts() {
        let rail = GoalRailModel.build(board: board(), states: states, doc: nil, now: t0)
        #expect(rail.dimmed(query: "valid") == ["g/a", "g/b", "g/d"])
        #expect(rail.dimmed(query: "").isEmpty)
        #expect(rail.dimmed(query: "", agents: ["claude"]) == ["g/b"])
        // What the rail's own rows show is the filtered list; the outline keeps every part.
        #expect(rail.filtered(query: "valid").plan.parts.map(\.id) == ["g/c"])
        #expect(rail.filtered(query: "valid").plan.total == 4)
    }
}
