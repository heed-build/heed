import Foundation
@testable import HeedCore
import Testing

/// A session with many PRs: only what needs you stays a full card.
struct PullTriageTests {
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

    private func triage(_ pulls: [PullRequest?]) -> PullTriage {
        let refs = pulls.indices.map { ref($0 + 1) }
        return PullTriage.of(refs) { ref in pulls[ref.number - 1] }
    }

    @Test func openOnesAreSortedByUrgency() {
        let result = triage([
            pull(1, review: .approved), pull(2, pending: 1, passed: 1), pull(3, failed: 1),
            pull(4, review: .changesRequested), pull(5, threads: 2), pull(6, draft: true), pull(7, passed: 0),
        ])
        #expect(result.open.map(\.ref.number) == [3, 4, 5, 2, 6, 7, 1])
        #expect(result.open.map(\.why) == [.failing, .review, .review, .running, .waiting, .waiting, .green])
    }

    @Test func failingWinsOverReview() {
        #expect(triage([pull(1, review: .changesRequested, failed: 1)]).open.map(\.why) == [.failing])
    }

    @Test func mergedAndClosedFoldIntoACount() {
        let result = triage([pull(1, state: .merged), pull(2, state: .closed), pull(3, state: .merged)])
        #expect(result.finished.map(\.number) == [1, 2, 3])
        #expect(result.open.isEmpty)
    }

    @Test func aPullHeedKnowsNothingOfIsOpenAndStaysAFullCard() {
        #expect(triage([nil]).open.map(\.why) == [.unknown])
    }

    @Test func theSummaryNamesWhatIsThereInOrder() {
        let result = triage([
            pull(1, failed: 1), pull(2, review: .changesRequested), pull(3, review: .approved), pull(4),
            pull(5, state: .merged), pull(6, state: .merged), pull(7, state: .merged),
        ])
        #expect(result.summary == "1 failing · 1 review · 2 green")
        #expect(result.mergedLabel == "3 merged")
        #expect(triage([pull(1, pending: 2)]).summary == "1 waiting")
    }

    @Test func fewTrackedPullsFoldNothing() {
        #expect(!PullTriage.isMany(3))
        #expect(PullTriage.isMany(4))
    }

    /// Every open PR is a card however many there are or however many merged: nothing is a line.
    @Test func everyOpenPullIsACardWhateverTheCount() {
        let merged = (1 ... 31).map { pull($0, state: .merged) }
        let one = triage(merged + [pull(32, pending: 1, passed: 1)])
        #expect(one.open.map(\.ref.number) == [32])
        #expect(one.finished.count == 31)
        #expect(one.summary == "1 waiting")
        #expect(one.mergedLabel == "31 merged")
        let twelve = triage(merged + (32 ... 43).map { pull($0) })
        #expect(twelve.open.count == 12)
        #expect(twelve.finished.count == 31)
    }
}
