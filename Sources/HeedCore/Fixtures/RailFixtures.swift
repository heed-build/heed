import Foundation

/// The fake world's rail for docs shots (boards rail-compact, pulls-popout, issues-popout, rail-ports): the anchors
/// session tracking many pull requests and issues, and two ports listening under its panes.
public extension Fixtures {
    /// The anchors session with seven more PRs (merged this week and earlier) and six more issues.
    static func withRailLists(_ domain: Domain) -> Domain {
        var domain = withManyPulls(domain)
        let now = Clock.now
        func merged(_ number: Int, _ title: String, repo: Repo, daysAgo: Double) -> PullRequest {
            let ref = PullRef(repo: repo, number: number)
            return PullRequest(
                ref: ref, title: title, url: ref.url, state: .merged, isDraft: false, headBranch: "b\(number)",
                review: .approved, checks: CheckSummary(passed: 4), unresolvedThreads: 0,
                updatedAt: now.addingTimeInterval(-daysAgo * 86400)
            )
        }
        let older = [
            merged(2820, "Make transport timing deterministic", repo: docsToolkit, daysAgo: 2),
            merged(2819, "Retire the paging helper", repo: ingest, daysAgo: 2),
            merged(2818, "Pin the checkout action", repo: docsToolkit, daysAgo: 3),
            merged(2816, "Generate the redirect map at build time", repo: docsWebsite, daysAgo: 4),
            merged(2811, "Anchor map cache", repo: docsToolkit, daysAgo: 12),
            merged(2809, "Fixture loader", repo: docsToolkit, daysAgo: 14),
        ]
        for pull in domain.github
            .pulls
        {
            domain.github.pullSyncedAt[pull.ref.description] = now.addingTimeInterval(-240)
        }
        domain.github.pulls += older.filter { new in !domain.github.pulls.contains { $0.ref == new.ref } }
        guard let at = domain.sessions.firstIndex(where: { $0.id == "s1" }) else { return domain }
        domain.sessions[at].trackedPRs += older.map(\.ref).filter { !domain.sessions[at].trackedPRs.contains($0) }
        domain.sessions[at].issues += railIssueInfo.keys.sorted { $0.number < $1.number }
            .filter { !domain.sessions[at].issues.contains($0) }
        return domain
    }

    /// What the extra issues fetched.
    static var railIssueInfo: [IssueRef: IssueInfo] {
        let now = Clock.now
        func issue(_ number: Int, _ title: String, closed: Bool, daysAgo: Double, repo: Repo = docsToolkit)
            -> (IssueRef, IssueInfo)
        {
            (
                IssueRef(repo: repo, number: number),
                IssueInfo(title: title, closed: closed, updatedAt: now.addingTimeInterval(-daysAgo * 86400))
            )
        }
        return Dictionary(uniqueKeysWithValues: [
            issue(2830, "Anchors lost when a page is moved", closed: false, daysAgo: 1),
            issue(120, "Modernise the transport layer", closed: false, daysAgo: 3, repo: ingest),
            issue(75, "Update analyzers", closed: false, daysAgo: 6, repo: docsWebsite),
            issue(61, "Slug rules differ between the checker and the build", closed: false, daysAgo: 9),
            issue(58, "Redirect map is rebuilt on every run", closed: true, daysAgo: 2),
            issue(44, "Docs build fails on empty headings", closed: true, daysAgo: 10),
            issue(31, "Link checker ignores fragments", closed: true, daysAgo: 21),
        ])
    }

    /// Two ports under the anchors session's panes: a dev server with a page, and an API with none.
    static func railPorts(session: String) -> [String: [PortEntry]] {
        let now = Clock.now
        return [session: [
            PortEntry(
                id: "48211:5173", session: session, pane: nil, port: 5173, pid: 48211, processName: "node",
                since: now.addingTimeInterval(-240), source: .process,
                answer: PortAnswer(
                    scheme: "http", status: 200, kind: .page,
                    title: ExternalText("Docs preview", source: .pageTitle, author: .unknown)
                )
            ),
            PortEntry(
                id: "48307:8080", session: session, pane: nil, port: 8080, pid: 48307, processName: "dotnet",
                since: now.addingTimeInterval(-60), source: .process,
                answer: PortAnswer(scheme: "http", status: 404, kind: .api)
            ),
        ]]
    }
}
