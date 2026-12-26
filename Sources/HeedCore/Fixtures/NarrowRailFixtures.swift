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

    /// Thirteen sessions in all, as the collapsed Sessions rail shows them: every state, four repos, one in two repos.
    static func withThirteenSessions(_ domain: Domain) -> Domain { withSessions(domain, count: 13) }

    /// `count` sessions in all (the narrow top's popover lists fifteen): the anchors session and the ones it brought,
    /// then copies of one of them in every state.
    static func withSessions(_ domain: Domain, count: Int) -> Domain {
        var domain = domain
        let repos = [docsToolkit, docsWebsite, ingest, markgraph]
        let states: [AgentState] = [.working, .done, .idle, .asking, .working, .done, .idle, .blocked, .done]
        let titles = [
            "Triage the open escalations", "Wire the landing copy rules", "Check the sitemap after the change",
            "Fix the flaky nav test", "Move the converter onto the new API", "Docs build fails on a duplicate",
            "Typed client throws on null", "Rotate the preview token", "Tidy the redirect tests",
        ]
        var next = 0
        while domain.sessions.count < count, let template = domain.sessions.first(where: { $0.id == "s6" }) {
            var session = template
            session.id = "t\(next)"
            session.shortID = nil
            session.title = titles[next % titles.count]
            session.repos = [repos[next % repos.count]]
            if next == 3, let second = repos.last { session.repos.append(second) }
            session.state = ObservedState(states[next % states.count])
            session.trackedPRs = []
            session.pinned = false
            session.lastTouched = Clock.now.addingTimeInterval(-Double(next + 1) * 1800)
            domain.sessions.append(session)
            next += 1
        }
        return domain
    }

    /// Only the anchors session: nothing else to switch to (the narrow top's pill has no chevron).
    static func withOnlyOneSession(_ domain: Domain) -> Domain {
        var domain = domain
        domain.sessions = domain.sessions.filter { $0.id == "s1" }
        return domain
    }

    /// No other session asks or is blocked: they work, so the pill's badge is empty.
    static func withNobodyElseAsking(_ domain: Domain) -> Domain {
        var domain = domain
        for index in domain.sessions.indices
            where domain.sessions[index].id != "s1" && domain.sessions[index].state.state.needsYouForShots
        {
            domain.sessions[index].state = ObservedState(.working)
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

private extension AgentState {
    var needsYouForShots: Bool { self == .asking || self == .blocked }
}

/// The drawer's next-up card with the data of the review round (`HEED_FIXTURE_RAIL=next-<case>`): PR #5472 at 27 of 28
/// checks with the build failing, 82 loose ends, three PRs, and so on.
public extension Fixtures {
    /// The anchors session with exactly these PRs (open, by number and state) and the session's own state.
    static func withNextUp(_ domain: Domain, pulls: [NextUpFixturePull], state: AgentState) -> Domain {
        var domain = domain
        guard let at = domain.sessions.firstIndex(where: { $0.id == "s1" }) else { return domain }
        let now = Clock.now
        var refs: [PullRef] = []
        for fixture in pulls {
            let ref = PullRef(repo: docsToolkit, number: fixture.number)
            refs.append(ref)
            let pull = PullRequest(
                ref: ref, title: fixture.title, url: ref.url, state: .open, isDraft: false,
                headBranch: "next-\(fixture.number)", review: fixture.review, checks: fixture.checks,
                unresolvedThreads: 0, updatedAt: now.addingTimeInterval(-600)
            )
            if let existing = domain.github.pulls.firstIndex(where: { $0.ref == ref }) {
                domain.github.pulls[existing] = pull
            } else {
                domain.github.pulls.append(pull)
            }
        }
        domain.sessions[at].trackedPRs = refs
        domain.sessions[at].issues = []
        domain.sessions[at].state = ObservedState(state)
        // Nobody else asks: the card is about this session.
        for other in domain.sessions.indices where other != at
            && [.asking, .blocked].contains(domain.sessions[other].state.state)
        {
            domain.sessions[other].state = ObservedState(.idle)
        }
        if state == .asking { domain.sessions[at].activity = "asked a question" }
        return domain
    }

    /// `count` loose ends for the anchors session, the first as the real data's first one reads.
    static func manyLooseEnds(_ count: Int) -> [SideLooseEnd] {
        (1 ... max(count, 1)).prefix(count).map { number in
            SideLooseEnd(
                id: "le-\(number)", kind: .followUp,
                text: number == 1
                    ? "Severity: P2 (Medium) IsolatedBuildService drops the cross-repo link when a page moves"
                    : "Follow-up \(number) from the ledger",
                raisedAt: Clock.now.addingTimeInterval(-Double(number) * 86400),
                sources: [.ledger(text: "Follow-up \(number)")]
            )
        }
    }
}

public struct NextUpFixturePull: Sendable {
    public var number: Int
    public var title: String
    public var checks: CheckSummary
    public var review: ReviewDecision?

    public init(_ number: Int, _ title: String, _ checks: CheckSummary, _ review: ReviewDecision? = nil) {
        self.number = number
        self.title = title
        self.checks = checks
        self.review = review
    }

    public static let failing = NextUpFixturePull(
        5472, "Deflate llm.zip on all cores", CheckSummary(passed: 27, failed: 1, failedNames: ["build"])
    )
    public static let green = NextUpFixturePull(
        5471, "Cache the sitemap between runs", CheckSummary(passed: 32), .approved
    )
    public static let changes = NextUpFixturePull(
        5470, "Retire the legacy anchor map", CheckSummary(passed: 18), .changesRequested
    )
}
