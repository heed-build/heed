import Foundation
@testable import HeedCore
import Testing

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private let reply = """
Here you go:
{"question": "Which store?", "options": ["Local disk", "S3", "Both", "Neither of these"], "complete": false,
 "plan": {"title": "Anchors survive page moves", "summary": "Redirect moved pages.",
  "items": [
   {"id": "p1", "title": "Resolve redirect targets", "size": "S", "description": "Build the targets table.",
    "after": [], "touches": ["src/Redirects"], "tests": ["RedirectTargetsTests"], "phase": "Foundations",
    "confidence": 8},
   {"id": "p2", "title": "Redirects for moved pages", "size": "M", "after": ["p1"], "touches": "src/Moves, docs",
    "tests": ["MovedPageTests"], "phase": "Build", "confidence": "6.5", "unsure": "how git renames show up"},
   {"title": "Validator in CI", "after": ["Redirects for moved pages", "nowhere", "p3"], "phase": "Verify",
    "confidence": 0.9},
   {"id": "p2", "title": "Document the rules"},
   {"name": "Sample site"}
  ],
  "constraints": ["no new runtime dependency"], "risks": ["renames lose history"], "audience": "docs authors",
  "outOfScope": ["a link checker"], "decisions": ["keep it in one repo"],
  "reviewers": [{"kind": "security", "why": "redirects can open-redirect"}, "docs", {"kind": "plan critic"},
                {"kind": "custom"}, {"kind": "tests"}, "nonsense"]}}
"""

struct PlanItemTests {
    @Test func theReplyBecomesItemsWithEverythingTheyCarry() throws {
        let parsed = try #require(PlanTalk.parse(reply, fallbackTitle: "t"))
        let plan = parsed.plan
        #expect(plan.items.map(\.id) == ["p1", "p2", "p3", "p2-2", "p5"])
        let first = plan.items[0]
        #expect(first.title == "Resolve redirect targets" && first.size == .s)
        #expect(first.summary == "Build the targets table." && first.touches == ["src/Redirects"])
        #expect(first.tests == ["RedirectTargetsTests"] && first.phase == "Foundations" && first.confidence == 8)
        #expect(!first.isUnsure)
        let second = plan.items[1]
        // A comma-separated string is a list; a confidence in a string is read; unsure is kept.
        #expect(second.touches == ["src/Moves", "docs"] && second.confidence == 6.5)
        #expect(second.after == ["p1"] && second.unsure == "how git renames show up")
        // A fraction of one is read as tenths; a title in `after` is the item it names; unknown names are dropped.
        #expect(plan.items[2].confidence == 9)
        #expect(plan.items[2].after == ["p2"])
        #expect(plan.items[2].id == "p3")
        // A repeated id gets a suffix; `name` stands for `title`; ids default to their place.
        #expect(plan.items[4].title == "Sample site")
        #expect(plan.phases == ["Foundations", "Build", "Verify"])
    }

    @Test func theStepsAreTheTitlesSoGOALmdAndOldReadersGoOnWorking() throws {
        let plan = try #require(PlanTalk.parse(reply, fallbackTitle: "t")).plan
        #expect(plan.steps == plan.items.map(\.title))
        var doc = GoalDoc(title: "x")
        doc = plan.apply(to: doc)
        #expect(doc.extras.first { $0.heading == "Plan" }?.body.hasPrefix("1. Resolve redirect targets") == true)
        let details = try #require(doc.extras.first { $0.heading == WizardPlan.detailsHeading }).body
        #expect(details.contains("touches: src/Redirects") && details.contains("after: p1"))
        #expect(details.contains("unsure: how git renames show up"))
        // Read back, the plan has its lines (not the detail): a goal made by hand reads as titles.
        let back = WizardPlan.read(doc)
        #expect(back.steps == plan.steps)
        #expect(back.itemsOrSteps.map(\.id) == ["p1", "p2", "p3", "p4", "p5"])
    }

    @Test func aPlanWithOnlyStepsStillReadsAsItems() throws {
        let text = #"{"question": "?", "plan": {"title": "T", "steps": ["One", "Two"]}}"#
        let plan = try #require(PlanTalk.parse(text, fallbackTitle: "t")).plan
        #expect(plan.items.map(\.title) == ["One", "Two"])
        #expect(plan.steps == ["One", "Two"])
        #expect(plan.items.map(\.id) == ["p1", "p2"])
    }

    @Test func plansSavedBeforeItemsDecodeUnchanged() throws {
        let old = #"{"title": "T", "summary": "S", "steps": ["a", "b"], "constraints": [], "risks": [], "audience": "", "outOfScope": [], "decisions": []}"#
        let plan = try JSONDecoder().decode(WizardPlan.self, from: Data(old.utf8))
        #expect(plan.steps == ["a", "b"] && plan.items.isEmpty && plan.reviewers.isEmpty)
        #expect(plan.itemsOrSteps.map(\.title) == ["a", "b"])
        // And a plan with items survives an encode and decode.
        let withItems = try #require(PlanTalk.parse(reply, fallbackTitle: "t")).plan
        let again = try JSONDecoder().decode(WizardPlan.self, from: JSONEncoder().encode(withItems))
        #expect(again == withItems)
    }

    @Test func theReviewersTheyAskForAreUpToThreeKnownDistinctKinds() throws {
        let plan = try #require(PlanTalk.parse(reply, fallbackTitle: "t")).plan
        #expect(plan.reviewers.map(\.kind) == [.security, .docsReader, .planCritic])
        #expect(plan.reviewers.first?.why == "redirects can open-redirect")
        // Beside the plan, not in it, is read as the plan's.
        let beside = #"{"question": "?", "plan": {"title": "T"}, "reviewers": ["perf"]}"#
        #expect(PlanTalk.parse(beside, fallbackTitle: "t")?.plan.reviewers.map(\.kind) == [.perfProber])
    }

    @Test func thePlannerIsToldTheItemSchemaAndGivenItsItemsBack() throws {
        #expect(PlanTalk.system.contains("\"items\"") && PlanTalk.system.contains("\"reviewers\""))
        #expect(PlanTalk.system.contains("never renumbered"))
        let plan = try #require(PlanTalk.parse(reply, fallbackTitle: "t")).plan
        let text = PlanTalk.render(plan)
        #expect(text.contains("1. Resolve redirect targets [S] (p1)") && text.contains("touches: src/Redirects"))
        #expect(text.contains("confidence: 8"))
    }

    // MARK: Scores

    private func objection(_ id: String, _ item: String?, _ severity: Severity) -> Objection {
        Objection(id: id, severity: severity, text: id, firstSeen: t0, item: item)
    }

    @Test func anItemsScoreIsItsReviewersOrThePlannersOwnWhileNoneLooked() throws {
        let plan = try #require(PlanTalk.parse(reply, fallbackTitle: "t")).plan
        let objections = [objection("a", "p1", .high), objection("b", "p1", .low), objection("c", "p2", .med)]
        let reviewed = PlanScores.scores(plan, objections: objections, reviewed: true)
        #expect(reviewed["p1"]?.value == 6.5)
        #expect(reviewed["p2"]?.value == 8.5)
        // Nobody objected to p3 and p5 has no planner confidence: no invented ten; p5 has no ring at all.
        #expect(reviewed["p3"]?.value != 10)
        #expect(reviewed["p5"] == nil)
        let unreviewed = PlanScores.scores(plan, objections: [], reviewed: false)
        #expect(unreviewed["p1"]?.value == 8 && unreviewed["p1"]?.basis.contains("planner's own") == true)
        // An item with no confidence and no review has no score.
        #expect(unreviewed["p5"] == nil)
        #expect(PlanScores.overall(reviewed) != nil)
        #expect(PlanScores.overall([:]) == nil)
    }

    @Test func aPlanReviewsObjectionNamesItsItemAndKeepsItAcrossRechecks() throws {
        let report = try #require(ReviewReport.parse(Data("""
        {"summary": "ok", "objections": [{"severity": "high", "text": "no rollback", "item": "p2"},
                                          {"severity": "low", "text": "naming"}]}
        """.utf8)))
        #expect(report.objections.map(\.item) == ["p2", nil])
        let first = ObjectionMatch.merge(known: [], raised: report.objections, at: t0)
        #expect(first.map(\.item) == ["p2", nil])
        // Raised again without an item: the known one keeps it.
        let again = ObjectionMatch.merge(
            known: first, raised: [ReviewReport.Raised(severity: .high, text: "no rollback")], at: t0
        )
        #expect(again.first { $0.text == "no rollback" }?.item == "p2")
        // Old stored objections, with no `item`, decode.
        let old = #"{"id": "x", "severity": "low", "text": "t", "state": "open", "firstSeen": 0, "lastSeen": 0}"#
        #expect(try JSONDecoder().decode(Objection.self, from: Data(old.utf8)).item == nil)
    }

    // MARK: Readiness

    private func plan(items: Int = 3) -> WizardPlan {
        WizardPlan(title: "T", items: (0 ..< items).map { PlanItem(id: "p\($0 + 1)", title: "Item \($0 + 1)") })
    }

    private let enough = Completeness([.scope: 90, .constraints: 80, .risks: 70, .audience: 70, .outOfScope: 70])
    private let thin = Completeness([.scope: 90, .constraints: 80, .risks: 20, .audience: 70, .outOfScope: 70])

    @Test func readinessIsWorkingWhileATurnRunsWhateverElseIsTrue() {
        let state = PlanReadiness.of(plan: plan(), working: true, completeness: enough, plannerComplete: true)
        #expect(state == .working)
    }

    @Test func readinessIsMetWhenTheMetersTheItemsAndTheBarsAreAllRight() {
        let lens = GoalScore.Lens(lens: .plan, bar: 7, score: 8)
        let state = PlanReadiness.of(
            plan: plan(), working: false, completeness: enough, plannerComplete: true,
            scores: ["p1": GoalScore(value: 9, basis: ""), "p2": GoalScore(value: 6, basis: "")], lenses: [lens]
        )
        #expect(state == .met && state.isMet)
    }

    @Test func readinessSaysEveryReasonItIsNotReady() {
        #expect(PlanReadiness.of(plan: nil, working: false, completeness: nil, plannerComplete: nil)
            == .notReady([.noPlan]))
        let empty = PlanReadiness.of(plan: plan(items: 0), working: false, completeness: enough, plannerComplete: true)
        #expect(empty.reasons == [.noItems])
        let state = PlanReadiness.of(
            plan: plan(), working: false, completeness: thin, plannerComplete: false,
            scores: ["p1": GoalScore(value: 5.9, basis: ""), "p2": GoalScore(value: 3, basis: "")],
            lenses: [GoalScore.Lens(lens: .plan, bar: 7, score: 5), GoalScore.Lens(lens: .tests, bar: 6, score: nil)]
        )
        #expect(state.reasons == [.coverage(.risks), .items(2), .bars(["plan", "tests"])])
        #expect(state.reasons.map(\.text) == [
            "risks is still thin", "2 items under the bar", "plan, tests under the bar",
        ])
        // Nothing scored it and the planner is still asking: not ready on that alone.
        let open = PlanReadiness.of(plan: plan(), working: false, completeness: nil, plannerComplete: false)
        #expect(open.reasons == [.plannerOpen])
        #expect(PlanReadiness.of(plan: plan(), working: false, completeness: nil, plannerComplete: true).isMet)
    }

    @Test func anItemAtTheBarIsNotUnderIt() {
        let at = PlanReadiness.of(
            plan: plan(items: 1), working: false, completeness: enough, plannerComplete: true,
            scores: ["p1": GoalScore(value: PlanReadiness.itemBar, basis: "")]
        )
        #expect(at.isMet)
    }
}

struct PlanRoundBudgetTests {
    private let basis = ReviewBasis(goalVersion: 3, heads: [])

    private func critic() -> ReviewerState {
        ReviewerState(
            config: ReviewerConfig(id: "plan-critic", kind: .planCritic, policy: .onChange), objections: [],
            score: nil, history: [], summary: ""
        )
    }

    @Test func aPlanRoundIsNeverHeldBackByTheDaysBudgetWhereAPRReviewIs() {
        let bars: [GoalLens: Double] = [.plan: 6]
        let spent = ReviewPlanner.plan(
            trigger: .prUpdated("a/b#1"), reviewers: [critic()], bars: bars, basis: basis, used: 6, limit: 6
        )
        #expect(spent.run.isEmpty && spent.overBudget == ["plan-critic"])
        let round = ReviewPlanner.plan(
            trigger: .planRound(2), reviewers: [critic()], bars: bars, basis: basis, used: 6, limit: 6
        )
        #expect(round.run == ["plan-critic"] && round.overBudget.isEmpty)
        #expect(ReviewTrigger.planRound(2).text == "after plan v2")
        #expect(ReviewTrigger.planRound(2).exemptFromBudget && !ReviewTrigger.manual.exemptFromBudget)
    }

    @Test func aPlanRoundIsNotCountedInTheDaysRuns() {
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        func start(_ trigger: ReviewTrigger, _ id: String) -> QualityRecord {
            QualityRecord(goal: "g", at: t, entry: .run(ReviewRunStart(
                id: id, reviewer: "plan-critic", trigger: trigger, basis: basis, agent: "claude"
            )))
        }
        let config = QualityRecord(
            goal: "g",
            at: t,
            entry: .reviewer(ReviewerConfig(id: "plan-critic", kind: .planCritic))
        )
        let quality = GoalQuality.fold(
            [config, start(.planRound(1), "r1"), start(.planRound(2), "r2"), start(.prUpdated("a/b#1"), "r3")], doc: nil
        )
        #expect(quality.runs.count == 1)
    }
}
