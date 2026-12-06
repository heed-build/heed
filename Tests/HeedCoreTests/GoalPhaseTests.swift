import Foundation
@testable import HeedCore
import Testing

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let goal = HeedGoal(id: "g", title: "Faster builds", createdAt: t0)

private func swarm(
    _ status: GoalSwarm.Status, approved: Int? = 1, runningAt: Date? = t0, held: SwarmLimit? = nil
) -> GoalSwarm {
    GoalSwarm(
        id: "g/swarm-1", goal: "g", number: 1, status: status, settings: SwarmSettings(), plan: 1, approved: approved,
        startedAt: t0, runningAt: runningAt, held: held
    )
}

private func facts(
    _ swarm: GoalSwarm? = nil, status: HeedGoal.Status = .active, needs: [GoalNeed] = [], remaining: Int = 3,
    allBlocked: Bool = false, progress: Date? = nil, leadLost: Bool = false, met: Int = 1, total: Int = 4,
    hasWork: Bool = false, at minutes: Double = 10
) -> GoalPhaseFacts {
    GoalPhaseFacts(
        status: status, swarm: swarm, planned: swarm != nil, hasWork: hasWork, started: swarm?.runningAt != nil,
        needs: needs, remaining: remaining, allBlocked: allBlocked, lastProgress: progress, leadLost: leadLost,
        criteriaMet: met, criteriaTotal: total, now: t0.addingTimeInterval(minutes * 60)
    )
}

struct GoalPhaseTests {
    @Test func aGoalWithNoSwarmIsPlanningUnlessItRunsByHand() {
        #expect(GoalPhase.of(facts()) == .planning)
        #expect(GoalPhase.of(facts(hasWork: true)) == .running)
    }

    @Test func aSwarmWhosePlanIsNotApprovedIsStillPlanning() {
        #expect(GoalPhase.of(facts(swarm(.planning, approved: nil, runningAt: nil))) == .planning)
        #expect(GoalPhase.of(facts(swarm(.running))) == .running)
    }

    @Test func archivedAndDoneAreFinalWhateverTheSwarmSays() {
        let stuck = swarm(.running, held: .dollars)
        #expect(GoalPhase.of(facts(stuck, status: .archived, needs: [.question])) == .archived)
        #expect(GoalPhase.of(facts(stuck, status: .done, needs: [.question])) == .done)
    }

    @Test func aStoppedSwarmWithTheDoneWhenUnmetIsFailedAndWithItMetIsDone() {
        #expect(GoalPhase.of(facts(swarm(.stopped), met: 2, total: 4)) == .failed)
        #expect(GoalPhase.of(facts(swarm(.stopped), met: 4, total: 4)) == .done)
        // A goal with no done-when cannot say it met it.
        #expect(GoalPhase.of(facts(swarm(.stopped), met: 0, total: 0)) == .failed)
    }

    @Test func aLostLeadWithTheDoneWhenUnmetIsFailed() {
        #expect(GoalPhase.of(facts(swarm(.running), leadLost: true)) == .failed)
        // Everything met: nothing to fail at.
        #expect(GoalPhase.of(facts(swarm(.running), leadLost: true, met: 4, total: 4)) == .running)
        // A lost lead outranks a question waiting for you: the goal cannot go on.
        #expect(GoalPhase.of(facts(swarm(.running), needs: [.question], leadLost: true)) == .failed)
    }

    @Test func aLimitOrTheBudgetIsNeedsYouNeverFailed() {
        let held = swarm(.paused, held: .dollars)
        #expect(GoalPhase.of(facts(held)) == .needsYou)
        #expect(GoalPhase.of(facts(swarm(.running, held: .hours))) == .needsYou)
        #expect(GoalPhase.of(facts(held, leadLost: false, met: 0, total: 4)) != .failed)
    }

    @Test func aQuestionAPlanChangeOrAPRToMergeIsNeedsYou() {
        for need in [GoalNeed.question, .planChange, .merge, .retarget, .limit(.hours)] {
            #expect(GoalPhase.of(facts(swarm(.running), needs: [need])) == .needsYou)
        }
    }

    @Test func aPausedSwarmIsPausedUnlessSomethingWaitsForYou() {
        #expect(GoalPhase.of(facts(swarm(.paused))) == .paused)
        #expect(GoalPhase.of(facts(swarm(.paused), needs: [.question])) == .needsYou)
        // Paused is not stalled, however long it has been quiet.
        #expect(GoalPhase.of(facts(swarm(.paused), at: 600)) == .paused)
    }

    @Test func anHourWithoutProgressWhileWorkRemainsIsStalled() {
        let running = swarm(.running)
        let hour = facts(running, progress: t0, at: 60)
        #expect(GoalPhase.of(hour) == .stalled)
        #expect(GoalPhase.of(facts(running, progress: t0, at: 59)) == .running)
        // Progress resets the clock.
        #expect(GoalPhase.of(facts(running, progress: t0.addingTimeInterval(50 * 60), at: 100)) == .running)
        // With nothing left there is nothing to be stalled at.
        #expect(GoalPhase.of(facts(running, remaining: 0, progress: t0, at: 300)) == .running)
    }

    @Test func quietIsMeasuredFromTheStartWhenNothingHappenedYet() {
        let running = swarm(.running)
        #expect(GoalPhase.of(facts(running, progress: nil, at: 61)) == .stalled)
        #expect(GoalPhase.of(facts(running, progress: nil, at: 20)) == .running)
    }

    @Test func everythingLeftBeingBlockedStallsAtOnceAndNeedsYouStillOutranksIt() {
        let running = swarm(.running)
        #expect(GoalPhase.of(facts(running, allBlocked: true, progress: t0, at: 5)) == .stalled)
        #expect(GoalPhase.of(facts(running, needs: [.question], allBlocked: true, at: 5)) == .needsYou)
    }

    @Test func aFinishedSwarmWithTheDoneWhenMetIsDone() {
        #expect(GoalPhase.of(facts(swarm(.done), remaining: 0, met: 4, total: 4)) == .done)
        // The swarm landed but the goal's done-when is not met: the goal carries on.
        #expect(GoalPhase.of(facts(swarm(.done), remaining: 0, met: 2, total: 4)) == .running)
    }

    @Test func factsAreBuiltFromTheBoardTheTaskStatesAndTheMissingWork() throws {
        let tasks = [
            SwarmTask(id: "g/a", title: "A", phase: "Build"), SwarmTask(id: "g/b", title: "B", phase: "Build"),
        ]
        var run = swarm(.running)
        run.workers = [SwarmWorker(
            id: "w1", task: "g/a", owner: GoalItem.Owner(agent: "claude"), host: "s", repo: "o/r", branch: "b",
            base: "main", worktree: "/tmp/w", startedAt: t0.addingTimeInterval(120)
        )]
        let version = SwarmPlanVersion(
            swarm: run.id,
            goal: "g",
            number: 1,
            at: t0,
            author: .lead,
            note: "",
            tasks: tasks
        )
        let question = SwarmSteer(
            id: 1, swarm: run.id, goal: "g", at: t0, actor: .lead, kind: .question, text: "Which name?",
            state: .pending, options: ["a", "b"], category: "other", ladder: ["you"], step: "you"
        )
        let board = SwarmBoard(swarm: run, versions: [version], steering: [question])
        let states: [String: SwarmTaskStatus] = ["g/a": SwarmTaskStatus(.done), "g/b": SwarmTaskStatus(.working)]
        let built = GoalPhaseFacts.build(
            goal: goal, board: board, states: states, doc: nil, now: t0.addingTimeInterval(3600)
        )
        #expect(built.remaining == 1)
        #expect(built.needs == [.question])
        #expect(built.started)
        // The worker's start counts as progress.
        #expect(built.lastProgress == t0.addingTimeInterval(120))
        #expect(GoalPhase.of(built) == .needsYou)
        let blocked = GoalPhaseFacts.build(
            goal: goal, board: SwarmBoard(swarm: run, versions: [version]),
            states: ["g/a": SwarmTaskStatus(.stalled), "g/b": SwarmTaskStatus(.paused)], doc: nil, now: t0
        )
        #expect(blocked.allBlocked)
        #expect(GoalPhase.of(blocked) == .stalled)
    }

    @Test func theGlanceSaysWhyInOneLineForEveryState() {
        func line(_ facts: GoalPhaseFacts) -> String { GoalGlance(goal: goal, facts: facts).line }
        #expect(line(facts(swarm(.running, held: .dollars))).contains("the budget"))
        #expect(line(facts(swarm(.running), progress: t0, at: 74)) == "quiet for 74 min")
        #expect(line(facts(swarm(.running), allBlocked: true)) == "nothing left can move")
        #expect(line(facts(swarm(.running), leadLost: true)) == "the lead was lost")
        #expect(line(facts(swarm(.paused))) == "paused by you")
        #expect(line(facts(swarm(.running), needs: [.question, .merge])) == "a question, a PR to merge wait for you")
        #expect(GoalGlance(goal: goal, facts: facts(swarm(.running))).phase == .running)
    }

    @Test func everyPhaseHasARailRankAndOnlyTheLoudOnesAskForAttention() {
        #expect(GoalPhase.allCases.map(\.rank) == Array(0 ..< 8))
        #expect(GoalPhase.allCases.filter(\.needsAttention) == [.needsYou, .stalled, .failed])
        #expect(GoalPhase.allCases.filter(\.live) == [.planning, .running, .needsYou, .stalled])
    }
}

struct GoalPhaseFixtureTests {
    @Test func everyFixtureIsItsOwnPhaseAndSaysWhyInAWord() {
        for phase in GoalPhase.allCases {
            #expect(GoalPhase.of(GoalPhaseFixtures.facts(phase, now: t0)) == phase, "\(phase)")
        }
        let glances = GoalPhaseFixtures.glances(now: t0)
        #expect(glances.map(\.phase) == GoalPhase.allCases)
        #expect(glances.allSatisfy { !$0.line.isEmpty })
        #expect(glances.first { $0.phase == .stalled }?.line == "quiet for 74 min")
        #expect(glances.first { $0.phase == .needsYou }?.needs == [.question, .limit(.dollars)])
    }
}
