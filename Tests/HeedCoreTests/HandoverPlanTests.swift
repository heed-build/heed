import Foundation
@testable import HeedCore
import Testing

/// The new session a handover makes: same worktree, the agent launched on the brief, both sessions linked, the PRs
/// moved, and the old one kept.
struct HandoverPlanTests {
    private let repo = Repo(org: "o", name: "r")

    private func old() -> (Session, SessionLayout) {
        var session = Session(
            id: "old", title: "Fix anchors", prompt: "Fix the anchors", repos: [repo], branch: "fix/anchors",
            agent: "claude", agentSessionID: "c1", state: ObservedState(.limited)
        )
        session.worktreePaths = ["/wt/r/fix"]
        session.trackedPRs = [PullRef(repo: repo, number: 7)]
        session.kind = .fix
        let pane = PaneSpec(role: .agent, title: "claude", directory: "/wt/r/fix")
        return (session, SessionLayout(tabs: [PaneTab(title: "agent", tree: .leaf(pane))]))
    }

    private let brief: Prompt = "the brief"

    @Test func theNewSessionWorksInTheSameWorktreeOnTheBrief() throws {
        let (session, layout) = old()
        let plan = try Handover.plan(
            old: session, layout: layout, to: AgentProfile.builtIn.first { $0.name == "codex" }!, brief: brief,
            integration: nil, sessionID: "new", agentSession: "a1"
        )
        #expect(plan.session.id == "new" && plan.session.agent == "codex")
        #expect(plan.session.worktreePaths == ["/wt/r/fix"] && plan.session.branch == "fix/anchors")
        #expect(plan.session.kind == .fix && plan.session.prompt == "Fix the anchors")
        let pane = try #require(plan.layout.tabs.first?.tree.panes.first)
        #expect(pane.role == .agent && pane.directory == "/wt/r/fix")
        #expect(pane.command != nil)
        #expect(plan.typed == nil)
        #expect(plan.changes.count == 3)
    }

    @Test func theOldSessionStaysLinkedBothWaysAndTheTrackedPRsMoveToTheLiveOne() throws {
        let (session, layout) = old()
        let plan = try Handover.plan(
            old: session, layout: layout, to: AgentProfile.builtIn.first { $0.name == "codex" }!, brief: brief,
            integration: nil, sessionID: "new"
        )
        #expect(plan.old.id == "old" && plan.old.agent == "claude")
        #expect(plan.old.handover?.to?.sessionID == "new" && plan.old.handover?.to?.agent == "codex")
        #expect(plan.old.isHandedOver && plan.old.handover?.phrase == "handed over to codex")
        #expect(plan.session.handover?.from?.sessionID == "old" && plan.session.handover?
            .phrase == "taken over from claude")
        #expect(plan.session.trackedPRs == [PullRef(repo: repo, number: 7)])
        #expect(plan.old.trackedPRs.isEmpty && plan.old.untrackedPRs == [PullRef(repo: repo, number: 7)])
        #expect(plan.old.timeline.contains { $0.text == "handed over to codex" })
    }

    @Test func aPasteAgentTakesTheBriefTypedAndAnArgumentAgentInItsLaunch() throws {
        let (session, layout) = old()
        var custom = AgentProfile(name: "mine", command: "mine", prompt: .paste)
        var plan = try Handover.plan(old: session, layout: layout, to: custom, brief: brief, integration: nil)
        #expect(plan.typed?.text == "the brief")
        custom.prompt = .argument
        plan = try Handover.plan(old: session, layout: layout, to: custom, brief: brief, integration: nil)
        #expect(plan.typed == nil)
    }

    @Test func itRefusesTheSameAgentAShellAndAnAgentAlreadyHandedTo() throws {
        let (session, layout) = old()
        let claude = AgentProfile.builtIn.first { $0.name == "claude" }!
        let codex = AgentProfile.builtIn.first { $0.name == "codex" }!
        #expect(throws: Handover.Refusal.sameAgent("claude")) {
            try Handover.plan(old: session, layout: layout, to: claude, brief: brief, integration: nil)
        }
        var shell = session
        shell.agent = "shell"
        #expect(throws: Handover.Refusal.notAgent) {
            try Handover.plan(old: shell, layout: layout, to: codex, brief: brief, integration: nil)
        }
        let first = try Handover.plan(old: session, layout: layout, to: codex, brief: brief, integration: nil)
        #expect(throws: Handover.Refusal.alreadyHandedOver("codex")) {
            try Handover.plan(old: first.old, layout: layout, to: codex, brief: brief, integration: nil)
        }
        var homeless = session
        homeless.worktreePaths = []
        #expect(throws: Handover.Refusal.noDirectory) {
            try Handover.plan(old: homeless, layout: nil, to: codex, brief: brief, integration: nil)
        }
    }

    @Test func theLinkSurvivesTheCacheAndOldCachesStillLoad() throws {
        let (session, layout) = old()
        let plan = try Handover.plan(
            old: session, layout: layout, to: AgentProfile.builtIn.first { $0.name == "codex" }!, brief: brief,
            integration: nil
        )
        let data = try JSONEncoder().encode(plan.old)
        #expect(try JSONDecoder().decode(Session.self, from: data).handover == plan.old.handover)
        #expect(try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(session)).handover == nil)
    }

    @Test func gitOutputIsReducedToFacts() {
        let facts = HandoverGit.parse(
            branch: "b", base: "origin/main",
            porcelainV2: "# branch.head b\n# branch.upstream origin/b\n# branch.ab +2 -1\n1 .M N... 100644 100644 100644 a a x.md\n? y.md\n",
            short: " M x.md\n?? y.md\n", diffStat: " x.md | 2 +-\n 1 file changed\n", log: "abc one\ndef two\n",
            count: "2\n"
        )
        #expect(facts.ahead == 2 && facts.behind == 1 && facts.upstream == "origin/b")
        #expect(facts.changedCount == 1 && facts.untrackedCount == 1 && !facts.isClean)
        #expect(facts.changed == [" M x.md"] && facts.untracked == ["?? y.md"])
        #expect(facts.commits.count == 2 && facts.commitCount == 2)
        #expect(!facts.detached)
    }
}
