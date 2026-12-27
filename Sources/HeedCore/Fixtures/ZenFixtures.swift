import Foundation

/// The fake world for Zen's flat page (`HEED_FIXTURE=zen`, `zen-asking`, `zen-failing`, `zen-plan`, `zen-12`,
/// `zen-prs`): the same five sessions at rest (one asking, the second the one in view after `j`), PR #2841 with three
/// of
/// five checks, a nine-step plan, and one change per scene, as design round 4 draws its seven states.
public extension Fixtures {
    static let zenNames = [
        "zen",
        "zen-asking",
        "zen-failing",
        "zen-plan",
        "zen-12",
        "zen-prs",
        "zen-split",
        "zen-split3",
    ]

    static func zen(_ name: String) -> Domain? {
        guard zenNames.contains(name) else { return nil }
        var domain = main
        let keep = ["s3", "s1", "s6", "s5", "s4"]
        domain.sessions = keep.compactMap { id in domain.sessions.first { $0.id == id } }
        domain.layouts = domain.layouts.filter { keep.contains($0.key) }
        // One tab, one pane: Zen is the terminal alone.
        for (id, var layout) in domain.layouts {
            if name == "zen-split" || name == "zen-split3" {
                // The split stays; the other tabs go, so there is no tab bar and the focused header carries the tools.
                layout.tabs = Array(layout.tabs.prefix(1))
                layout.activeTab = 0
                if name == "zen-split3", var tab = layout.tabs.first, let last = tab.tree.panes.last {
                    // A third terminal beside the other two.
                    tab.tree = .split(
                        .horizontal, tab.tree,
                        .leaf(PaneSpec(id: "\(last.id)-3", role: .shell, title: "zsh", directory: last.directory)),
                        ratio: 0.67
                    )
                    layout.tabs[0] = tab
                }
                domain.layouts[id] = layout
                continue
            }
            guard var tab = layout.tabs.first, let pane = tab.tree.panes.first(where: { $0.role == .agent })
                ?? tab.tree.panes.first else { continue }
            tab.tree = .leaf(pane)
            tab.focused = pane.id
            layout.tabs = [tab]
            layout.activeTab = 0
            domain.layouts[id] = layout
        }
        // The agent behind the first line asks; the one in view is working, its PR's checks running.
        if let ask = domain.sessions.firstIndex(where: { $0.id == "s3" }) {
            domain.sessions[ask].title = "Rebuild the sidebar in slices"
        }
        setChecks(&domain, 2841, CheckSummary(passed: 3, pending: 2), changes: false)
        switch name {
        case "zen-asking":
            // The session in view is the one that asks (the first line, which is the one in view without `j`).
            break
        case "zen-failing":
            setChecks(
                &domain,
                2841,
                CheckSummary(passed: 3, failed: 1, pending: 1, failedNames: ["lint"]),
                changes: false
            )
        case "zen-12":
            let more = [
                "Triaged the open escalations", "Wire the landing copy rules", "Check the sitemap after the change",
                "Fix the flaky nav test", "Move the converter onto the new API", "Docs build fails on a duplicate",
                "Typed client throws on null",
            ]
            for (index, title) in more.enumerated() {
                var session = domain.sessions.first { $0.id == "s6" }!
                session.id = "z\(index)"
                session.title = title
                session.state = ObservedState(index % 3 == 0 ? .done : .idle)
                session.trackedPRs = []
                session.pinned = false
                domain.sessions.append(session)
            }
        case "zen-prs":
            // Five PRs on the session in view: three lines and `+2`.
            let session = domain.sessions.firstIndex { $0.id == "s1" }!
            domain.sessions[session].trackedPRs = [
                PullRef(repo: docsToolkit, number: 2841), PullRef(repo: docsWebsite, number: 1920),
                PullRef(repo: docsToolkit, number: 2852), PullRef(repo: ingest, number: 31),
                PullRef(repo: markgraph, number: 418),
            ]
            setChecks(
                &domain,
                2841,
                CheckSummary(passed: 3, failed: 1, pending: 1, failedNames: ["lint"]),
                changes: false
            )
            setChecks(&domain, 1920, CheckSummary(passed: 2, failed: 2, failedNames: ["tests"]), changes: false)
            setChecks(&domain, 2852, CheckSummary(passed: 4), changes: true)
            setChecks(&domain, 31, CheckSummary(passed: 1, pending: 3), changes: false)
            setChecks(&domain, 418, CheckSummary(passed: 5), changes: false)
            // Merged and closed PRs and the linked issues, folded under their own lines.
            let kept = domain.sessions[session].trackedPRs
            domain = withRailLists(domain)
            let at = domain.sessions.firstIndex { $0.id == "s1" }!
            domain.sessions[at].trackedPRs = kept + domain.sessions[at].trackedPRs.filter { !kept.contains($0) }
            if let closed = domain.github.pulls.firstIndex(where: { $0.ref.number == 2809 }) {
                domain.github.pulls[closed].state = .closed
            }
        default: break
        }
        return domain
    }

    private static func setChecks(_ domain: inout Domain, _ number: Int, _ checks: CheckSummary, changes: Bool) {
        guard let index = domain.github.pulls.firstIndex(where: { $0.ref.number == number }) else { return }
        domain.github.pulls[index].checks = checks
        domain.github.pulls[index].review = changes ? .changesRequested : nil
        domain.github.pulls[index].unresolvedThreads = changes ? 2 : 0
    }

    /// A nine-step plan for the session in view (`s1`) and one for the session that asks (`s3`), whose step waits on
    /// you.
    static func zenPlans(now: Date, scene: String) -> [String: AgentPlan] {
        let titles = [
            "Read the redirect handler", "Reproduce the loop", "Cache the lookup per page", "Run the docs build",
            "Fix the anchors", "Update the redirect tests", "Open the PR", "Answer the review", "Merge",
        ]
        func plan(_ session: String, current: Int, waiting: Bool) -> AgentPlan {
            let steps = titles.enumerated().map { index, title in
                PlanStep(
                    id: index, title: title, state: index < current ? .done : index == current ? .current : .next,
                    needsYou: waiting && index == current, firstSeen: now.addingTimeInterval(-3600),
                    startedAt: index <= current ? now.addingTimeInterval(-1800) : nil,
                    doneAt: index < current ? now.addingTimeInterval(-900) : nil
                )
            }
            return AgentPlan(
                session: session, org: "acme", agent: "claude", source: PlanSource.todoWrite,
                createdAt: now.addingTimeInterval(-3600), updatedAt: now.addingTimeInterval(-60), steps: steps
            )
        }
        let moving = scene == "zen-plan" ? 3 : 2
        return ["s1": plan("s1", current: moving, waiting: false), "s3": plan("s3", current: 2, waiting: true)]
    }
}
