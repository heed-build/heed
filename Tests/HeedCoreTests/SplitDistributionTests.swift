import Foundation
@testable import HeedCore
import Testing

private func part(
    _ slug: String, minutes: Int = 60, after: [String] = [], repo: String? = "engine", group: String? = nil,
    agent: String? = nil, pinned: Bool = false
) -> SplitPart {
    SplitPart(
        task: SwarmTask(
            id: "g/\(slug)", title: slug, phase: "Build", owner: agent.map { GoalItem.Owner(agent: $0) },
            estimate: minutes, after: after.map { "g/\($0)" }, doneWhen: ["\(slug) works"]
        ),
        repo: repo, pinned: pinned, group: group
    )
}

/// Fifteen parts in five groups of three: a chain inside each group, the groups side by side but for the last two.
private func finest() -> SplitDraft {
    var parts: [SplitPart] = []
    for (index, group) in ["Targets", "Anchors", "Redirects", "Validator", "Docs"].enumerated() {
        for step in 1 ... 3 {
            let id = "\(group.lowercased())-\(step)"
            var after = step > 1 ? ["\(group.lowercased())-\(step - 1)"] : []
            if index == 4, step == 1 { after = ["validator-3"] }
            parts.append(part(id, minutes: 30 + step * 20, after: after, group: group))
        }
    }
    return SplitDraft(parts: parts)
}

private let free = FleetAgent(id: "claude", model: "opus", plan: .subscription)
private let codex = FleetAgent(id: "codex", plan: .subscription)
private let paid = FleetAgent(id: "gemini", plan: .metered, dollarsPerHour: 4)

struct SplitGranularityTests {
    @Test func theNotchesKeepTheShareTheBoardShowedAndNeverLessThanOnePart() {
        #expect([1, 2, 3, 4, 5].map { SplitGranularity.target(finest: 15, notch: $0) } == [4, 6, 8, 11, 15])
        #expect([1, 2, 3].map { SplitGranularity.target(finest: 10, notch: $0, of: 3) } == [4, 7, 10])
        #expect(SplitGranularity.target(finest: 2, notch: 1) == 1)
        #expect(SplitGranularity.target(finest: 0, notch: 3) == 0)
        // Out of range notches are the ends; other notch counts spread evenly.
        #expect(SplitGranularity.target(finest: 20, notch: 9) == 20 && SplitGranularity
            .target(finest: 20, notch: 0) == 5)
        #expect(SplitGranularity.share(notch: 4, of: 4) == 1)
    }

    @Test func coarserNotchesMergeTheSameGroupFirstAndEveryNotchKeepsAllTheWork() {
        let draft = finest()
        let total = draft.parts.reduce(0) { $0 + $1.minutes }
        for notch in 1 ... 5 {
            let (coarse, merged) = draft.coarsened(notch: notch)
            #expect(coarse.active.count == SplitGranularity.target(finest: 15, notch: notch))
            #expect(coarse.parts.reduce(0) { $0 + $1.minutes } == total)
            // Every finest part is in exactly one merged part, and nothing waits for itself or for a ghost.
            let ids = Set(coarse.parts.map(\.id))
            let covered = coarse.parts.flatMap { merged.originals(of: $0.id) }
            #expect(Set(covered) == Set(draft.parts.map(\.id)) && covered.count == 15)
            #expect(coarse.parts.allSatisfy { part in
                part.task.after.allSatisfy { ids.contains($0) && $0 != part.id }
            })
            #expect(SwarmPlan.cycle(coarse.parts.map(\.task)) == nil)
            #expect(coarse.parts.allSatisfy { !$0.task.after.contains($0.id) })
        }
        // The finest notch is the split as it was.
        #expect(draft.coarsened(notch: 5).draft == draft)
    }

    @Test func fiveGroupsOfThreeBecomeFiveWhenOneGroupMergesAndTheGroupNamesThePart() {
        let (coarse, merged) = finest().coarsened(notch: 1)
        // 4 parts: merging stays inside groups while it can, so the groups' names are the parts' titles.
        #expect(coarse.active.count == 4)
        let titles = Set(coarse.parts.map(\.title))
        #expect(titles.isSuperset(of: ["Targets", "Anchors", "Redirects"]))
        #expect(merged.members.values.allSatisfy { $0.count >= 2 })
        let (six, _) = finest().coarsened(notch: 2)
        #expect(six.active.count == 6)
    }

    @Test func mergingIsDeterministicWhateverTheOrderTheModelListedTheParts() {
        let draft = finest()
        let again = finest().coarsened(notch: 2)
        #expect(draft.coarsened(notch: 2).draft == again.draft)
        #expect(draft.coarsened(notch: 2).merged == again.merged)
    }

    @Test func aPartBetweenTwoIsNeverMergedAcrossBecauseThatWouldMakeACircle() {
        // a -> b -> c, and a -> c: merging a with c would leave b waiting for and being waited on by the merge.
        // The two small ones are the cheapest pair, but the big one sits between them.
        let parts = [
            part("a", minutes: 30),
            part("b", minutes: 600, after: ["a"]),
            part("c", minutes: 30, after: ["b", "a"]),
        ]
        let merged = SplitGranularity.merge(parts, to: 2)
        #expect(merged.parts.count == 2)
        #expect(!merged.members.values.contains(["g/a", "g/c"]))
        #expect(SwarmPlan.cycle(merged.parts.map(\.task)) == nil)
        let one = SplitGranularity.merge(parts, to: 1)
        #expect(one.parts.count == 1 && one.parts[0].task.after.isEmpty)
        #expect(one.members.values.first?.sorted() == ["g/a", "g/b", "g/c"])
    }

    @Test func partsOfOneRepoMergeBeforePartsOfDifferentOnesAndLaterPartsAreLeftAlone() {
        let parts = [
            part("api", repo: "engine"), part("ui", repo: "site"), part("db", repo: "engine"),
            SplitPart(
                task: SwarmTask(id: "g/later", title: "later", phase: "Build", estimate: 30),
                repo: "engine",
                later: true
            ),
        ]
        let merged = SplitGranularity.merge(parts, to: 2)
        #expect(merged.parts.count == 3 && merged.parts.contains { $0.later })
        #expect(merged.members.values.contains(["g/api", "g/db"]))
        #expect(merged.parts.first { $0.id == "g/ui" } != nil)
    }

    @Test func aMergedPartAddsUpEstimatesDoneWhenLinesAndContext() {
        var a = part("a", minutes: 60, group: "G")
        a.context = ["store/"]
        var b = part("b", minutes: 90, group: "G")
        b.context = ["store/", "decision: online"]
        let merged = SplitGranularity.merge([a, b], to: 1).parts[0]
        #expect(merged.minutes == 150 && merged.size == .m)
        #expect(merged.task.doneWhen == ["a works", "b works"])
        #expect(merged.context == ["store/", "decision: online"])
        #expect(merged.title == "G" && merged.id == "g/a")
        // Without a shared group the title says both, and a long pair says how many.
        let long = SplitGranularity.merge(
            [part("a-very-long-title-for-the-first-part-of-it"), part("another-long-title-for-a-second-part-x")],
            to: 1
        )
        #expect(long.parts[0].title.hasSuffix("and 1 more"))
        #expect(SplitGranularity.merge([part("x"), part("y")], to: 1).parts[0].title == "x and y")
    }

    @Test func theSplitCallsGroupIsReadAndKept() throws {
        let draft = try SplitDraft.parse(
            #"{"parts": [{"id": "a", "title": "A", "group": "Targets"}, {"id": "b", "title": "B"}]}"#,
            goal: "g"
        )
        #expect(draft.parts.map(\.group) == ["Targets", nil])
    }
}

struct SplitDistributionTests {
    @Test func moreBudgetBuysMoreAgentsAndTheBoardSaysHowMany() {
        let draft = finest()
        let fleet = [free, codex, paid]
        let rich = SplitDistribution.make(
            finest: draft, settings: GettingItDone(granularity: 5, budget: 100), fleet: fleet, records: [], care: nil
        )
        #expect(rich.agentCount == 3 && rich.fits && rich.agents.count == 3)
        let poor = SplitDistribution.make(
            finest: draft, settings: GettingItDone(granularity: 5, budget: 10), fleet: fleet, records: [], care: nil
        )
        // The metered agent costs real money: with $5 the goal is spread over what costs nothing extra.
        #expect(poor.agentCount < 3)
        #expect(!poor.agents.contains(paid))
        #expect(poor.fits)
        #expect(poor.hours >= rich.hours)
        #expect(rich.fitLine.contains("3 agents fit") && poor.fitLine.contains("fit"))
    }

    @Test func whenNothingFitsTheSmallestSpreadIsShownAndSaysItIsOverBudget() {
        let draft = SplitDraft(parts: [part("a", minutes: 600), part("b", minutes: 600)])
        let only = SplitDistribution.make(
            finest: draft, settings: GettingItDone(budget: 5), fleet: [paid], records: [], care: nil
        )
        #expect(only.agentCount == 1 && !only.fits && only.unspent == 0)
        #expect(only.workers == 80)
        #expect(only.fitLine.contains("over this budget"))
        // No agents at all is still a distribution: the parts, unassigned.
        let none = SplitDistribution.make(
            finest: draft,
            settings: GettingItDone(granularity: 5),
            fleet: [],
            records: [],
            care: nil
        )
        #expect(none.agentCount == 0 && none.agents.isEmpty && none.draft.active.count == 2)
    }

    @Test func theLeadAndTheReviewsCountAgainstTheBudget() {
        let draft = SplitDraft(parts: [part("a", minutes: 120), part("b", minutes: 120)])
        let base = SplitDistribution.make(
            finest: draft, settings: GettingItDone(lead: .economy), fleet: [free], records: [], care: nil
        )
        let strong = SplitDistribution.make(
            finest: draft, settings: GettingItDone(lead: .strong), fleet: [free], records: [],
            care: CarePlan.of(.thorough, profile: nil)
        )
        #expect(base.workers == 0 && base.lead == LeadTier.economy.dollars(hours: base.hours))
        #expect(strong.lead > base.lead && strong.reviews > 0)
        #expect(strong.spend == strong.workers + strong.reviews + strong.lead)
    }

    @Test func coarserGranularityMeansFewerPartsOnTheBoardAndTheSameWork() {
        let draft = finest()
        let fine = SplitDistribution.make(
            finest: draft, settings: GettingItDone(granularity: 5), fleet: [free, codex], records: [], care: nil
        )
        let coarse = SplitDistribution.make(
            finest: draft, settings: GettingItDone(granularity: 1), fleet: [free, codex], records: [], care: nil
        )
        #expect(fine.draft.active.count == 15 && coarse.draft.active.count == 4)
        #expect(fine.finest == 15 && coarse.finest == 15 && coarse.notch == 1)
        #expect(abs(fine.schedule.alone - coarse.schedule.alone) < 1e-9)
        #expect(coarse.draft.active.allSatisfy { $0.agent != nil })
    }

    @Test func partsYouPinnedStayOnTheirAgentEvenOffTheBudgetsPool() {
        var draft = SplitDraft(parts: [part("a"), part("b"), part("c")])
        draft.update("g/b") {
            $0.task.owner = GoalItem.Owner(agent: "gemini")
            $0.pinned = true
        }
        let result = SplitDistribution.make(
            finest: draft, settings: GettingItDone(granularity: 5, budget: 100), fleet: [free, codex, paid],
            records: [],
            care: nil
        )
        #expect(result.draft.part("g/b")?.agent == "gemini")
        // Merged into a part you did not place, it still keeps the agent you chose.
        let merged = SplitGranularity.merge(draft.parts, to: 1).parts[0]
        #expect(merged.agent == "gemini" && merged.pinned)
    }

    @Test func theSameInputsGiveTheSameDistribution() {
        let draft = finest()
        let one = SplitDistribution.make(
            finest: draft,
            settings: GettingItDone(),
            fleet: [free, codex, paid],
            records: [],
            care: nil
        )
        let two = SplitDistribution.make(
            finest: draft,
            settings: GettingItDone(),
            fleet: [paid, codex, free],
            records: [],
            care: nil
        )
        #expect(one.draft == two.draft && one.agentCount == two.agentCount)
    }
}

struct FineSplitCallTests {
    @Test func theFineSplitIsAskedOnceAtTheFinestLevelWithGroupsAndEveryNotchIsMadeFromIt() async throws {
        #expect(WizardCalls.fineSplitSystem.contains("\"group\"") && WizardCalls.fineSplitSystem.contains("never L"))
        let calls = WizardCalls(run: WizardFixtures.calls)
        let (draft, cost) = try await calls.splitFinest(
            plan: WizardFixtures.wizard(at: .split).plan.current!, criteria: ["c"], repos: [],
            goal: WizardFixtures.goalID, version: 1
        )
        #expect(cost.step == .split)
        #expect(draft.parts.count == 6)
        #expect(Set(draft.parts.compactMap(\.group)) == ["Redirects", "Validator", "Docs"])
        // The coarsest notch: one part per group first, so three groups become three parts; never a model call.
        let (three, merged) = draft.coarsened(notch: 1)
        #expect(three.active.count == 2 && merged.members.count >= 1)
        let (all, _) = draft.coarsened(notch: 5)
        #expect(all.active.count == 6)
        let titles = three.parts.map(\.title).joined(separator: " ")
        // A group of several parts takes the group's name; a part alone keeps its own.
        #expect(["Redirects", "Validator"].allSatisfy { titles.contains($0) })
    }
}
