import Foundation
@testable import HeedCore
import Testing

/// Browse's docks: what an issue, a pull request and a worktree put in them (real commands, equal weight, a lock with
/// a reason where one does not fit), the checks list that keeps only what needs a look, and the repo header's cluster.
struct BrowseDockTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let docs = Repo(org: "acme", name: "docs")

    private func issue() -> BrowseItem {
        BrowseItem(
            repo: docs, number: 4937, title: ExternalText("An issue", source: .issueTitle, author: .unknown),
            state: .open, author: "mara", updatedAt: now
        )
    }

    private func pull(author: String = "you") -> BrowseItem {
        BrowseItem(
            repo: docs, number: 9, kind: .pull, title: ExternalText("A pull", source: .pullTitle, author: .unknown),
            state: .open, author: author, updatedAt: now, checks: .failing
        )
    }

    private func verbs(_ item: BrowseItem, runs: BrowseSettings.Runs = .full) -> BrowseVerbs {
        BrowseVerbs.recommend(item: item, read: nil, viewer: "you", runs: runs)
    }

    // MARK: The issue's dock

    @Test func anIssueDockIsChatFixImplementReviewOnTheirRealCommandsAndKeys() {
        let actions = BrowseDock.issueActions(verbs(issue()))
        #expect(actions.map(\.label) == ["Chat", "Fix", "Implement", "Review"])
        #expect(actions.map(\.command) == ["browse.chat", "browse.fix", "browse.implement", "browse.review"])
        #expect(actions.allSatisfy { Commands.spec($0.command) != nil && $0.scope == "browse" })
        #expect(ActionsDockLayout.plan(actions).rows.map(\.count) == [2, 2])
        // Each has a key in the Browse keymap: nothing is invented.
        let keys = DefaultKeys.scoped["browse"] ?? []
        for action in actions {
            #expect(keys.contains { $0.1 == action.command }, "\(action.command)")
        }
        #expect(!actions.contains { $0.destructive })
    }

    @Test func whileAgentEditsAreOffTheOthersAreLockedWithTheReasonAndChatIsNot() {
        let actions = BrowseDock.issueActions(verbs(issue(), runs: .chat))
        #expect(actions.first { $0.command == "browse.chat" }?.isLocked == false)
        for action in actions where action.command != "browse.chat" {
            #expect(action.locked?.isEmpty == false, "\(action.command)")
        }
        #expect(actions.first { $0.command == "browse.fix" }?.locked == BrowseVerbs.editsOff
            || actions.first { $0.command == "browse.implement" }?.locked == BrowseVerbs.editsOff)
    }

    @Test func noButtonIsTheDefaultAndTheTabCarriesTheObject() {
        // Whatever heed suggests, the dock says nothing of it in the buttons: the same four, the same order.
        let a = BrowseDock.issueActions(verbs(issue()))
        let read = BrowseRead(
            itemID: issue().id, kind: .bug, size: .s, agentReady: 90, tldr: "t", readAt: now, itemUpdatedAt: now
        )
        let b = BrowseDock.issueActions(BrowseVerbs.recommend(item: issue(), read: read, viewer: "you", runs: .full))
        #expect(a.map(\.id) == b.map(\.id))
        #expect(BrowseDock.tab(number: 4937, state: "open").text == "#4937 · open")
    }

    // MARK: The pull request's dock

    @Test func aPullRequestDockIsGetItGreenGetItMergedReviewChat() {
        let item = pull(author: "mara")
        let actions = BrowseDock.pullActions(verbs(item))
        #expect(actions.map(\.label) == ["Get it green", "Get it merged", "Review", "Chat"])
        #expect(actions.map(\.command) == ["pilot.green", "pilot.merge", "browse.review", "browse.chat"])
        #expect(ActionsDockLayout.plan(actions).rows.map(\.count) == [2, 2])
        #expect(actions.allSatisfy { Commands.spec($0.command) != nil })
    }

    @Test func aClosedPullRequestCannotBeMerged() {
        var item = pull()
        item.state = .merged
        let actions = BrowseDock.pullActions(verbs(item))
        #expect(actions[1].locked != nil)
    }

    // MARK: The worktree's dock

    @Test func aWorktreeDockIsOneRowOfThreeAndRemoveInRedUnderAHairline() {
        let actions = BrowseDock.worktreeActions(isMain: false, local: true)
        let plan = ActionsDockLayout.plan(actions)
        #expect(plan.rows.map { $0.map(\.label) } == [["Open session", "Open shell", "Reveal"]])
        #expect(plan.destructive.map(\.label) == ["Remove"] && plan.hairline)
        #expect(actions.allSatisfy { Commands.spec($0.command) != nil && $0.scope == "repos" })
        let keys = DefaultKeys.scoped["repos"] ?? []
        for action in actions {
            #expect(keys.contains { $0.1 == action.command }, "\(action.command)")
        }
    }

    @Test func theMainCheckoutIsNeverRemovedAndAHostsWorktreeHasNoShellHere() {
        let main = BrowseDock.worktreeActions(isMain: true, local: true)
        #expect(main.first { $0.command == "select.remove" }?.isLocked == true)
        #expect(main.first { $0.command == "select.shell" }?.isLocked == false)
        let away = BrowseDock.worktreeActions(isMain: false, local: false)
        #expect(away.filter(\.isLocked).map(\.command) == ["select.shell", "select.reveal"])
    }

    @Test func shellAndRevealDoNotTakeVisualsKey() {
        let keys = DefaultKeys.scoped["repos"] ?? []
        #expect(keys.first { $0.1 == "select.reveal" }?.0 != "v")
        #expect(DefaultKeys.normal.contains { $0.0 == "v" && $0.1 == "mode.visual" })
    }

    // MARK: Checks

    @Test func checksKeepOnlyWhatFailedOrStillRunsAndCountThePassedOnes() {
        let checks = BrowseChecks(CheckSummary(
            passed: 11, failed: 1, pending: 1, failedNames: ["lint"], pendingNames: ["link check"]
        ))
        #expect(checks.passedLine == "11 passed")
        #expect(checks.rows.map(\.name) == ["lint", "link check"])
        #expect(checks.rows.map(\.word) == ["failed", "running"])
        #expect(checks.notPassing == "2 not passing")
    }

    @Test func allGreenIsOnlyThePassedLineAndNoChecksIsNothing() {
        let green = BrowseChecks(CheckSummary(passed: 4))
        #expect(green.rows.isEmpty && green.notPassing == nil && green.passedLine == "4 passed")
        #expect(BrowseChecks(CheckSummary()).isEmpty)
    }

    @Test func theHelperIsOneQuietLine() {
        #expect(BrowseChecks.helperLine(kind: .green, seconds: 180) == "helper getting it green  3 m 00 s")
        #expect(BrowseChecks.helperLine(kind: .conflict, seconds: 65) == "helper getting it merged  1 m 05 s")
    }

    // MARK: The repo header's cluster

    @Test func theClusterShortensASetupLineToItsFirstWords() {
        #expect(RepoStatusCluster.short("merging: ok · auto · squash") == "merging ok")
        #expect(RepoStatusCluster.short("green: not set up (auto)") == "green not set up (auto)")
        #expect(RepoStatusCluster.short("merging: off") == "merging off")
        #expect(RepoStatusCluster.glyph(.ok) == "checkmark.circle")
        #expect(RepoStatusCluster.glyph(.warning) == "exclamationmark.triangle")
    }

    // MARK: The views (source guards: the app target cannot be linked here)

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func theReaderIsIslandsWithTheSharedDockAtTheFootAndTheCrowdedContainerIsGone() throws {
        let reads = try source("Sources/HeedApp/Views/BrowseReadViews.swift")
        #expect(reads.contains("ActionsDock(") && reads.contains("BrowseDock.issueActions(verbs)"))
        #expect(reads.contains("BrowseDock.pullActions(verbs)"))
        #expect(!reads.contains("BrowseWorkSection") && !reads.contains("FlowLayout"))
        let browse = try source("Sources/HeedApp/Views/BrowseView.swift")
        #expect(browse.contains("BrowseItemDock(item: item)") && browse.contains("BrowseChecksSection(item: item)"))
        // The helper is one line with the working glyph, never a box.
        let checks = try #require(reads.range(of: "struct BrowseChecksSection"))
        let section = String(reads[checks.lowerBound...])
        #expect(section.contains("DockWorkingGlyph") && !section.contains(".raisedCard") && !section.contains(".well("))
    }

    @Test func theWorktreesTabAndTheRepoHeaderUseTheNewPieces() throws {
        let worktrees = try source("Sources/HeedApp/Views/WorktreesView.swift")
        #expect(worktrees.contains("BrowseDock.worktreeActions(") && worktrees.contains("WorktreeDock()"))
        let header = try source("Sources/HeedApp/Views/BrowseRepoHeaderView.swift")
        #expect(header.contains("StatusCluster(items: items)") && header.contains("RepoStatusCluster.short"))
        #expect(header.contains("Theme.ui(20, weight: .semibold)"))
        // The low-fi words are gone.
        #expect(!header.contains("ReadinessText("))
    }
}
