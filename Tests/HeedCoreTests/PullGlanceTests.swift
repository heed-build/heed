import Foundation
@testable import HeedCore
import Testing

/// A row's second line is a glance at its open PRs: pips for up to three, counts from four, never merged ones.
struct PullGlanceTests {
    private let repo = Repo(org: "acme", name: "docs-toolkit")
    private func ref(_ number: Int) -> PullRef { PullRef(repo: repo, number: number) }

    private func pull(
        _ number: Int, state: PullRequest.State = .open, draft: Bool = false, review: ReviewDecision? = nil,
        failed: Int = 0, pending: Int = 0, passed: Int = 3, threads: Int = 0
    ) -> PullRequest {
        PullRequest(
            ref: ref(number), title: "PR \(number)", url: ref(number).url, state: state, isDraft: draft,
            headBranch: "b\(number)", review: review,
            checks: CheckSummary(passed: passed, failed: failed, pending: pending), unresolvedThreads: threads,
            updatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    private func pips(
        _ pulls: [PullRequest?], ready: @escaping (PullRef) -> Bool? = { _ in nil },
        working: @escaping (PullRef) -> Bool = { _ in false }
    ) -> [PullGlance.Pip] {
        PullGlance.pips(
            pulls.indices.map { ref($0 + 1) },
            pull: { pulls[$0.number - 1] },
            ready: ready,
            working: working
        )
    }

    @Test func aPullFallsIntoOneState() {
        #expect(PullGlance.state(of: pull(1, failed: 1, pending: 1)) == .failing)
        #expect(PullGlance.state(of: pull(1, pending: 2)) == .running)
        #expect(PullGlance.state(of: pull(1)) == .ready)
        #expect(PullGlance.state(of: pull(1, review: .approved)) == .ready)
        #expect(PullGlance.state(of: pull(1, draft: true)) == .waiting)
        #expect(PullGlance.state(of: pull(1, review: .reviewRequired)) == .waiting)
        #expect(PullGlance.state(of: pull(1, review: .changesRequested)) == .waiting)
        #expect(PullGlance.state(of: pull(1, threads: 2)) == .waiting)
        #expect(PullGlance.state(of: pull(1, passed: 0)) == .waiting)
    }

    @Test func theMergeVerdictOverridesTheGuess() {
        #expect(PullGlance.state(of: pull(1), ready: false) == .waiting)
        #expect(PullGlance.state(of: pull(1, draft: true), ready: true) == .ready)
        // A failing check is failing whatever else is said.
        #expect(PullGlance.state(of: pull(1, failed: 1), ready: true) == .failing)
    }

    @Test func mergedClosedAndUnknownPullsDrawNothing() {
        let result = pips([pull(1, state: .merged), pull(2, state: .closed), nil, pull(4)])
        #expect(result.map(\.ref.number) == [4])
    }

    @Test func pipsRunMostUrgentFirstAndKeepTheOrderGiven() {
        let result = pips([pull(1, pending: 1), pull(2), pull(3, failed: 1), pull(4, draft: true), pull(5, failed: 1)])
        #expect(result.map(\.ref.number) == [3, 5, 2, 1, 4])
    }

    @Test func aPipCarriesCommentsAmberAndTheBolt() {
        let result = pips(
            [pull(1, failed: 1, threads: 2), pull(2, review: .changesRequested, threads: 1)],
            working: { $0.number == 1 }
        )
        #expect(result[0].comments == 2 && result[0].working && !result[0].changesRequested)
        #expect(result[1].comments == 1 && result[1].changesRequested && !result[1].working)
    }

    @Test func upToThreeOpenPullsArePipsFromFourTheyAreCounts() {
        #expect(PullGlance.strip([]) == .empty)
        #expect(PullGlance.strip(pips([pull(1), pull(2), pull(3)])).isPips)
        #expect(PullGlance.strip(pips([pull(1), pull(2), pull(3), pull(4)])).isCounts)
        // Merged ones do not count toward the four.
        #expect(PullGlance.strip(pips([pull(1), pull(2), pull(3), pull(4, state: .merged)])).isPips)
    }

    @Test func countsComeInTheBoardsOrderWithZerosLeftOut() {
        let result = pips([
            pull(1, pending: 1), pull(2, pending: 1), pull(3, failed: 1, threads: 2),
            pull(4, threads: 1), pull(5), pull(6, review: .approved, threads: 3),
        ])
        let counts = PullGlance.counts(result)
        #expect(counts.map(\.kind) == [.running, .failing, .comments, .ready])
        #expect(counts.map(\.number) == [2, 1, 6, 1])
        // None failing, no comments: only what exists is shown.
        #expect(PullGlance.counts(pips([pull(1), pull(2), pull(3), pull(4, pending: 1)])).map(\.kind)
            == [.running, .ready])
    }

    @Test func theCommentCountIsAmberWhenChangesWereRequested() {
        let amber = PullGlance.counts(pips([pull(1, review: .changesRequested, threads: 1), pull(2, threads: 1)]))
        #expect(amber.first { $0.kind == .comments }?.amber == true)
        let grey = PullGlance.counts(pips([pull(1, threads: 1)]))
        #expect(grey.first { $0.kind == .comments }?.amber == false)
    }

    @Test func hoverNamesTheStates() {
        let many = PullGlance.strip(pips([pull(1, pending: 1), pull(2, failed: 1), pull(3), pull(4, threads: 2)]))
        #expect(PullGlance.hover(many) == "1 running · 1 failing · 2 with comments · 1 ready to merge")
        let few = PullGlance.strip(pips([pull(1, failed: 1, threads: 1)], working: { _ in true }))
        #expect(PullGlance.hover(few) == "#1 failing · 1 comment · heed is on it")
        #expect(PullGlance.hover(.empty) == "")
    }

    @Test func aWaitingPipNamesWhatItWaitsOn() {
        let result = pips([
            pull(1, draft: true),
            pull(2, review: .approved, threads: 1),
            pull(3, review: .reviewRequired),
        ])
        #expect(result.map(\.word).sorted() == ["approved", "draft", "in review"])
    }

    // MARK: The popover

    @Test func chipsCountTheRowsAndOnlyTheKindsThatExist() {
        let result = pips([pull(1, pending: 1), pull(2, threads: 1), pull(3), pull(4)])
        let chips = PullGlance.chips(result)
        #expect(chips.map(\.filter) == [.all, .kind(.running), .kind(.comments), .kind(.ready)])
        #expect(chips.map(\.number) == [4, 1, 1, 2])
        #expect(PullGlance.next(.all, in: chips) == .kind(.running))
        #expect(PullGlance.next(.kind(.ready), in: chips) == .all)
    }

    @Test func aChipFiltersAndRowsRunMostUrgentFirst() {
        let result = pips([
            pull(1, pending: 1), pull(2), pull(3, review: .changesRequested, threads: 1), pull(4, failed: 1),
            pull(5, pending: 1, threads: 2),
        ])
        #expect(PullGlance.rows(result, filter: .all).map(\.ref.number) == [4, 3, 2, 1, 5])
        #expect(PullGlance.rows(result, filter: .kind(.comments)).map(\.ref.number) == [3, 5])
        #expect(PullGlance.rows(result, filter: .kind(.running)).map(\.ref.number) == [1, 5])
        #expect(PullGlance.rows(result, filter: .kind(.failing)).map(\.ref.number) == [4])
    }

    // MARK: The checks bar

    @Test func theBarIsOneDashACheckWhileItFits() {
        #expect(PullGlance.bar(CheckSummary(passed: 2, failed: 1, pending: 1)) == [.passed, .passed, .failed, .pending])
        #expect(PullGlance.bar(CheckSummary()) == [])
    }

    @Test func theBarSharesTheLimitAndKeepsEveryKind() {
        for (passed, failed, pending) in [(20, 1, 1), (9, 0, 1), (1, 1, 30), (7, 7, 7), (100, 0, 0)] {
            let bar = PullGlance.bar(CheckSummary(passed: passed, failed: failed, pending: pending), limit: 5)
            #expect(bar.count == 5)
            #expect(bar.contains(.passed) == (passed > 0))
            #expect(bar.contains(.failed) == (failed > 0))
            #expect(bar.contains(.pending) == (pending > 0))
        }
    }
}

private extension PullGlance.Strip {
    var isPips: Bool { if case .pips = self { true } else { false } }
    var isCounts: Bool { if case .counts = self { true } else { false } }
}
