import Foundation

/// The fake world's helper pane (board side-loose) and a session with seven PRs (sessions-many-prs).
public extension Fixtures {
    /// The anchors session with seven PRs: one failing, one in review, two green, three merged.
    static func withManyPulls(_ domain: Domain) -> Domain {
        var domain = domain
        let now = Clock.now
        func pull(
            _ repo: Repo, _ number: Int, _ title: String, _ branch: String, _ checks: CheckSummary,
            _ review: ReviewDecision?, threads: Int = 0, merged: Bool = false
        ) -> PullRequest {
            var pull = PullRequest(
                ref: PullRef(repo: repo, number: number), title: title, url: PullRef(repo: repo, number: number).url,
                state: merged ? .merged : .open, isDraft: false, headBranch: branch, review: review, checks: checks,
                unresolvedThreads: threads, updatedAt: now.addingTimeInterval(-Double(number % 60) * 60)
            )
            pull.review = review
            return pull
        }
        let extra = [
            pull(
                ingest, 112, "Bound the retry queue", "bound-retry-queue", CheckSummary(passed: 4, pending: 1),
                .changesRequested, threads: 1
            ),
            pull(
                docsToolkit,
                2829,
                "Redirect checker: spike",
                "redirect-spike",
                CheckSummary(passed: 4),
                .approved,
                merged: true
            ),
            pull(docsToolkit, 2832, "Slug helper", "slug-helper", CheckSummary(passed: 4), .approved, merged: true),
        ]
        domain.github.pulls += extra.filter { new in !domain.github.pulls.contains { $0.ref == new.ref } }
        if let at = domain.sessions.firstIndex(where: { $0.id == "s1" }) {
            let refs = [
                PullRef(repo: ingest, number: 112), PullRef(repo: editorRules, number: 412),
                PullRef(repo: docsToolkit, number: 2829), PullRef(repo: docsToolkit, number: 2832),
            ]
            domain.sessions[at].trackedPRs += refs.filter { !domain.sessions[at].trackedPRs.contains($0) }
        }
        return domain
    }

    /// What is left on the anchors session: a follow-up from the ledger and the two review threads open on #2841.
    static func sideLooseEnds() -> [SideLooseEnd] {
        [
            SideLooseEnd(
                id: "le-followup-redirects", kind: .followUp, text: "Moved-page redirects in docs-website",
                raisedAt: Clock.now.addingTimeInterval(-9 * 86400),
                sources: [.ledger(text: "Moved-page redirects in docs-website")]
            ),
            SideLooseEnd(
                id: "le-threads-2841", kind: .reviewThreads, text: "2 open threads on #2841",
                pull: "acme/docs-toolkit#2841", raisedAt: Clock.now.addingTimeInterval(-86400),
                sources: [.mindmap(node: "n1", text: "2 open threads on #2841")]
            ),
            SideLooseEnd(
                id: "le-ci-2841", kind: .redCI, text: "docs-toolkit#2841: CI red (lint)",
                pull: "acme/docs-toolkit#2841",
                raisedAt: Clock.now.addingTimeInterval(-3600), sources: [.mindmap(
                    node: "n1",
                    text: "docs-toolkit#2841: CI red (lint)"
                )]
            ),
            SideLooseEnd(
                id: "le-saved-spike", kind: .savedWork, text: "Work saved from redirect-spike never landed",
                raisedAt: Clock.now.addingTimeInterval(-12 * 86400),
                sources: [.mindmap(node: "n2", text: "Work saved from redirect-spike never landed")]
            ),
        ]
    }

    /// What the helper said first.
    static let sideHelperReading =
        "The redirects follow-up is real and small, so ask the agent. The review threads are already being handled by "
            + "the agent: I would leave those and check in 20 minutes."
}
