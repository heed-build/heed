import Foundation
@testable import HeedCore
import Testing

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

struct WizardStageTests {
    @Test func theSixStepsFoldIntoThreeStages() {
        let stages = WizardStep.allCases.map(\.stage)
        #expect(stages == [.plan, .plan, .doneWhen, .gettingItDone, .gettingItDone, .gettingItDone])
        #expect(WizardStage.allCases.map(\.title) == ["Plan", "Done when", "Getting it done"])
        #expect(WizardStage.plan.next == .doneWhen && WizardStage.gettingItDone.next == nil)
        #expect(WizardStage.doneWhen.previous == .plan && WizardStage.plan.previous == nil)
        // Entering a stage shows the first of its steps that exists; finishing one is its last step.
        #expect(WizardStage.allCases.map(\.entry) == [.plan, .done, .split])
        #expect(WizardStage.allCases.map(\.closing) == [.plan, .done, .go])
    }

    @Test func aPersistedSixStepWizardReadsAsStagesWithoutBeingRewritten() {
        var wizard = GoalWizard(goal: "g", at: t0)
        #expect(wizard.stage == .plan && wizard.completedStages.isEmpty)
        #expect(wizard.stageState(of: .plan) == .now && wizard.stageState(of: .doneWhen) == .next)
        wizard.advance(at: t0)
        // On the old panel step the stage is still Plan, and Plan is finished (the panel no longer has to be).
        #expect(wizard.step == .panel && wizard.stage == .plan)
        #expect(wizard.completedStages == [.plan])
        wizard.advance(at: t0)
        #expect(wizard.stage == .doneWhen && wizard.stageState(of: .plan) == .done)
        #expect(wizard.reachStage == .doneWhen)
        wizard.advance(at: t0)
        #expect(wizard.step == .split && wizard.stage == .gettingItDone)
        wizard.advance(at: t0)
        wizard.advance(at: t0)
        #expect(wizard.completedStages == [.plan, .doneWhen] && !wizard.finished)
        wizard.advance(at: t0)
        #expect(wizard.completedStages == [.plan, .doneWhen, .gettingItDone] && wizard.finished)
    }

    @Test func showingAStageIsLimitedToTheReach() {
        var wizard = GoalWizard(goal: "g", at: t0)
        let early = wizard.showStage(.doneWhen, at: t0)
        #expect(!early)
        wizard.complete(.plan)
        #expect(wizard.reachStage == .doneWhen)
        let next = wizard.showStage(.doneWhen, at: t0)
        #expect(next && wizard.step == .done)
        let far = wizard.showStage(.gettingItDone, at: t0)
        #expect(!far)
        let back = wizard.showStage(.plan, at: t0)
        #expect(back && wizard.step == .plan)
    }

    @Test func migratingDropsThePanelAndCarriesTheOldChoicesIntoTheNewSettings() {
        var wizard = GoalWizard(goal: "g", at: t0)
        wizard.complete(.plan)
        wizard.step = .panel
        wizard.careful = .quick
        wizard.go = GoChoices(ask: .planChanges, budget: 50, merge: .heed)
        let migrated = wizard.migrated()
        #expect(migrated.step == .done && migrated.completed.contains(.panel))
        #expect(migrated.gettingItDone == GettingItDone(budget: 50, autonomy: .onlyWhenStuck))
        // Idempotent, and the six steps it was saved with are all still there.
        #expect(migrated.migrated() == migrated)
        #expect(migrated.go == wizard.go && migrated.careful == wizard.careful)
        // Without migrating, the same settings read through `settings`.
        #expect(wizard.settings == migrated.gettingItDone)
        #expect(GoalWizard(goal: "g", at: t0).settings == GettingItDone())
    }

    @Test func theOldChoicesMapToTheNearestNotch() {
        func notch(_ care: CareLevel?, _ go: GoChoices?) -> GoalAutonomy {
            GettingItDone.migrating(careful: care, go: go).autonomy
        }
        #expect(notch(nil, nil) == .planChanges)
        #expect(notch(.standard, GoChoices()) == .planChanges)
        #expect(notch(.standard, GoChoices(ask: .everyQuestion)) == .askMe)
        #expect(notch(.standard, GoChoices(merge: .askMe)) == .askMe)
        #expect(notch(.thorough, GoChoices()) == .askMe)
        #expect(notch(.quick, GoChoices()) == .onlyWhenStuck)
        #expect(GettingItDone.migrating(careful: nil, go: GoChoices(budget: 10)).budget == 10)
    }

    @Test func aWizardSavedBeforeStagesDecodesAndKeepsItsSteps() throws {
        let wizard = GoalWizard(goal: "g", at: t0)
        var json = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(wizard)) as? [String: Any]
        )
        json["gettingItDone"] = nil
        let data = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(GoalWizard.self, from: data)
        #expect(decoded.gettingItDone == nil && decoded.step == .plan)
    }

    // MARK: Where a goal opens

    private func swarm() -> GoalSwarm {
        GoalSwarm(id: "g/swarm-1", goal: "g", number: 1, settings: SwarmSettings(), startedAt: t0)
    }

    @Test func aGoalWithNoPlanOpensTheWizardAtPlan() {
        #expect(GoalOpening.of(wizard: nil, swarm: nil, doc: nil) == .wizard(.plan))
        #expect(GoalOpening.of(wizard: nil, swarm: nil, doc: GoalDoc(title: "G")) == .wizard(.plan))
        // A wizard that has not made a plan yet opens at Plan too, not where an old goal left it.
        var wizard = GoalWizard(goal: "g", at: t0)
        wizard.step = .done
        #expect(GoalOpening.of(wizard: wizard, swarm: nil, doc: nil) == .wizard(.plan))
    }

    @Test func anUnfinishedWizardOpensWhereItStoppedAndAnythingElseOpensThePage() {
        var wizard = GoalWizard(goal: "g", at: t0)
        wizard.plan.add(WizardPlan(title: "T", items: [PlanItem(id: "p1", title: "One")]), goalVersion: 1)
        wizard.complete(.plan)
        wizard.step = .done
        #expect(GoalOpening.of(wizard: wizard, swarm: nil, doc: nil) == .wizard(.doneWhen))
        #expect(GoalOpening.of(wizard: wizard, swarm: swarm(), doc: nil) == .page)
        for step in WizardStep.allCases {
            wizard.complete(step)
        }
        #expect(GoalOpening.of(wizard: wizard, swarm: nil, doc: nil) == .page)
        // A plan written by hand in GOAL.md is a plan.
        var doc = GoalDoc(title: "G")
        doc = WizardPlan(title: "G", steps: ["a"]).apply(to: doc)
        #expect(GoalOpening.of(wizard: nil, swarm: nil, doc: doc) == .page)
    }
}
