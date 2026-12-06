import Foundation
@testable import HeedCore
import Testing

/// Finishing a stage and naming one: what the chevron flow and the prompt's Continue do to the saved wizard.
struct WizardStageFlowTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func finishingPlanCompletesItsPanelTooAndShowsDoneWhen() {
        var wizard = GoalWizard(goal: "g", at: now)
        let next = wizard.finishStage(at: now)
        #expect(next == .doneWhen)
        #expect(wizard.completed.contains(.plan) && wizard.completed.contains(.panel))
        #expect(wizard.stage == .doneWhen && wizard.step == .done)
        #expect(wizard.completedStages == [.plan])
    }

    @Test func finishingTheLastStageFinishesTheWizard() {
        var wizard = GoalWizard(goal: "g", at: now)
        wizard.finishStage(at: now)
        wizard.finishStage(at: now)
        #expect(wizard.stage == .gettingItDone)
        #expect(!wizard.finished)
        let last = wizard.finishStage(at: now)
        #expect(last == nil)
        #expect(wizard.finished)
    }

    @Test func aStageIsNamedByItsWordsOrItsNumber() {
        #expect(WizardStage(word: "plan") == .plan)
        #expect(WizardStage(word: "Done when") == .doneWhen)
        #expect(WizardStage(word: "done") == .doneWhen)
        #expect(WizardStage(word: "go") == .gettingItDone)
        #expect(WizardStage(word: "Getting it done") == .gettingItDone)
        #expect(WizardStage(word: "3") == .gettingItDone)
        #expect(WizardStage(word: "split") == nil)
    }

    @Test func aStageIsReachedOnlyOnceTheOneBeforeIsFinished() {
        var wizard = GoalWizard(goal: "g", at: now)
        let early = wizard.showStage(.gettingItDone, at: now)
        #expect(!early)
        wizard.finishStage(at: now)
        let back = wizard.showStage(.plan, at: now)
        #expect(back)
        #expect(wizard.stage == .plan)
        let forward = wizard.showStage(.doneWhen, at: now)
        #expect(forward)
    }

    @Test func theFixtureStagesStandWhereTheDesignsDo() {
        let plan = WizardFixtures.wizard(stage: .plan)
        #expect(plan.stage == .plan)
        #expect(plan.plan.current?.itemsOrSteps.count == 8)
        #expect(plan.plan.current?.phases.count == 3)
        let done = WizardFixtures.wizard(stage: .doneWhen)
        #expect(done.stage == .doneWhen && done.criteria.criteria.count == 4)
        let go = WizardFixtures.wizard(stage: .gettingItDone)
        #expect(go.stage == .gettingItDone)
        #expect(go.split?.drafted == true && go.split?.active.count == 15)
    }

    @Test func aGoalOpensWhereItStoppedAndOneWithNoPlanOpensAtPlan() {
        #expect(GoalOpening.of(wizard: nil, swarm: nil, doc: nil) == .wizard(.plan))
        #expect(GoalOpening
            .of(wizard: WizardFixtures.wizard(stage: .doneWhen), swarm: nil, doc: nil) == .wizard(.doneWhen))
    }

    @Test func goingCompletesEveryStepWhateverTheWizardWasSavedAt() async throws {
        let ops = try GoalOps.inMemory()
        let fixture = WizardFixtures.goal(now: now)
        try await ops.adopt([fixture])
        var wizard = WizardFixtures.wizard(stage: .gettingItDone, now: now)
        wizard.completed = []
        try await ops.save(wizard: wizard)
        let draft = SplitDistribution.make(
            finest: WizardFixtures.fineSplit(), settings: GettingItDone(), fleet: SplitFixtures.fleet(now: now),
            records: [], care: nil
        )
        let care = CarePlan.of(.standard, profile: nil)
        let launch = GettingItDone().launch(
            distribution: draft,
            care: care,
            repos: ["acme/docs-toolkit"],
            defaultAgent: "claude"
        )
        _ = try await ops.go(goal: WizardFixtures.goalID, launch: launch, care: care, now: now)
        let saved = try #require(try await ops.wizards()[WizardFixtures.goalID])
        #expect(saved.finished)
        #expect(saved.swarm != nil)
    }
}
