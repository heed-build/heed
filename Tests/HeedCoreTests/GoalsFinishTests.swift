import Foundation
@testable import HeedCore
import Testing

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func part(
    _ id: String, _ number: String, state: SwarmTaskStatus.State, agent: String? = "codex", reason: String? = nil,
    after: [String] = []
) -> GoalRailModel.Part {
    GoalRailModel.Part(
        id: id, number: number, title: "Part \(number)", agent: agent, state: state, reason: reason, phase: "Build",
        after: after, estimate: 120
    )
}

private func worker(_ task: String, started: Date, ended: Date? = nil) -> SwarmWorker {
    SwarmWorker(
        id: "w-\(task)", task: task, owner: GoalItem.Owner(agent: "codex"), host: "s1", repo: "a/b", branch: "b",
        base: "main", worktree: "/w", startedAt: started, endedAt: ended
    )
}

private func call(_ tool: String, _ input: String, at: Date, error: Bool = false) -> SwarmActivityLine {
    SwarmActivityLine(
        at: at,
        kind: .tool(ToolCall(tool: tool, input: input, error: error, digest: error ? "boom" : nil))
    )
}

struct WorkerGlanceTests {
    @Test func aWorkingPartShowsWhatItsAgentDoesItsFilesAndTheLinesItLeft() {
        let now = t0.addingTimeInterval(3600)
        let activity = [
            call("Read", "src/a.cs", at: t0.addingTimeInterval(60)),
            call("Bash", "dotnet test", at: t0.addingTimeInterval(1800), error: true),
            call("Edit", "src/b.cs", at: t0.addingTimeInterval(3000)),
            SwarmActivityLine(at: t0.addingTimeInterval(3300), kind: .files(
                FileActivity(files: ["src/b.cs", "src/c.cs"], insertions: 12, deletions: 3)
            )),
        ]
        let glance = WorkerGlance(
            part: part("g/p", "2", state: .working), activity: activity, worker: worker("g/p", started: t0), live: true,
            stuck: nil, pull: nil, now: now
        )
        #expect(glance.doing == "Edit(src/b.cs)")
        #expect(glance.recent.map(\.text).first == "Edit(src/b.cs)")
        #expect(glance.recent.count == 3 && glance.recent.contains { $0.error })
        #expect(glance.files == ["src/b.cs", "src/c.cs"] && glance.changes == "2 files · +12 −3")
        #expect(glance.elapsed == 3600 && glance.canOpen && !glance.stuck)
        #expect(glance.stateWord == "working")
    }

    @Test func linesFromAnEarlierWorkerAreNotThisOnesAndANonLivePartHasNoSessionToOpen() {
        let activity = [call("Edit", "old.cs", at: t0), call("Edit", "new.cs", at: t0.addingTimeInterval(600))]
        let glance = WorkerGlance(
            part: part("g/p", "2", state: .stalled, reason: "its worker ended without a PR"), activity: activity,
            worker: worker("g/p", started: t0.addingTimeInterval(300), ended: t0.addingTimeInterval(900)), live: false,
            stuck: nil, pull: nil, now: t0.addingTimeInterval(5000)
        )
        #expect(glance.recent.map(\.text) == ["Edit(new.cs)"])
        #expect(glance.doing == nil && !glance.canOpen)
        // It ran until it ended, not until now.
        #expect(glance.elapsed == 600)
        #expect(glance.reason == "its worker ended without a PR")
    }

    @Test func aStuckSignalOutranksTheScheduleAndIsTheReason() {
        let glance = WorkerGlance(
            part: part("g/p", "3", state: .working), activity: [], worker: worker("g/p", started: t0), live: true,
            stuck: "the same error 3 times", pull: nil, now: t0.addingTimeInterval(60)
        )
        #expect(glance.stuck && glance.stateWord == "looks stuck" && glance.reason == "the same error 3 times")
    }

    @Test func aWaitingPartSaysWhatItWaitsFor() {
        let glance = WorkerGlance(
            part: part("g/p", "4", state: .waiting, after: ["1", "2"]), activity: [], worker: nil, live: false,
            stuck: nil, pull: nil, now: t0
        )
        #expect(glance.reason == "waits for 1, 2" && glance.elapsed == nil && glance.elapsedText == "not started")
    }

    @Test func recentLinesAreCappedNewestFirst() {
        let lines = (0 ..< 20).map { call("Read", "f\($0)", at: t0.addingTimeInterval(Double($0))) }
        let glance = WorkerGlance(
            part: part("g/p", "1", state: .working), activity: lines, worker: nil, live: true, stuck: nil, pull: nil,
            now: t0.addingTimeInterval(100)
        )
        #expect(glance.recent.count == WorkerGlance.recentLimit && glance.recent.first?.text == "Read(f19)")
    }
}

struct GoalDockPlanTests {
    @Test func aFailedGoalsDockOffersWhatGetsItGoingAgain() {
        let lost = GoalStateNotice.of(.failed, line: "lead lost", leadLost: true)
        let labels = GoalDockPlan.actions(phase: .failed, notice: lost).map(\.label)
        #expect(labels == ["Restart", "Terminal", "GOAL.md"])
        let stopped = GoalStateNotice.of(.failed, line: "done-when unmet", leadLost: false)
        #expect(GoalDockPlan.actions(phase: .failed, notice: stopped).map(\.label) == [
            "Start a follow-up",
            "GOAL.md",
        ])
    }

    @Test func everyOtherStateKeepsItsOwnButtons() {
        func labels(_ phase: GoalPhase) -> [String] { GoalDockPlan.actions(phase: phase, notice: nil).map(\.label) }
        #expect(labels(.running) == ["Add a task", "Change pace", "GOAL.md", "Pause"])
        #expect(labels(.paused) == ["Add a task", "Change pace", "GOAL.md", "Resume"])
        #expect(labels(.stalled).count == 4 && labels(.needsYou).count == 4)
        #expect(labels(.done) == ["GOAL.md"])
    }

    @Test func theTabsDotIsRedForFailedAmberForWhatNeedsYou() {
        #expect(GoalDockPlan.tab(name: "docs", phase: .failed).mark == .lit(.fail))
        #expect(GoalDockPlan.tab(name: "docs", phase: .stalled).mark == .lit(.block))
        #expect(GoalDockPlan.tab(name: "docs", phase: .needsYou).mark == .lit(.block))
        #expect(GoalDockPlan.tab(name: "docs", phase: .running).mark == .working)
        #expect(GoalDockPlan.tab(name: "docs", phase: .done).mark == .none)
        #expect(GoalDockPlan.tab(name: "docs", phase: .failed).text == "docs · failed")
    }
}

struct LeadUpdateStyleTests {
    @Test func theStyleIsReadFromAWordAndDefaultsToCard() {
        #expect(LeadUpdateStyle(word: "prose") == .prose && LeadUpdateStyle(word: "card") == .card)
        #expect(LeadUpdateStyle(word: nil) == .card && LeadUpdateStyle(word: "table") == .card)
        #expect(LeadUpdateStyle.card.other == .prose && LeadUpdateStyle.prose.other == .card)
    }

    @Test func proseIsTheCardsNumbersInASentenceThenTheLeadsWords() {
        let pulse = LeadPulse(done: 3, total: 8, barsMet: 2, barsTotal: 4, finishHours: 14, spend: 7)
        let text = pulse.prose(since: "Parts 1 and 2 merged.", next: "Part 4 runs next.", elapsed: 4.5)
        #expect(text == "Update at 4 h 30: 3 of 8 parts done, 2 of 4 bars met, about 14 h left, $7.00 spent. "
            + "Parts 1 and 2 merged. Part 4 runs next.")
    }

    @Test func proseLeavesOutWhatHasNoNumber() {
        let pulse = LeadPulse(done: 8, total: 8, spend: 0.5)
        #expect(pulse.prose(since: "", next: "Nothing is running.") == "Update: 8 of 8 parts done, $0.50 spent. "
            + "Nothing is running.")
    }
}

struct BarMarkerTests {
    @Test func theMarkerSetsHalfPointsAndNeverOffOrPastTen() {
        #expect(GoalBarTable.bar(atFraction: 0.5) == 5)
        #expect(GoalBarTable.bar(atFraction: 0.731) == 7.5)
        #expect(GoalBarTable.bar(atFraction: 0.7) == 7)
        #expect(GoalBarTable.bar(atFraction: -2) == 0.5 && GoalBarTable.bar(atFraction: 0) == 0.5)
        #expect(GoalBarTable.bar(atFraction: 3) == 10)
    }
}

struct ItemResplitTests {
    private func task(_ id: String, item: String?, after: [String] = [], minutes: Int = 60) -> SwarmTask {
        SwarmTask(
            id: "g/\(id)", title: id, phase: "Build", owner: GoalItem.Owner(agent: "codex"), estimate: minutes,
            after: after.map { "g/\($0)" }, item: item
        )
    }

    private var plan: [SwarmTask] {
        [
            task("a", item: "p1"), task("b", item: "p2", after: ["a"]), task("c", item: "p2", after: ["b"]),
            task("d", item: "p3", after: ["c"]),
        ]
    }

    private func outcome(
        _ started: Set<String>, new: [SwarmTask]? = nil
    ) throws -> ItemResplit.Outcome {
        let replacement = new ?? [task("b1", item: nil), task("b2", item: nil, after: ["b1"])]
        return try ItemResplit.apply(
            item: "p2", title: "Item two", new: replacement, to: plan, done: ["g/a"], started: started.union(["g/a"]),
            autonomy: .toTheEnd, dollarsPerHour: 2
        ).get()
    }

    @Test func theUnstartedPartsAreReplacedWhereTheFirstWasAndTheRestAreUntouched() throws {
        let result = try outcome([])
        #expect(result.tasks.map(\.id) == ["g/a", "g/b1", "g/b2", "g/d"])
        #expect(result.replaced == ["g/b", "g/c"] && result.added == ["g/b1", "g/b2"])
        #expect(result.tasks.first { $0.id == "g/a" } == plan[0])
        #expect(result.tasks.count(where: { $0.item == "p2" }) == 2)
    }

    @Test func theNewPartsWaitForWhatTheReplacedOnesWaitedForAndWhatWaitedForThemWaitsForTheLast() throws {
        let result = try outcome([])
        let byID = Dictionary(uniqueKeysWithValues: result.tasks.map { ($0.id, $0) })
        #expect(byID["g/b1"]?.after == ["g/a"])
        #expect(byID["g/b2"]?.after == ["g/b1"])
        #expect(byID["g/d"]?.after == ["g/b2"])
        #expect(byID["g/b1"]?.owner == plan[1].owner && byID["g/b1"]?.phase == "Build")
    }

    @Test func aStartedPartIsNeverChangedAndItsBlockersStayItsOwn() throws {
        let result = try outcome(["g/b"])
        #expect(result.replaced == ["g/c"])
        #expect(result.tasks.contains(plan[1]))
        let byID = Dictionary(uniqueKeysWithValues: result.tasks.map { ($0.id, $0) })
        // The new parts wait for what the replaced part waited for: the started part.
        #expect(byID["g/b1"]?.after == ["g/b"])
    }

    @Test func anItemWithEveryPartStartedOrWithNoPartsIsRefused() {
        let all = ItemResplit.apply(
            item: "p2", title: "Item two", new: [task("x", item: nil)], to: plan, done: [],
            started: ["g/b", "g/c"], autonomy: .toTheEnd, dollarsPerHour: nil
        )
        guard case let .failure(refusal) = all else {
            Issue.record("a started item was split again")
            return
        }
        #expect(refusal.description.contains("has started"))
        let none = ItemResplit.apply(
            item: "p9", title: "Item nine", new: [task("x", item: nil)], to: plan, done: [], started: [],
            autonomy: .toTheEnd, dollarsPerHour: nil
        )
        guard case let .failure(missing) = none else {
            Issue.record("an unknown item was split")
            return
        }
        #expect(missing.description.contains("no part carries out"))
        #expect(ItemResplit.check(item: "p2", title: "t", tasks: plan, started: []) == nil)
    }

    @Test func aNewIdThatClashesWithAPartThatStaysIsNumbered() throws {
        let result = try outcome([], new: [task("a", item: nil), task("a-3", item: nil)])
        #expect(result.added == ["g/a-2", "g/a-3"])
        #expect(Set(result.tasks.map(\.id)).count == result.tasks.count)
    }

    @Test func thePreviewIsTheBoardsNumbersAndAsksYouUnlessTheGoalRunsToTheEnd() throws {
        let bigger = try outcome([], new: [task("b1", item: nil, minutes: 240)])
        #expect(bigger.preview.hoursAfter > bigger.preview.hoursBefore && bigger.preview.refusal == nil)
        #expect((bigger.preview.spendDelta ?? 0) > 0 && bigger.preview.asksYou.isEmpty)
        let asking = try ItemResplit.apply(
            item: "p2", title: "Item two", new: [task("b1", item: nil)], to: plan, done: [], started: [],
            autonomy: .planChanges, dollarsPerHour: nil
        ).get()
        #expect(asking.preview.asksYou == ["approve the plan change"])
    }

    @Test func theItemsRowSaysHowManyPartsAndHowManyHaveStarted() {
        #expect(ItemResplit.line(of: "p2", in: plan, started: ["g/b"], done: []) == "2 parts · 1 started")
        #expect(ItemResplit.line(of: "p1", in: plan, started: ["g/a"], done: ["g/a"]) == "1 part · 1 done")
        #expect(ItemResplit.line(of: "p9", in: plan, started: [], done: []) == "not split into parts you can change")
    }

    @Test func theSplitCallsAnswerNamesTheItemEachPartCarriesOut() throws {
        let json = """
        {"parts": [{"id": "x", "title": "X", "estimate": "1h", "item": "p2", "doneWhen": ["x works"]},
                   {"id": "y", "title": "Y", "estimate": "1h", "after": ["x"], "doneWhen": ["y works"]}]}
        """
        let draft = try SplitDraft.parse(json, goal: "g")
        #expect(draft.parts[0].task.item == "p2" && draft.parts[1].task.item == nil)
    }
}

struct PlanReviewTests {
    private func calls(_ answer: String) -> WizardCalls {
        WizardCalls { _ in LLMResponse(text: answer, json: Data(answer.utf8), agent: "claude", model: "haiku") }
    }

    private let plan = WizardPlan(
        title: "T",
        items: [PlanItem(id: "p1", title: "One"), PlanItem(id: "p2", title: "Two")]
    )

    @Test func aReviewIsTheLineItSaysAndItsObjectionsTaggedToTheItemsTheyAreAbout() async throws {
        let answer = """
        {"summary": "Items hold; item two needs a collision rule.", "objections": [
          {"severity": "high", "text": "Two has no rule for collisions.", "item": "p2"},
          {"severity": "low", "text": "No overall rollback story."}]}
        """
        let (report, cost) = try await calls(answer).reviewPlan(kind: .planCritic, plan: plan)
        #expect(report.summary == "Items hold; item two needs a collision rule.")
        #expect(report.objections.map(\.item) == ["p2", nil])
        #expect(cost.step == .plan)
        // An item nobody objected to has no number from the review: the planner's own, or none, never an invented ten.
        let objections = report.objections.map {
            Objection(
                id: ObjectionMatch.id($0.text),
                severity: $0.severity,
                text: $0.text,
                firstSeen: t0,
                item: $0.item
            )
        }
        let scores = PlanScores.scores(plan, objections: objections, reviewed: true)
        #expect(scores["p2"] != nil && scores["p1"] == nil)
    }

    @Test func aReplyThatIsNotAReviewIsAnErrorNotAnEmptyReview() async {
        await #expect(throws: LLMError.self) {
            _ = try await calls("I think the plan is fine.").reviewPlan(kind: .security, plan: plan)
        }
        await #expect(throws: LLMError.self) {
            _ = try await calls(#"{"summary": "", "objections": []}"#).reviewPlan(kind: .security, plan: plan)
        }
    }

    @Test func eachReviewerIsAskedAsItsOwnKindAndSeesOnlyThePlan() {
        let system = WizardCalls.reviewSystem(for: .security)
        #expect(system.contains(ReviewerKind.security.brief) && system.contains("run nothing"))
        #expect(WizardCalls.reviewSystem(for: .planCritic) != system)
    }
}
