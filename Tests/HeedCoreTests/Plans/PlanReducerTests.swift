import Foundation
@testable import HeedCore
import Testing

struct PlanReducerTests {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private func at(_ seconds: Double) -> Date { t0.addingTimeInterval(seconds) }

    private func report(_ steps: [(String, PlanStepState)], source: String = PlanSource.todoWrite) -> PlanReport {
        PlanReport(source: source, steps: steps.map { .init(title: $0.0, state: $0.1) }, shape: "{shape}")
    }

    private func apply(
        _ steps: [(String, PlanStepState)],
        to plan: AgentPlan?,
        now: Double,
        source: String = PlanSource.todoWrite
    ) -> PlanReducer.Change? {
        PlanReducer.apply(
            report(steps, source: source), to: plan, session: "s1", org: "acme", agent: "claude", part: nil,
            now: at(now)
        )
    }

    @Test func theFirstListMakesThePlanAndSaysItsShape() throws {
        let change = try #require(apply([("A", .current), ("B", .next)], to: nil, now: 0))
        #expect(change.plan.steps.map(\.title) == ["A", "B"])
        #expect(change.plan.org == "acme")
        #expect(change.plan.createdAt == at(0))
        #expect(change.plan.steps[0].startedAt == at(0))
        #expect(change.events.first == PlanEvent(at: at(0), kind: .set, detail: "{shape}"))
        #expect(change.events.contains(PlanEvent(at: at(0), kind: .started, step: 0)))
    }

    @Test func theSameListAgainChangesNothing() throws {
        let first = try #require(apply([("A", .current), ("B", .next)], to: nil, now: 0))
        #expect(apply([("A", .current), ("B", .next)], to: first.plan, now: 5) == nil)
    }

    @Test func stepsKeepTheirTimesWhenTheListMoves() throws {
        var plan = try #require(apply([("A", .current), ("B", .next)], to: nil, now: 0)).plan
        plan = try #require(apply([("A", .done), ("B", .current)], to: plan, now: 60)).plan
        #expect(plan.steps[0].startedAt == at(0))
        #expect(plan.steps[0].doneAt == at(60))
        #expect(plan.steps[1].startedAt == at(60))
        #expect(plan.replans == 0)
        // A new step in front: B keeps its start, and the list is replanned.
        let grown = try #require(apply([("Z", .next), ("A", .done), ("B", .current)], to: plan, now: 90))
        #expect(grown.plan.steps.map(\.title) == ["Z", "A", "B"])
        #expect(grown.plan.steps[2].startedAt == at(60))
        #expect(grown.plan.steps[1].doneAt == at(60))
        #expect(grown.plan.replans == 1)
        #expect(grown.events.first?.kind == .replanned)
    }

    @Test func aStepThatLeavesIsDropped() throws {
        let plan = try #require(apply([("A", .current), ("B", .next)], to: nil, now: 0)).plan
        let change = try #require(apply([("A", .current)], to: plan, now: 10))
        #expect(change.events.contains(PlanEvent(at: at(10), kind: .dropped, step: 1, detail: "B")))
    }

    @Test func movingFromThePlanToTheTodoListIsNotAReplan() throws {
        let plan = try #require(apply([("Step one", .next)], to: nil, now: 0, source: PlanSource.exitPlanMode)).plan
        let change = try #require(apply([("Do it", .current)], to: plan, now: 5))
        #expect(change.plan.replans == 0)
        #expect(change.plan.source == PlanSource.todoWrite)
    }

    @Test func theHandSitsOnTheStepItIsOnAndComesOffWhenAnswered() throws {
        let plan = try #require(apply([("A", .done), ("B", .current), ("C", .next)], to: nil, now: 0)).plan
        let asked = try #require(PlanReducer.needing(plan, asking: true, now: at(30)))
        #expect(asked.plan.steps.map(\.needsYou) == [false, true, false])
        #expect(asked.plan.steps[1].needsYouAt == at(30))
        #expect(asked.events == [PlanEvent(at: at(30), kind: .needsYou, step: 1)])
        // Asking again changes nothing.
        #expect(PlanReducer.needing(asked.plan, asking: true, now: at(31)) == nil)
        let answered = try #require(PlanReducer.needing(asked.plan, asking: false, now: at(40)))
        #expect(answered.plan.steps.map(\.needsYou) == [false, false, false])
        #expect(answered.plan.steps[1].answeredAt == at(40))
        #expect(PlanReducer.needing(answered.plan, asking: false, now: at(41)) == nil)
    }

    @Test func aStoredAskNotAnsweredIsStillWaiting() {
        var step = PlanStep(id: 0, title: "A", state: .current, firstSeen: t0, needsYouAt: t0)
        #expect(PlanReducer.restored(step).needsYou)
        step.answeredAt = at(1)
        #expect(!PlanReducer.restored(step).needsYou)
    }

    @Test func aPRBelongsToTheStepThatIsCurrentOrTheLastDone() throws {
        let link = PlanLink(kind: .pull, ref: "acme/app#12")
        let plan = try #require(apply([("A", .done), ("B", .current)], to: nil, now: 0)).plan
        let onB = try #require(PlanReducer.linking(link, in: plan, now: at(5)))
        #expect(onB.plan.steps.map(\.links) == [[], [link]])
        #expect(PlanReducer.linking(link, in: onB.plan, now: at(6)) == nil)
        let finished = try #require(apply([("A", .done), ("B", .done)], to: nil, now: 0)).plan
        #expect(PlanReducer.linking(link, in: finished, now: at(5))?.plan.steps.map(\.links) == [[], [link]])
        let notStarted = try #require(apply([("A", .next)], to: nil, now: 0)).plan
        #expect(PlanReducer.linking(link, in: notStarted, now: at(5)) == nil)
    }

    @Test func aSessionClosingEndsItsPlanOnce() throws {
        let plan = try #require(apply([("A", .done)], to: nil, now: 0)).plan
        let ended = try #require(PlanReducer.ending(plan, outcome: "merged", now: at(9)))
        #expect(ended.plan.outcome == "merged")
        #expect(ended.plan.endedAt == at(9))
        #expect(PlanReducer.ending(ended.plan, outcome: "closed", now: at(10)) == nil)
        // The agent writing again reopens it.
        let again = try #require(apply([("A", .done), ("B", .next)], to: ended.plan, now: 20))
        #expect(again.plan.endedAt == nil)
    }

    @Test func theRollupCountsWhatHappened() throws {
        var plan = try #require(apply([("A", .done), ("B", .current)], to: nil, now: 0)).plan
        plan = try #require(PlanReducer.needing(plan, asking: true, now: at(1))).plan
        #expect(plan.rollup == PlanRollup(steps: 2, done: 1, neededYou: 1, replans: 0, outcome: nil))
    }
}
