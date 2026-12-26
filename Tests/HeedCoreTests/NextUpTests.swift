import Testing

@testable import HeedCore

/// The drawer's card (`NextUp`): what it shows by priority, the action that fits, the stepping and the fitting.
@Suite struct NextUpTests {
    private let repo = Repo(org: "acme", name: "site")

    private func pull(
        _ number: Int, _ state: RailPRState, passed: Int = 27, total: Int = 28, failed: String? = "build",
        review: NextUpReview = .none, working: Bool = false
    ) -> NextUpPull {
        NextUpPull(
            ref: PullRef(repo: repo, number: number), title: "Deflate llm.zip on all cores", state: state,
            passed: passed, total: total, failedCheck: failed, review: review, working: working
        )
    }

    private func ends(_ count: Int) -> [NextUpLooseEnd] {
        (1 ... max(count, 1)).prefix(count).map { NextUpLooseEnd(id: "e\($0)", text: "End \($0)", kind: "follow-up") }
    }

    private let ask = NextUpAsk(
        sessionID: "s1", key: "ur", title: "Ai-dotnet is moved", reason: "asked a question", isCurrent: true
    )

    // MARK: The state matrix

    @Test func aSessionThatAsksComesFirstAndItsPrimaryIsAnswer() throws {
        let queue = NextUp.queue(NextUpInput(asks: [ask], pulls: [pull(5472, .failing)], looseEnds: ends(82)))
        let first = try #require(queue.first)
        #expect(first.kind == .ask)
        #expect(first.primary.label == "Answer" && first.primary.command == "mode.insert")
        #expect(first.detail == ["asked a question", "session ur"])
        #expect(first.secondary.map(\.label) == ["Tackle"])
        #expect(queue.map(\.kind) == [.ask, .failing] + Array(repeating: .looseEnd, count: 82))
    }

    @Test func anotherSessionsAskGoesThereByItsKey() throws {
        var other = ask
        other.isCurrent = false
        let first = try #require(NextUp.queue(NextUpInput(asks: [other])).first)
        #expect(first.primary.command == "session.go" && first.primary.arguments == ["ur"])
    }

    @Test func aFailingPRIsMakeItGreenOnThatPR() throws {
        let item = try #require(NextUp.queue(NextUpInput(pulls: [pull(5472, .failing, working: true)])).first)
        #expect(item.kind == .failing)
        #expect(item.title == "#5472 Deflate llm.zip on all cores")
        #expect(item.detail == ["build failing", "27/28 passed", "no review", "claude working"])
        #expect(item.primary.label == "Make it green" && item.primary.command == "pilot.green.now")
        #expect(item.primary.target == .pull(PullRef(repo: repo, number: 5472)))
    }

    @Test func changesRequestedFollowsFailingAndAlsoMakesItGreen() {
        let queue = NextUp.queue(NextUpInput(pulls: [
            pull(5471, .green, passed: 32, total: 32, review: .approved), pull(5470, .changes), pull(5472, .failing),
        ]))
        #expect(queue.map(\.kind) == [.failing, .changes, .ready])
        #expect(queue[1].primary.label == "Make it green")
        #expect(queue.map(\.id) == ["pull-acme/site#5472", "pull-acme/site#5470", "pull-acme/site#5471"])
    }

    @Test func looseEndsAreOneItemEachAndTackleIsThePrimary() throws {
        let queue = NextUp.queue(NextUpInput(pulls: [pull(1, .green, passed: 3, total: 3)], looseEnds: ends(82)))
        #expect(queue.count == 83)
        #expect(queue[0].kind == .looseEnd && queue[0].detail.first == "loose end 1 of 82")
        #expect(queue[81].detail.first == "loose end 82 of 82")
        #expect(queue[0].primary.label == "Tackle" && queue[0].primary.command == "helpers.loose")
        #expect(queue[82].kind == .ready)
    }

    @Test func aGreenPRIsReadyToMergeWhenNothingIsLeft() throws {
        let item = try #require(NextUp.queue(NextUpInput(pulls: [pull(
            5471,
            .green,
            passed: 32,
            total: 32,
            review: .approved
        )]))
        .first)
        #expect(item.kind == .ready && item.primary.label == "Merge" && item.primary.command == "pilot.merge")
        #expect(item.detail == ["all 32 passed", "approved"])
    }

    @Test func withNothingToDoItIsOneIdleItemWhosePrimaryIsParkOrUnpark() throws {
        let idle = try #require(NextUp.queue(NextUpInput()).first)
        #expect(idle.kind == .idle && idle.primary.label == "Park" && idle.primary.command == "session.park")
        let parked = try #require(NextUp.queue(NextUpInput(parked: true)).first)
        #expect(parked.primary.label == "Unpark")
        // A PR still running is not something to do: the card says so and stays idle.
        let running = try #require(NextUp.queue(NextUpInput(pulls: [pull(7, .running)])).first)
        #expect(running.kind == .idle && running.detail == ["#7 checks running"])
    }

    @Test func aQuietPRIsNotAnItem() {
        #expect(NextUp.queue(NextUpInput(pulls: [pull(7, .quiet)])).map(\.kind) == [.idle])
    }

    // MARK: Stepping

    @Test func steppingWrapsAndAnUnknownSelectionFallsBackToTheFirst() {
        let queue = NextUp.queue(NextUpInput(pulls: [pull(3, .failing), pull(2, .failing), pull(1, .changes)]))
        let ids = queue.map(\.id)
        #expect(NextUp.current(queue, selected: nil)?.id == ids[0])
        #expect(NextUp.current(queue, selected: "gone")?.id == ids[0])
        #expect(NextUp.current(queue, selected: ids[2])?.id == ids[2])
        #expect(NextUp.step(queue, from: ids[0], by: 1) == ids[1])
        #expect(NextUp.step(queue, from: ids[2], by: 1) == ids[0])
        #expect(NextUp.step(queue, from: ids[0], by: -1) == ids[2])
        #expect(NextUp.step(queue, from: "gone", by: 1) == ids[1])
        #expect(NextUp.step([], from: nil, by: 1) == nil)
    }

    @Test func thePositionIsNOfNAndAbsentForOne() {
        let queue = NextUp.queue(NextUpInput(pulls: [pull(3, .failing), pull(2, .failing)]))
        #expect(NextUp.position(queue, selected: queue[1].id) == "2 of 2")
        #expect(NextUp.position(queue, selected: nil) == "1 of 2")
        #expect(NextUp.position(Array(queue.prefix(1)), selected: nil) == nil)
    }

    // MARK: Fitting

    @Test func theDetailLineKeepsTheMostImportantPartsThatFit() throws {
        let item = try #require(NextUp.queue(NextUpInput(pulls: [pull(5472, .failing, working: true)])).first)
        #expect(NextUp.detailLine(item, width: 720) == "build failing · 27/28 passed · no review · claude working")
        #expect(NextUp.detailLine(item, width: 560) == "build failing · 27/28 passed · no review")
        #expect(NextUp.detailLine(item, width: 400) == "build failing · 27/28 passed")
    }

    @Test func belowFourEightyOnlyThePrimaryStaysAndTheRestIsInTheMenu() throws {
        let item = try #require(NextUp.queue(NextUpInput(
            pulls: [pull(5472, .failing)], looseEnds: ends(3)
        )).first)
        let wide = NextUp.buttons(item, width: 560)
        #expect(wide.primary.label == "Make it green" && wide.secondary.map(\.label) == ["Tackle"])
        #expect(!wide.more.map(\.label).contains("Tackle"))
        #expect(wide.more.map(\.label) == ["Diff", "Second opinion", "Park", "Open on GitHub"])
        let narrow = NextUp.buttons(item, width: 400)
        #expect(narrow.secondary.isEmpty)
        #expect(narrow.more.map(\.label) == ["Tackle", "Diff", "Second opinion", "Park", "Open on GitHub"])
    }

    @Test func noButtonRepeatsAndTheMenuNeverHoldsThePrimary() throws {
        for input in [
            NextUpInput(asks: [ask], pulls: [pull(1, .failing)], looseEnds: ends(2)),
            NextUpInput(pulls: [pull(1, .green)]), NextUpInput(looseEnds: ends(1)), NextUpInput(),
        ] {
            for item in NextUp.queue(input) {
                for width in [400.0, 480, 560, 720] {
                    let buttons = NextUp.buttons(item, width: width)
                    let labels = [buttons.primary.label] + buttons.secondary.map(\.label) + buttons.more.map(\.label)
                    #expect(Set(labels).count == labels.count, "\(item.id) at \(width): \(labels)")
                }
            }
        }
    }

    @Test func theMenuAlwaysOffersTheDiffBecauseTheCompactCardHasNoDiffButton() throws {
        for item in NextUp.queue(NextUpInput(pulls: [pull(1, .failing)])) + NextUp.queue(NextUpInput()) {
            let buttons = NextUp.buttons(item, width: 400)
            #expect(buttons.more.contains { $0.command == "overlay.diff" })
            #expect(buttons.primary.command != "overlay.diff" && buttons.secondary
                .allSatisfy { $0.command != "overlay.diff" })
        }
    }
}

@Suite struct QuietBarTests {
    @Test func theCrumbIsRepoSlashBranchOrTheRepoAlone() {
        #expect(QuietBar.crumb(repo: "docs-builder", branch: "design-directions") == "docs-builder / design-directions")
        #expect(QuietBar.crumb(repo: "docs-builder", branch: nil) == "docs-builder")
        #expect(QuietBar.crumb(repo: "docs-builder", branch: "") == "docs-builder")
    }
}
