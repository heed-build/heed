import Foundation
@testable import HeedCore
import Testing

/// The Getting it done page's rows, the live distribution at every notch, the launch moment, and the GitHub row.
struct GettingItDoneRowsTests {
    @Test func theSlidersStopAtTheirEnds() {
        var sliders = GettingItDone()
        sliders.step(.granularity, by: -10)
        #expect(sliders.granularity == 1)
        sliders.step(.granularity, by: 10)
        #expect(sliders.granularity == SplitGranularity.notches)
        sliders.step(.budget, by: 100)
        #expect(sliders.budget == GettingItDone.budgetRange.upperBound)
        sliders.step(.budget, by: -100)
        #expect(sliders.budget == GettingItDone.budgetRange.lowerBound)
        sliders.step(.autonomy, by: 10)
        #expect(sliders.autonomy == .handsOff)
        sliders.step(.autonomy, by: -10)
        #expect(sliders.autonomy == .askMe)
    }

    @Test func theGitHubRowFlipsAndANumberSetsARow() {
        var sliders = GettingItDone()
        #expect(!sliders.tracking.on)
        sliders.step(.tracking, by: 1)
        #expect(sliders.tracking.on)
        sliders.step(.tracking, by: -1)
        #expect(!sliders.tracking.on)
        sliders.set(.budget, to: 33)
        #expect(sliders.budget == 35)
        sliders.set(.autonomy, to: 3)
        #expect(sliders.autonomy == .onlyWhenStuck)
        sliders.set(.autonomy, to: 9)
        #expect(sliders.autonomy == .onlyWhenStuck)
        sliders.set(.granularity, to: 99)
        #expect(sliders.granularity == SplitGranularity.notches)
    }

    @Test func aSliderSitsWhereItsValueIs() {
        var sliders = GettingItDone()
        sliders.granularity = 1
        #expect(sliders.position(.granularity) == 0)
        sliders.granularity = SplitGranularity.notches
        #expect(sliders.position(.granularity) == 1)
        sliders.budget = 5
        #expect(sliders.position(.budget) == 0)
        sliders.budget = 100
        #expect(sliders.position(.budget) == 1)
        sliders.autonomy = .handsOff
        #expect(sliders.position(.autonomy) == 1)
    }

    @Test func rowsAreNamedByWordsThatAreTypedAndWordsThatAreShown() {
        for row in GettingItDone.Row.allCases {
            #expect(GettingItDone.Row(word: row.word) == row)
        }
        #expect(GettingItDone.Row(word: "GitHub") == .tracking)
        #expect(GettingItDone.Row(word: "nothing") == nil)
        let sliders = GettingItDone()
        #expect(sliders.value(.budget, parts: 8) == "$25")
        #expect(sliders.value(.granularity, parts: 1) == "1 part")
        #expect(sliders.value(.tracking, parts: 8) == "optional")
    }

    @Test func everyNotchOfTheGranularityIsADistributionWithNoModelCall() {
        let fleet = SplitFixtures.fleet()
        let finest = WizardFixtures.fineSplit()
        var counts: [Int] = []
        for notch in 1 ... SplitGranularity.notches {
            var sliders = GettingItDone()
            sliders.granularity = notch
            let distribution = SplitDistribution.make(
                finest: finest, settings: sliders, fleet: fleet, records: SplitFixtures.records, care: nil
            )
            counts.append(distribution.draft.active.count)
            #expect(distribution.agents.count >= 1)
            #expect(distribution.hours > 0)
        }
        #expect(counts == counts.sorted())
        #expect(counts.first! < counts.last!)
        #expect(counts.last == finest.active.count)
    }

    @Test func aSmallerBudgetUsesFewerAgentsAndABiggerOneNeverMore() {
        let fleet = SplitFixtures.fleet()
        let finest = WizardFixtures.fineSplit()
        func agents(_ budget: Double) -> Int {
            SplitDistribution.make(
                finest: finest, settings: GettingItDone(budget: budget), fleet: fleet, records: SplitFixtures.records,
                care: nil
            ).agents.count
        }
        #expect(agents(5) <= agents(100))
    }

    @Test func eachGranularityNotchHasItsOwnLine() {
        let lines = (1 ... SplitGranularity.notches).map { GettingItDone.granularityLine(notch: $0, parts: 8) }
        #expect(Set(lines).count == SplitGranularity.notches)
        #expect(lines[2] == "8 parts: the plan as written, one pull request each.")
    }

    @Test func theLaunchMomentLightsTheAgentsOneByOneThenWorksThenLands() {
        let steps = LaunchMoment.steps(agents: 3, tracking: false)
        #expect(steps.map(\.label) == ["Briefing the agents", "Working", "Landing on the overview"])
        #expect(LaunchMoment.lights(0) < LaunchMoment.lights(1) && LaunchMoment.lights(1) < LaunchMoment.lights(2))
        #expect(LaunchMoment.line(steps, at: 0.1) == "Briefing the agents")
        #expect(LaunchMoment.line(steps, at: LaunchMoment.lights(2) + 0.5) == "Working")
        #expect(!LaunchMoment.finished(steps, at: LaunchMoment.lights(2)))
        #expect(LaunchMoment.finished(steps, at: (steps.last?.at ?? 0) + 1))
        let tracked = LaunchMoment.steps(agents: 1, tracking: true)
        #expect(tracked.first?.label == "Creating the tracker issue")
        #expect(tracked[1].at > 0)
    }

    @Test func trackingPreviewsWhatItPublishesAndNothingWhileOff() {
        let parts = ["One", "Two", "Three", "Four", "Five", "Six"]
        #expect(GoalTracking.off.previewLines(parts: parts, meta: "Goal").isEmpty)
        var tracking = GoalTracking(on: true, repo: "acme/docs-planning")
        let lines = tracking.previewLines(parts: parts, meta: "Goal")
        #expect(lines.first == "Meta issue in acme/docs-planning: Goal")
        #expect(lines.contains("6 sub-issues, closed when the part is done:"))
        #expect(lines.last == "…and 2 more")
        tracking.subIssues = .none
        #expect(tracking.previewLines(parts: parts, meta: "Goal")
            .last == "No sub-issues: progress shows in the meta issue.")
    }

    @Test func theLaunchBarListsWhatIsSettled() {
        #expect(GettingItDone.launchChecks(plan: true, doneWhenLines: 4, fits: true)
            == ["Plan agreed", "Done when: 4 lines", "Budget covers the plan"])
        #expect(GettingItDone.launchChecks(plan: true, doneWhenLines: 1, fits: false) == [
            "Plan agreed",
            "Done when: 1 line",
        ])
    }
}
