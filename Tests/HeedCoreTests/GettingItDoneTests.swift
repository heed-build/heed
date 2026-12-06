import Foundation
@testable import HeedCore
import Testing

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

struct GettingItDoneTests {
    // MARK: Autonomy

    @Test func fourNotchesSetWhatThreeRowsSet() {
        #expect(GoalAutonomy.allCases.map(\.notch) == [1, 2, 3, 4])
        #expect(GoalAutonomy(notch: 3) == .onlyWhenStuck && GoalAutonomy(notch: 5) == nil)
        #expect(GoalAutonomy.allCases.map(\.care) == [.thorough, .standard, .quick, .quick])
        #expect(GoalAutonomy.allCases.map(\.merge) == [.askMe, .heed, .heed, .heed])
        #expect(GoalAutonomy.allCases.map(\.asksEverything) == [true, false, false, false])
        #expect(GoalAutonomy.allCases.map(\.swarm) == [.eachPhase, .planChanges, .toTheEnd, .toTheEnd])
        #expect(GoalAutonomy.default == .planChanges)
    }

    @Test func handsOffKeepsTheAlwaysYoursAtEveryNotch() {
        #expect(Set(GoalAutonomy.alwaysYours) == [.goal, .limits, .deleteData, .mergeMain, .moreAgentsOrTime])
        let questions: [(String, SwarmAuthority.Category)] = [
            ("Is the goal still right?", .goal), ("Raise the budget to $80?", .limits),
            ("Delete the old data?", .deleteData), ("Merge this to main?", .mergeMain),
            ("Spawn another agent?", .moreAgentsOrTime),
        ]
        for autonomy in GoalAutonomy.allCases {
            for (text, category) in questions {
                let verdict = SwarmAuthority.classify(
                    text, asker: .worker("g/a"), to: .lead, peer: "g/b", autonomy: autonomy
                )
                #expect(verdict.category == category)
                #expect(verdict.ladder == [.you], "\(category) at \(autonomy)")
                #expect(!SwarmAuthority.controllerMay(category, at: autonomy))
            }
        }
    }

    @Test func theControllerGetsMoreOfTheLadderAsYouHandOver() {
        func ladder(
            _ text: String,
            _ asker: SwarmAuthority.Asker,
            _ autonomy: GoalAutonomy
        ) -> [SwarmAuthority.Answerer] {
            SwarmAuthority.classify(text, asker: asker, autonomy: autonomy).ladder
        }
        let worker = SwarmAuthority.Asker.worker("g/a")
        // A reversible choice: the controller, except when you want to see every question.
        #expect(ladder("Name it A or B?", worker, .askMe) == [.you])
        #expect(ladder("Name it A or B?", worker, .planChanges) == [.controller, .you])
        #expect(ladder("Name it A or B?", worker, .handsOff) == [.controller, .you])
        // What heed cannot place: yours until only-when-stuck.
        #expect(ladder("Where is it?", worker, .planChanges) == [.you])
        #expect(ladder("Where is it?", worker, .onlyWhenStuck) == [.controller, .you])
        #expect(ladder("Where is it?", worker, .handsOff) == [.controller, .you])
        // A worker's scope question: the lead, then the controller once you hand over.
        #expect(ladder("Split this task?", worker, .planChanges) == [.lead, .you])
        #expect(ladder("Split this task?", worker, .onlyWhenStuck) == [.lead, .controller, .you])
        // The lead's own scope question: yours, until hands off.
        #expect(ladder("Split this task?", .lead, .onlyWhenStuck) == [.you])
        #expect(ladder("Split this task?", .lead, .handsOff) == [.controller, .you])
        // The default is today's behaviour.
        #expect(SwarmAuthority.classify("Name it A or B?", asker: worker).ladder == [.controller, .you])
    }

    @Test func theControllerAnswersByTheNotchAndAskMeBeatsAnExplicitDraftOnItsOwn() async {
        let row = SwarmSteer(
            id: 1, swarm: "g/swarm-1", goal: "g", at: t0, actor: .lead, kind: .question, text: "Where is it?",
            state: .pending, options: ["a", "b"]
        )
        let decider = FixedDecider(choice: "a")
        let own = await SwarmController.decide(
            row, category: .other, history: [], decider: decider, autonomy: .planChanges
        )
        if case .decline = own {} else { Issue.record("heed cannot place it: the controller declines at the default") }
        let handed = await SwarmController.decide(
            row, category: .other, history: [], decider: decider, autonomy: .onlyWhenStuck
        )
        if case let .answer(choice, _) = handed { #expect(choice == "a") } else { Issue.record("it answers") }
        // Asked by you, it may still suggest at the strictest notch.
        let asked = await SwarmController.decide(
            row, category: .implementation, history: [], decider: decider, mode: .askedByYou, autonomy: .askMe
        )
        if case .answer = asked {} else if case .suggest = asked {} else { Issue.record("you asked it") }
    }

    @Test func swarmsFromBeforeTheSliderBehaveExactlyAsTheyDid() {
        var settings = SwarmSettings()
        #expect(settings.effectiveAutonomy == .planChanges)
        // Whether a plan change waits for you was never the notch's business: those settings keep their meaning.
        settings.autonomy = .toTheEnd
        #expect(settings.effectiveAutonomy == .planChanges)
        settings.autonomy = .eachPhase
        #expect(settings.effectiveAutonomy == .planChanges)
        settings.askEverything = true
        #expect(settings.effectiveAutonomy == .askMe)
        settings.notch = .handsOff
        #expect(settings.effectiveAutonomy == .handsOff)
    }

    @Test func settingsWithTheNotchAndTheLeadTierSurviveAnEncodeAndOldOnesDecode() throws {
        var settings = SwarmSettings()
        settings.notch = .handsOff
        settings.leadTier = .strong
        let back = try JSONDecoder().decode(SwarmSettings.self, from: JSONEncoder().encode(settings))
        #expect(back.notch == .handsOff && back.leadTier == .strong)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as? [String: Any])
        json["notch"] = nil
        json["leadTier"] = nil
        let old = try JSONDecoder().decode(SwarmSettings.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.notch == nil && old.leadTier == nil)
    }

    @Test func aQuestionAskedOnAHandsOffSwarmClimbsADifferentLadder() async throws {
        let ops = try GoalOps.inMemory()
        let goal = try await ops.create(title: "Faster", statement: "", now: t0)
        var settings = SwarmSettings()
        settings.notch = .handsOff
        let swarm = try await ops.startSwarm(goal: goal.id, settings: settings, now: t0)
        let asked = try await ops.ask(swarm: swarm.id, question: "Where is it?", from: .lead, now: t0)
        #expect(asked.ladder == ["controller", "you"])
    }

    // MARK: Settings

    @Test func theSlidersClampAndSnapToTheirNotchesAndSteps() {
        #expect(GettingItDone().granularity == 3 && GettingItDone().budget == 25)
        #expect(GettingItDone(granularity: 9).granularity == 5 && GettingItDone(granularity: 0).granularity == 1)
        #expect(GettingItDone(budget: 3).budget == 5 && GettingItDone(budget: 500).budget == 100)
        #expect(GettingItDone(budget: 27).budget == 25 && GettingItDone(budget: 28).budget == 30)
        #expect(GettingItDone(autonomy: .askMe).care == .thorough)
    }

    @Test func goStartsHelpersOnlyWithTheNotchTheLeadAndTheBudgetWrittenIn() throws {
        let draft = SplitDraft(parts: [
            part("a", minutes: 60), part("b", minutes: 60, after: ["a"]), part("c", minutes: 120),
        ])
        let fleet = [FleetAgent(id: "claude", model: "opus", plan: .subscription)]
        let settings = GettingItDone(granularity: 5, budget: 50, autonomy: .handsOff, lead: .strong)
        let distribution = SplitDistribution.make(
            finest: draft, settings: settings, fleet: fleet, records: [], care: nil
        )
        let care = CarePlan.of(settings.care, profile: nil)
        let launch = settings.launch(
            distribution: distribution,
            care: care,
            repos: ["acme/engine"],
            defaultAgent: "claude"
        )
        let swarm = launch.settings
        #expect(swarm.notch == .handsOff && swarm.autonomy == .toTheEnd && swarm.leadTier == .strong)
        #expect(swarm.lead.model == "opus")
        #expect(swarm.limits.dollars == 50)
        #expect(swarm.merge == .heed && !swarm.askEverything && swarm.care == .quick)
        #expect(swarm.helpers == draft.active.map(\.id))
        #expect(launch.tasks.count == 3)
        let askMe = GettingItDone(autonomy: .askMe)
        let asked = askMe.launch(
            distribution: distribution,
            care: CarePlan.of(.thorough, profile: nil),
            repos: [],
            defaultAgent: "claude"
        )
        #expect(asked.settings.askEverything && asked.settings.merge == .off && asked.settings.autonomy == .eachPhase)
    }

    // MARK: The lead

    @Test func theLeadTierNamesTheModelAndCountsInTheBudget() {
        #expect(LeadTier.default == .standard)
        #expect(LeadTier.allCases.map { $0.model(agent: "claude") } == [
            LLMTier.cheap.model(agent: "claude"),
            "sonnet",
            "opus",
        ])
        #expect(LeadTier.standard.dollars(hours: 10) == 4)
        #expect(LeadTier.strong.dollars(hours: -1) == 0)
        #expect(LeadTier.standard.next == .strong && LeadTier.strong.next == nil)
    }

    @Test func aComplexPlanIsOfferedTheNextTierAndASimpleOneIsNot() {
        #expect(LeadSuggestion.of(PlanComplexity(items: 8)) == nil)
        #expect(LeadSuggestion.of(PlanComplexity(items: 12, depth: 3, unsure: 1)) == nil)
        // Points add: 15 items (2) and a deep chain (1).
        let big = LeadSuggestion.of(PlanComplexity(items: 15, depth: 6))
        #expect(big?.tier == .strong && big?.reason.contains("15 items") == true)
        #expect(big?.reason.contains("a chain of 6") == true)
        #expect(LeadSuggestion.of(PlanComplexity(items: 10, depth: 2, unsure: 3, repos: 1, stakes: nil)) == nil)
        #expect(LeadSuggestion.of(PlanComplexity(items: 10, depth: 2, unsure: 3, repos: 3)) != nil)
        #expect(LeadSuggestion.of(PlanComplexity(items: 4, unsure: 5, stakes: .publicAPI)) != nil)
        // Nothing above the top tier; the economy lead is offered standard.
        #expect(LeadSuggestion.of(PlanComplexity(items: 20, depth: 8), current: .strong) == nil)
        #expect(LeadSuggestion.of(PlanComplexity(items: 20, depth: 8), current: .economy)?.tier == .standard)
    }

    @Test func complexityIsReadFromThePlanItself() {
        let items = (1 ... 6).map { PlanItem(
            id: "p\($0)",
            title: "i\($0)",
            after: $0 > 1 ? ["p\($0 - 1)"] : [],
            unsure: $0 < 4 ? "?" : nil
        ) }
        let complexity = PlanComplexity(plan: WizardPlan(title: "T", items: items), repos: 2)
        #expect(complexity.items == 6 && complexity.depth == 6 && complexity.unsure == 3 && complexity.repos == 2)
        #expect(complexity.points == 2)
        // A plan of lines alone is a chain of nothing.
        #expect(PlanComplexity(plan: WizardPlan(title: "T", steps: ["a", "b"])).depth == 1)
        // A circle in a model's items does not loop.
        let circle = [PlanItem(id: "a", title: "a", after: ["b"]), PlanItem(id: "b", title: "b", after: ["a"])]
        #expect(PlanComplexity(plan: WizardPlan(title: "T", items: circle)).items == 2)
    }

    // MARK: GitHub tracking

    @Test func trackingIsOffUntilARepoIsPickedAndSaysWhatItPublishes() {
        #expect(GoalTracking.off.problem == nil && GoalTracking.off.preview(parts: 3) == nil)
        #expect(GoalTracking(on: true).problem != nil)
        #expect(GoalTracking(on: true, repo: "not a repo").repo == nil)
        let tracking = GoalTracking(on: true, repo: "acme/docs-planning")
        #expect(tracking.problem == nil)
        #expect(tracking.preview(parts: 8) == "heed will publish a meta issue and 8 sub-issues in acme/docs-planning.")
        var meta = tracking
        meta.subIssues = .none
        #expect(meta.preview(parts: 8) == "heed will publish a meta issue in acme/docs-planning.")
        #expect(TrackerCheck(repo: "a/b").line.contains("you can write"))
        #expect(TrackerCheck(repo: "a/b", problem: "a/b is archived").line == "a/b is archived")
    }

    @Test func aNewGoalsTrackingComesFromTheConfig() {
        var config = GoalMirrorSettings()
        #expect(GoalTracking.defaults(config, repo: "acme/engine") == .off)
        config.tracker = "acme/docs-planning"
        #expect(GoalTracking.defaults(config, repo: "acme/engine") == GoalTracking(
            on: false,
            repo: "acme/docs-planning"
        ))
        config.on = true
        #expect(GoalTracking.defaults(config, repo: "acme/engine").on)
        // The tracker may be any repo in the org, not one the work happens in.
        config.trackers["acme"] = "acme/planning"
        #expect(GoalTracking.defaults(config, repo: "acme/engine").repo == "acme/planning")
    }

    @Test func applyingTheRowSetsTheTrackerThenTheSubIssuesThenTurnsMirroringOn() async throws {
        let ops = try GoalOps.inMemory()
        let goal = try await ops.create(title: "Faster", statement: "", now: t0)
        #expect(try await ops.tracking(of: goal.id) == .off)
        await #expect(throws: GoalMirrorError.self) {
            try await ops.apply(tracking: GoalTracking(on: true), goal: goal.id, now: t0)
        }
        var tracking = GoalTracking(on: true, repo: "acme/docs-planning", subIssues: .none)
        let state = try await ops.apply(tracking: tracking, goal: goal.id, now: t0)
        #expect(state.on && state.subIssues == .none && state.repo == "acme/docs-planning")
        #expect(try await ops.tracking(of: goal.id) == tracking)
        // Another tracker starts over there but the choice of sub-issues stays.
        tracking.repo = "acme/other"
        _ = try await ops.apply(tracking: tracking, goal: goal.id, now: t0)
        #expect(try await ops.mirror(of: goal.id).subIssues == .none)
        // Off leaves the repo and writes nothing more.
        _ = try await ops.apply(tracking: GoalTracking(on: false, repo: "acme/other"), goal: goal.id, now: t0)
        #expect(try await ops.mirror(of: goal.id).on == false)
    }

    @Test func aMirrorWithoutSubIssuesMakesTheMetaIssueAlone() async throws {
        let ops = try GoalOps.inMemory()
        let goal = try await ops.create(title: "Faster", statement: "", now: t0)
        _ = try await ops.addItem(goal: goal.id, title: "Part one", source: .you, now: t0)
        _ = try await ops.addItem(goal: goal.id, title: "Part two", source: .you, now: t0)
        let snapshot = try await ops.snapshot()
        let doc = try #require(snapshot.docs[goal.id])
        let item = try #require(snapshot.goal(goal.id))
        let all = GoalMirrorRender.specs(
            goal: item, doc: doc, snapshot: snapshot, lenses: [], requiredLenses: []
        )
        #expect(all.count == 3)
        let metaOnly = GoalMirrorRender.specs(
            goal: item, doc: doc, snapshot: snapshot, lenses: [], requiredLenses: [], subIssues: .none
        )
        #expect(metaOnly.map(\.key) == [.meta])
        // An old state, saved before the choice, still means one per part.
        #expect(GoalMirrorState().subIssues == .perPart)
    }

    // MARK: Helpers

    private func part(_ slug: String, minutes: Int, after: [String] = []) -> SplitPart {
        SplitPart(
            task: SwarmTask(
                id: "g/\(slug)", title: slug, phase: "Build", estimate: minutes, after: after.map { "g/\($0)" }
            ),
            repo: "acme/engine"
        )
    }
}

private struct FixedDecider: Decider {
    var choice: String
    func decide(subject _: String, state _: String, questions: [String: Question]) async throws -> [String: Answer] {
        questions.mapValues { _ in Answer(
            choice: choice,
            probability: 0.9,
            probabilities: [choice: 0.9],
            confidence: 0.9
        ) }
    }
}
