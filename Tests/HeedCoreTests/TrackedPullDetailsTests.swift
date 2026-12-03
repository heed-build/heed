import Foundation
@testable import HeedCore
import Testing

/// A session tracks PRs of a repo that is not checked out and is not the viewer's own: the sync's search never lists
/// them, so what a card shows comes from the tracked query, the details and what heed already knew.
struct TrackedPullDetailsTests {
    private let repo = Repo(org: "acme", name: "site")
    private func ref(_ number: Int) -> PullRef { PullRef(repo: repo, number: number) }

    private func session(tracking numbers: [Int]) -> Session {
        var session = Session(
            id: "s", title: "Publish the engine", repos: [repo], branch: "feature", agent: "claude",
            state: .init(.working), lastActivity: Date(timeIntervalSince1970: 1000),
            createdAt: Date(timeIntervalSince1970: 1000)
        )
        for number in numbers {
            _ = session.track(ref(number), because: "test", at: Date(timeIntervalSince1970: 1000))
        }
        return session
    }

    private func detail(_ number: Int, state: String = "OPEN", review: String? = "APPROVED") -> PullDetail {
        var detail = PullDetail(
            ref: ref(number), title: "Engine \(number)", body: "", author: "someone", baseBranch: "main",
            headBranch: "feature", additions: 1, deletions: 0, commitCount: 1, headSHA: "abc", reviews: [],
            threads: [
                .init(
                    id: "t1",
                    isResolved: false,
                    path: "a",
                    line: 1,
                    author: "x",
                    body: "b",
                    diff: [],
                    replies: 0,
                    url: nil
                ),
                .init(
                    id: "t2",
                    isResolved: true,
                    path: "a",
                    line: 2,
                    author: "x",
                    body: "b",
                    diff: [],
                    replies: 0,
                    url: nil
                ),
            ],
            failingChecks: [], checks: CheckSummary(passed: 3, failed: 1), closes: [],
            fetchedAt: Date(timeIntervalSince1970: 5000)
        )
        detail.state = state
        detail.reviewDecision = review
        return detail
    }

    @Test func aFetchedDetailGivesAPRTheSyncNeverListedItsSummary() {
        var domain = Domain(sessions: [session(tracking: [21])])
        #expect(domain.github.pull(ref(21)) == nil)
        domain.apply(.pullDetailFetched(detail(21)))
        let pull = domain.github.pull(ref(21))
        #expect(pull?.state == .open)
        #expect(pull?.title == "Engine 21")
        #expect(pull?.review == .approved)
        #expect(pull?.checks.failed == 1)
        #expect(pull?.unresolvedThreads == 1)
    }

    @Test func aMergedDetailShowsAsMerged() {
        var domain = Domain(sessions: [session(tracking: [22])])
        domain.apply(.pullDetailFetched(detail(22, state: "MERGED", review: nil)))
        #expect(domain.github.pull(ref(22))?.state == .merged)
    }

    @Test func aLaterDetailKeepsThePRFreshAndKeepsGitHubsUpdatedAt() {
        var domain = Domain(sessions: [session(tracking: [21])])
        domain.apply(.pullDetailFetched(detail(21)))
        var newer = detail(21)
        newer.checks = CheckSummary(passed: 4)
        domain.apply(.pullDetailFetched(newer))
        #expect(domain.github.pulls.count == 1)
        #expect(domain.github.pull(ref(21))?.checks.passed == 4)
        // An entry the sync made keeps GitHub's own updatedAt.
        var synced = domain.github.pull(ref(21))!
        synced.updatedAt = Date(timeIntervalSince1970: 42)
        domain.github.pulls = [synced]
        domain.apply(.pullDetailFetched(detail(21)))
        #expect(domain.github.pull(ref(21))?.updatedAt == Date(timeIntervalSince1970: 42))
    }

    @Test func aSyncThatCannotReadATrackedPRKeepsWhatWasKnown() {
        var known = detail(21).summary
        known.title = "kept"
        let other = detail(30).summary
        let kept = GitHub.keeping([ref(21)], from: [known, other], in: [])
        #expect(kept.map(\.title) == ["kept"])
        // A fetched summary is never replaced by the old one, and untracked old ones go.
        let fresh = detail(21).summary
        #expect(GitHub.keeping([ref(21)], from: [known], in: [fresh]) == [fresh])
    }

    @Test func trackedPRsHeedKnowsNothingOfAreFetchedWhetherWatchedOrNot() {
        let sessions = [session(tracking: [21, 22, 23]), session(tracking: [21])]
        var domain = Domain(sessions: sessions)
        domain.apply(.pullDetailFetched(detail(22)))
        let wanted = PullTracking.needingFirstDetail(
            sessions: sessions, github: GitHubState(pulls: [detail(23).summary]), details: domain.pullDetails
        )
        #expect(wanted == [ref(21)])
    }
}
