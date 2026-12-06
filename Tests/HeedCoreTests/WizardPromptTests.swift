import Foundation
@testable import HeedCore
import Testing

/// The inline prompt in its states, the reviewers' lines, and how a done-when line says it is checked.
struct WizardPromptTests {
    private let lenses = [
        GoalScore.Lens(lens: .tests, bar: 7, score: 7.5), GoalScore.Lens(lens: .plan, bar: 7, score: 7.6),
    ]

    @Test func whileThePlannerWorksThereIsNothingToPress() {
        let prompt = WizardPrompt.plan(readiness: .working, busy: "reviewing item 3", lenses: lenses)
        #expect(prompt.tone == .working)
        #expect(prompt.primary == nil && prompt.secondary == nil)
        #expect(prompt.line.contains("reviewing item 3"))
    }

    @Test func notReadySaysWhyAndOffersStartAnywayAndNothingElse() {
        let prompt = WizardPrompt.plan(
            readiness: .notReady([.items(2), .bars(["tests"])]), busy: nil, lenses: lenses, open: 1
        )
        #expect(prompt.tone == .warn)
        #expect(prompt.title == "Not ready yet")
        #expect(prompt.line == "2 items under the bar · tests under the bar · 1 open question")
        #expect(prompt.secondary == .init("Start anyway", "wizard.next", ["anyway"]))
        #expect(prompt.primary == nil)
    }

    @Test func metListsTheBarsInOrderAndOffersKeepPlanningAndContinue() {
        let prompt = WizardPrompt.plan(readiness: .met, busy: nil, lenses: lenses)
        #expect(prompt.tone == .good)
        #expect(prompt.line == "plan 7.6 · tests 7.5 · no open questions")
        #expect(prompt.secondary?.command == "wizard.keep")
        #expect(prompt.primary?.command == "wizard.next")
    }

    @Test func aBusyPlannerWinsOverEverythingElse() {
        #expect(PlanReadiness.of(
            plan: WizardFixtures.richPlan(), working: true, completeness: nil, plannerComplete: true
        ) == .working)
    }

    @Test func doneWhenIsClearOnlyWhenEveryLineHasACheck() {
        var draft = WizardFixtures.stageDone()
        let clear = WizardPrompt.doneWhen(draft: draft, busy: nil, bars: 4)
        #expect(clear.tone == .good)
        #expect(clear.line == "4 lines · 2 not the goal · 4 bars")
        draft.criteria.append(DoneCriterion("old links feel fast"))
        let unclear = WizardPrompt.doneWhen(draft: draft, busy: nil, bars: 4)
        #expect(unclear.tone == .warn)
        #expect(unclear.line.hasPrefix("1 line nothing checks"))
        #expect(unclear.primary == nil && unclear.secondary?.label == "Continue anyway")
        #expect(WizardPrompt.doneWhen(draft: DoneDraft(), busy: nil, bars: 0).tone == .warn)
        #expect(WizardPrompt.doneWhen(draft: draft, busy: "checking", bars: 4).tone == .working)
    }

    @Test func aLineSaysHowItIsChecked() {
        #expect(CheckedBy
            .text(CriterionCheck(.test, "RedirectTargetsTests")) == "checked by a test: RedirectTargetsTests")
        #expect(CheckedBy.text(CriterionCheck(.test, "BackfillTests", proposed: true)).contains("a test to write"))
        #expect(CheckedBy.text(CriterionCheck(.ci, "docs build")) == "checked by CI: docs build")
        #expect(CheckedBy.text(.none) == "nothing checks this yet")
    }

    @Test func reviewerLinesSeatThePlanCriticFirstAndSuggestTheRest() {
        let suggestions = [
            PlanReviewerSuggestion(kind: .security, why: "links can leak private URLs"),
            PlanReviewerSuggestion(kind: .docsReader, why: "one page of rules"),
        ]
        let lines = PlanReviewerLine.lines(invited: [.docsReader], suggestions: suggestions, reviewers: [])
        #expect(lines.map(\.kind) == [.planCritic, .docsReader, .security])
        #expect(lines.map(\.invited) == [true, true, false])
        #expect(lines.last?.text == "links can leak private URLs")
    }

    @Test func atMostThreeAreInvitedAndThePickerOffersTheSuggestionsFirst() {
        #expect(PlanReviewerLine.canInvite([.planCritic, .security]))
        #expect(!PlanReviewerLine.canInvite([.planCritic, .security, .docsReader]))
        let offered = PlanReviewerLine.offered(
            invited: [.security], suggestions: [PlanReviewerSuggestion(kind: .testArchitect, why: "")]
        )
        #expect(offered.first == .testArchitect)
        #expect(!offered.contains(.security) && !offered.contains(.planCritic) && !offered.contains(.custom))
    }

    @Test func theDoneWhenChatChangesTheLinesAndAnswersInASentence() async throws {
        let calls = WizardCalls(run: WizardFixtures.calls)
        let (revised, reply, cost) = try await calls.reviseDone(
            WizardFixtures.stageDone(), message: "the docs build must not get slower", plan: WizardFixtures.richPlan()
        )
        #expect(revised.criteria.count == 5)
        #expect(revised.criteria.last?.text == "the docs build must not get slower")
        #expect(revised.criteria.last?.check.kind == .ci)
        #expect(revised.criteria.first?.check.kind == .ci)
        #expect(reply.hasPrefix("Added"))
        #expect(cost.step == .done)
    }
}
