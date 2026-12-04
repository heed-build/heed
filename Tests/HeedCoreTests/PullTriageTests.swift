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

    @Test func aFailingCheckAndAnOpenReviewNeedYou() {
        let result = triage([pull(1, failed: 1), pull(2, review: .changesRequested), pull(3, threads: 2)])
        #expect(result.needsYou.map(\.why) == [.failing, .review, .review])
        #expect(result.quiet.isEmpty)
    }

    @Test func failingWinsOverReview() {
        #expect(triage([pull(1, review: .changesRequested, failed: 1)]).needsYou.map(\.why) == [.failing])
    }

    @Test func greenApprovedRunningAndDraftAreOneLine() {
        let result = triage([
            pull(1, review: .approved), pull(2), pull(3, pending: 1, passed: 1), pull(4, draft: true),
            pull(5, passed: 0),
        ])
        #expect(result.needsYou.isEmpty)
        #expect(result.quiet.map(\.word) == ["approved", "green", "running", "draft", "waiting for review"])
        #expect(result.quiet.map(\.running) == [false, false, true, false, false])
    }

    @Test func mergedAndClosedFoldIntoACount() {
        let result = triage([pull(1, state: .merged), pull(2, state: .closed), pull(3, state: .merged)])
        #expect(result.finished.map(\.number) == [1, 2, 3])
        #expect(result.needsYou.isEmpty && result.quiet.isEmpty)
    }

    @Test func aPullHeedKnowsNothingOfStaysAFullCard() {
        #expect(triage([nil]).needsYou.map(\.why) == [.unknown])
    }

    @Test func theSummaryNamesWhatIsThereInOrder() {
        let result = triage([
            pull(1, failed: 1), pull(2, review: .changesRequested), pull(3, review: .approved), pull(4),
            pull(5, state: .merged), pull(6, state: .merged), pull(7, state: .merged),
        ])
        #expect(result.summary == "1 failing · 1 review · 2 green · 3 merged")
        #expect(triage([pull(1, pending: 2)]).summary == "1 waiting")
    }

    @Test func fewPullsAreNotTriaged() {
        #expect(!PullTriage.isMany(3))
        #expect(PullTriage.isMany(4))
    }
}
