import Foundation

/// The fake world for the narrow right rail's shots and checks (`HEED_FIXTURE_RAIL=<variant>`): the anchors session
/// with
/// the failing PR, many PRs, and several sessions that ask you.
public extension Fixtures {
    /// The anchors session with fourteen PRs: two failing, one waiting on a review, three running, three green and five
    /// merged. The drawer folds all but three rows of each group.
    static func withFourteenPulls(_ domain: Domain) -> Domain {
        var domain = domain
        let now = Clock.now
        let repo = docsToolkit
        func pull(
            _ number: Int,
            _ title: String,
            _ checks: CheckSummary,
            _ review: ReviewDecision?,
            merged: Bool = false
        )
            -> PullRequest
        {
            let ref = PullRef(repo: repo, number: number)
            return PullRequest(
                ref: ref, title: title, url: ref.url, state: merged ? .merged : .open, isDraft: false,
                headBranch: "narrow-\(number)", review: review, checks: checks, unresolvedThreads: 0,
                updatedAt: now.addingTimeInterval(-Double(number % 50) * 60)
            )
        }
        var added: [PullRequest] = []
        for number in 2860 ... 2861 {
            added.append(pull(
                number, "Fix flaky timing in suite \(number)", CheckSummary(
                    passed: 3,
                    failed: 1,
                    failedNames: ["lint"]
                ),
                nil
            ))
        }
        added.append(pull(2862, "Document the anchor map", CheckSummary(passed: 4), .reviewRequired))
        for number in 2863 ... 2865 {
            added.append(pull(number, "Speed up the link checker \(number)", CheckSummary(passed: 2, pending: 2), nil))
        }
        for number in 2866 ... 2868 {
            added.append(pull(number, "Tidy the redirect tests \(number)", CheckSummary(passed: 5), .approved))
        }
        for number in 2869 ... 2873 {
            added.append(pull(
                number,
                "Retire the old helper \(number)",
                CheckSummary(passed: 4),
                .approved,
                merged: true
            ))
        }
        domain.github.pulls += added.filter { new in !domain.github.pulls.contains { $0.ref == new.ref } }
        guard let at = domain.sessions.firstIndex(where: { $0.id == "s1" }) else { return domain }
        domain.sessions[at].trackedPRs += added.map(\.ref).filter { !domain.sessions[at].trackedPRs.contains($0) }
        return domain
    }

    /// Three sessions that ask you: the Sessions list, the strip and the drawer's Needs you all have three rows.
    static func withThreeAsking(_ domain: Domain) -> Domain {
        var domain = domain
        for (id, activity) in [
            ("s2", "wants to run dotnet publish"), ("s3", "3 questions waiting"), (
                "s4",
                "asks which branch to rebase on"
            ),
        ] {
            guard let at = domain.sessions.firstIndex(where: { $0.id == id }) else { continue }
            domain.sessions[at].state = ObservedState(.asking)
            domain.sessions[at].activity = activity
        }
        return domain
    }

    /// GitHub could not be read: rate limited, last read six minutes ago. The PRs it knew stay.
    static func withGitHubError(_ domain: Domain) -> Domain {
        var domain = domain
        domain.github.status = .offline("rate limited")
        domain.github.syncedAt = Clock.now.addingTimeInterval(-6 * 60)
        return domain
    }

    /// The anchors session with no PR, no issue, no port and nothing left: the drawer's empty state.
    static func withNothingToSay(_ domain: Domain) -> Domain {
        var domain = domain
        guard let at = domain.sessions.firstIndex(where: { $0.id == "s1" }) else { return domain }
        domain.sessions[at].trackedPRs = []
        domain.sessions[at].issues = []
        for id in ["s2", "s3"] {
            if let other = domain.sessions
                .firstIndex(where: { $0.id == id }) { domain.sessions[other].state = ObservedState(.idle) }
        }
        return domain
    }
}
