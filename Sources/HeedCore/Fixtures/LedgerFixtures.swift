import Foundation

public extension Fixtures {
    /// History's ledger in the fake world: entries for the main fixture's sessions and history, as a cheap model would
    /// have written them. Every name, number and sentence is invented.
    static var ledger: [LedgerEntry] {
        let now = Clock.now
        func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }
        // What the agents reported, as the fake world's sessions hold it: the same numbers the dashboard sums.
        let world = Fixtures.main.sessions + Fixtures.main.history.map(\.session)
        func usage(_ id: String) -> AgentUsage? { world.first { $0.id == id }?.usage }
        let builder = docsToolkit.slug
        let entries = [
            LedgerEntry(
                id: "s1", title: "Fix broken anchors in redirects", repos: [builder, docsWebsite.slug],
                branch: "fix-anchors-redirects", agent: "claude", startedAt: ago(6.3), outcome: "PR open",
                pulls: [PullRef(repo: docsToolkit, number: 2841)],
                diff: DiffStat(files: 9, added: 212, removed: 38),
                files: [
                    "src/Redirects/RedirectMap.cs", "src/Redirects/AnchorCheck.cs", "tests/RedirectTests.cs",
                    "src/Redirects/RedirectFile.cs", "src/Build/BuildContext.cs", "docs/redirects.md",
                    "tests/Fixtures/redirects.yml", "src/Redirects/AnchorIndex.cs", "CHANGELOG.md",
                ],
                agentTime: 3 * 3600 + 12 * 60,
                summary: "Redirect targets are now checked against the headings they point at. A build-time map of "
                    + "redirects and an anchor pass that names the redirect and the missing anchor. Two review "
                    + "rounds, both addressed; waiting on the last approval.",
                what: "Redirect targets are now checked against the headings they point at.",
                why: "Broken anchors reached the published docs twice, and nothing named the redirect that caused them.",
                how: "A build-time map of redirects and an anchor pass that names the redirect and the missing anchor. "
                    + "Two review rounds, both addressed; waiting on the last approval.",
                affects: ["Redirect map", "Anchor check", "Docs build"],
                decisions: [
                    "Generate the redirect map at build time, not checked in",
                    "Check anchors in a pass of their own so errors batch",
                ],
                followUps: ["Moved-page redirects in docs-website (#1920)"],
                source: .model, trigger: "PR opened", summarizedAt: ago(4.1)
            ),
            LedgerEntry(
                id: "h-fix-toc-ordering", title: "Fix toc ordering", repos: [builder], branch: "fix-toc-ordering",
                agent: "claude", startedAt: ago(3.2), endedAt: ago(1), outcome: "merged",
                pulls: [PullRef(repo: docsToolkit, number: 2810)], diff: DiffStat(files: 3, added: 46, removed: 12),
                files: ["src/Navigation/TocBuilder.cs", "tests/TocTests.cs", "docs/navigation.md"], agentTime: 104 * 60,

                summary: "Table of contents entries keep the order of the folder's index file instead of sorting by "
                    + "title. Merged after one review.",
                what: "Table of contents entries keep the order of the folder's index file.",
                why: "Sorting by title scrambled guides that are meant to be read in order.",
                how: "The builder reads the index file's order and falls back to title order only when a folder has "
                    + "none. Merged after one review.",
                affects: ["Navigation", "Docs build"],
                decisions: ["Fall back to title order when a folder has no index"],
                source: .model, trigger: "PR merged", summarizedAt: ago(1)
            ),
            LedgerEntry(
                id: "h-bump-spec-tests-0-17", title: "Bump spec tests to 0.17", repos: [editorRules.slug],
                branch: "bump-spec-tests-0-17", agent: "claude", startedAt: ago(27.1), endedAt: ago(26),
                outcome: "merged", pulls: [PullRef(repo: editorRules, number: 412)],
                diff: DiffStat(files: 4, added: 30, removed: 30), agentTime: 41 * 60,
                summary: "Spec tests moved to 0.17; two cases were renamed upstream and are renamed here too.",
                source: .model, trigger: "PR merged", summarizedAt: ago(26)
            ),
            LedgerEntry(
                id: "h-flowchart-label-wrapping", title: "Flowchart label wrapping", repos: [markgraph.slug],
                branch: "flowchart-label-wrapping", agent: "opencode", startedAt: ago(28.4), endedAt: ago(28),
                outcome: "abandoned", diff: DiffStat(files: 2, added: 88, removed: 5),
                files: ["src/layout/labels.ts", "src/layout/labels.test.ts"], agentTime: 19 * 60,
                agentTimeEstimated: true,
                summary: "Tried wrapping long flowchart labels at word boundaries in the layout pass. Wrapping before "
                    + "measuring broke edge routing; left unfinished, the work saved before the worktree was removed.",
                followUps: ["Measure labels after wrapping, not before"],
                source: .model, trigger: "worktree removed", summarizedAt: ago(28)
            ),
            LedgerEntry(
                id: "h-docs-nav-spike-v1", title: "Docs nav spike v1", repos: [builder], branch: "docs-nav-spike-v1",
                agent: "opencode", startedAt: ago(33.7), endedAt: ago(30), outcome: "closed",
                pulls: [PullRef(repo: docsToolkit, number: 2790)], agentTime: 2 * 3600 + 5 * 60,
                agentTimeEstimated: true,
                summary: "A flat navigation model for the docs tree. Slower than the tree on large sites; the PR was "
                    + "closed. Sibling ordering needs a stable key either way.",
                decisions: ["Keep the tree model"],
                source: .edited, trigger: "on demand", summarizedAt: ago(29)
            ),
        ]
        return entries.map { entry in
            var entry = entry
            entry.usage = usage(entry.id)
            return entry
        }
    }
}

public extension Fixtures {
    /// The versions of the ledger's first entry in the fake world: written when the work went idle, renamed, and
    /// rewritten when its PR opened. Oldest first; the last is what the entry says now.
    static var ledgerVersions: [String: [LedgerVersion]] {
        let now = Clock.now
        func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }
        guard let latest = ledger.first(where: { $0.id == "s1" }) else { return [:] }
        var first = latest
        first.title = "Fix anchors"
        first.summary = "Redirect targets are checked against the headings they point at. One test names the missing anchor."
        first.decisions = ["Check anchors in a pass of their own so errors batch"]
        first.followUps = []
        first.what = nil
        first.why = nil
        first.how = nil
        first.affects = nil
        first.trigger = "idle"
        var renamed = first
        renamed.title = latest.title
        return ["s1": [
            LedgerVersion(session: "s1", writtenAt: ago(5.6), trigger: "idle", entry: first),
            LedgerVersion(session: "s1", writtenAt: ago(4.8), trigger: "renamed", entry: renamed),
            LedgerVersion(session: "s1", writtenAt: ago(4.1), trigger: latest.trigger, entry: latest),
        ]]
    }
}
