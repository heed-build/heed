import Foundation
@testable import HeedCore
import Testing

/// The other repos of a session: a pill of tiles, and a popover with each repo's state, most active first.
struct RepoGlanceTests {
    private func repo(_ name: String) -> Repo { Repo(org: "acme", name: name) }

    private func pip(_ repo: Repo, _ number: Int, _ state: PullGlance.State) -> PullGlance.Pip {
        PullGlance.Pip(
            ref: PullRef(repo: repo, number: number), title: "t", state: state, comments: 0, changesRequested: false,
            working: false, isDraft: false, review: nil, checks: CheckSummary()
        )
    }

    private func worktree(_ repo: Repo, changed: Int = 0, untracked: Int = 0, ahead: Int = 0, path: String? = nil)
        -> Worktree
    {
        Worktree(
            repo: repo, path: path ?? "/w/\(repo.name)", branch: "b", head: "x", isMain: false,
            status: WorktreeStatus(changedFiles: changed, untrackedFiles: untracked, ahead: ahead)
        )
    }

    @Test func sizesFollowTheCount() {
        #expect(RepoGlance.size(of: 1) == .small)
        #expect(RepoGlance.size(of: 3) == .medium)
        #expect(RepoGlance.size(of: 7) == .medium)
        #expect(RepoGlance.size(of: 8) == .large)
        #expect(RepoGlance.size(of: 12) == .large)
    }

    @Test func eachRepoSaysItsState() {
        let a = repo("docs-website"), b = repo("ingest"), c = repo("markgraph"), d = repo("editor-rules")
        let rows = RepoGlance.rows(
            extra: [d, b, a, c],
            pips: [pip(a, 1920, .waiting), pip(c, 58, .failing)],
            worktrees: [worktree(b, changed: 2, untracked: 1), worktree(d, ahead: 0)]
        )
        // A failing PR, any other PR, files not committed, then clean.
        #expect(rows.map(\.repo.name) == ["markgraph", "docs-website", "ingest", "editor-rules"])
        #expect(rows.map(\.word) == ["#58 failing", "#1920 in review", "3 files", "clean"])
    }

    @Test func aPullOutranksFilesAndAheadComesAfterFiles() {
        let a = repo("a"), b = repo("b"), c = repo("c")
        let rows = RepoGlance.rows(
            extra: [b, c, a], pips: [pip(a, 1, .running)], worktrees: [worktree(b, ahead: 2), worktree(c, changed: 1)]
        )
        #expect(rows.map(\.repo.name) == ["a", "c", "b"])
        #expect(rows.map(\.word) == ["#1 running", "1 file", "↑2"])
    }

    @Test func aWorktreeCountsOnceWhateverTimesItIsListed() {
        let a = repo("a")
        let rows = RepoGlance.rows(
            extra: [a], pips: [], worktrees: [worktree(a, changed: 2), worktree(a, changed: 2)]
        )
        #expect(rows.map(\.word) == ["2 files"])
    }

    @Test func hoverNamesTheRepos() {
        #expect(RepoGlance.names([repo("docs-website"), repo("ingest")]) == "docs-website · ingest")
    }

    @Test func chipsFilterAndTheQueryNarrows() {
        let a = repo("docs-website"), b = repo("ingest"), c = repo("silk")
        let rows = RepoGlance.rows(extra: [a, b, c], pips: [pip(a, 1, .ready)], worktrees: [worktree(b, changed: 1)])
        #expect(RepoGlance.count(.all, in: rows) == 3)
        #expect(RepoGlance.count(.pulls, in: rows) == 1)
        #expect(RepoGlance.count(.dirty, in: rows) == 1)
        #expect(RepoGlance.shown(rows, filter: .pulls, query: "").map(\.repo.name) == ["docs-website"])
        #expect(RepoGlance.shown(rows, filter: .all, query: "IN").map(\.repo.name) == ["ingest"])
        #expect(RepoGlance.shown(rows, filter: .all, query: "ing").map(\.repo.name) == ["ingest"])
        #expect(RepoGlance.shown(rows, filter: .dirty, query: "doc").isEmpty)
    }
}
