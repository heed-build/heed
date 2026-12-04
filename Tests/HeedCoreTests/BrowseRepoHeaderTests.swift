import Foundation
@testable import HeedCore
import Testing

/// The merged Browse: a repo's two tabs, what the Worktrees tab lists for a scope, the rail's ◆ and the repo pill.
struct BrowseRepoHeaderTests {
    private let toolkit = Repo(org: "acme", name: "docs-toolkit")
    private let ingest = Repo(org: "acme", name: "ingest")
    private let markgraph = Repo(org: "globex", name: "markgraph")

    private func worktree(_ repo: Repo, _ name: String) -> Worktree {
        Worktree(repo: repo, path: "/wt/\(repo.name)/\(name)", branch: name, head: "", isMain: false)
    }

    private func session(_ repo: Repo, _ state: AgentState, id: String = UUID().uuidString) -> Session {
        Session(id: id, title: "t", repos: [repo], branch: "b", agent: "claude", state: ObservedState(state))
    }

    @Test func theTabsGoRoundInOrderAndNameThemAsTheHeaderDoes() {
        #expect(BrowseTab.issues.other == .worktrees)
        #expect(BrowseTab.worktrees.other == .autopilot)
        #expect(BrowseTab.autopilot.other == .notes)
        #expect(BrowseTab.notes.other == .issues)
        #expect(BrowseTab.allCases.map(\.title) == ["Issues & PRs", "Worktrees", "Autopilot", "How we work"])
    }

    @Test func aRepoScopeListsItsWorktreesAnOrgScopeItsOrgsAndAllCheckoutsEvery() {
        let rows = [worktree(toolkit, "a"), worktree(ingest, "b"), worktree(markgraph, "c")]
        func listed(_ scope: BrowseScope?) -> [String?] {
            let pick = RepoFilter.pick(for: scope)
            return RepoFilter.rows(rows, repo: pick.repo, org: pick.org).map(\.branch)
        }
        #expect(listed(.repo(ingest)) == ["b"])
        #expect(listed(.org("ACME")) == ["a", "b"])
        #expect(listed(.ownRepos("globex")) == ["c"])
        #expect(listed(nil) == ["a", "b", "c"])
        #expect(listed(.project(owner: "acme", number: 7, title: "Board")) == ["a", "b", "c"])
    }

    @Test func aRepoWinsOverAnOrgWhenBothArePicked() {
        let rows = [worktree(toolkit, "a"), worktree(ingest, "b")]
        #expect(RepoFilter.rows(rows, repo: ingest, org: "acme").map(\.branch) == ["b"])
    }

    @Test func aRepoHasADiamondOnlyWhileASessionThereIsBlockedOrAsking() {
        let sessions = [
            session(toolkit, .blocked), session(ingest, .working), session(markgraph, .asking),
            session(Repo(org: "acme", name: "docs"), .done),
        ]
        #expect(BrowseRailNeeds.repos(sessions: sessions) == ["acme/docs-toolkit", "globex/markgraph"])
        #expect(BrowseRailNeeds.repos(sessions: []).isEmpty)
    }

    @Test func aRepoScopedListLeavesTheRepoPillOffAndEveryOtherListKeepsIt() {
        #expect(BrowseQuery(scope: .repo(toolkit), tokens: [.state(.open)]).listsOneRepo)
        #expect(!BrowseQuery(scope: .org("acme"), tokens: [.state(.open)]).listsOneRepo)
        #expect(!BrowseQuery(scope: nil, tokens: [.state(.open)]).listsOneRepo)
        #expect(!BrowseQuery(scope: .ownRepos("acme")).listsOneRepo)
    }

    @Test func aThreadHasTheSameIdWhereverItIsNamed() {
        #expect(BrowseItem.threadID(Repo(org: "Acme", name: "Docs"), 12) == "acme/docs#12")
        #expect(BrowseItem(repo: toolkit, number: 7, title: ExternalText("t", source: .issueTitle, author: .unknown))
            .id == "acme/docs-toolkit#7")
    }
}
