import Foundation
@testable import HeedCore
import Testing

/// A session that started from an external contributor's work offers no task to run, and opens no pinned task tab.
struct TaskGateTests {
    private let docs = Repo(org: "acme", name: "docs")

    @Test func aSessionOfYourOwnWorkHasTasks() {
        #expect(TaskGate.refusal(origin: nil) == nil)
    }

    @Test func externalWorkTurnsTasksOffAndSaysWhy() throws {
        let why = try #require(TaskGate.refusal(origin: .external(["@mara"])))
        #expect(why.contains("@mara"))
        #expect(why.contains("external contributor"))
        #expect(why.contains("repository's own scripts"))
        // Whoever it was recorded as, even no one by name.
        #expect(TaskGate.refusal(origin: .external([])) != nil)
    }

    @Test func theRunControlHasAHeldStateThatOffersNothingToRunAgain() {
        #expect(RunControl.State.held.rerunnable == nil)
        #expect(RunControl.resultCommand(.held) == nil)
    }

    private func plan(external: ExternalWork?) -> StartWorkPlan {
        var plan = StartWorkPlan(
            prompt: "x", repos: [RepoRecord(repo: docs, path: "/tmp/docs")], name: "fix", agent: AgentProfile.builtIn[0]
        )
        plan.external = external
        return plan
    }

    @Test func aNewExternalSessionOpensNoPinnedTaskTab() {
        let task = TaskSpec(name: "test", command: "npm test")
        let worktree = Worktree(repo: docs, path: "/tmp/wt/docs/fix", branch: "fix", head: "", isMain: false)
        let session = Session(title: "t", repos: [docs], branch: "fix", agent: "claude", state: .init(.idle))
        let own = StartWork.layout(
            for: plan(external: nil), session: session, worktrees: [worktree], tasks: [docs.slug: [task]]
        )
        #expect(own.tabs.map(\.title).contains("test"), "your own work keeps its pinned task tab")
        let held = StartWork.layout(
            for: plan(external: ExternalWork(logins: ["@mara"])), session: session, worktrees: [worktree],
            tasks: [docs.slug: [task]]
        )
        #expect(!held.tabs.map(\.title).contains("test"), "no pinned command starts in their tree")
    }
}
