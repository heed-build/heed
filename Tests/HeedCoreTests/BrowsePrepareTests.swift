import Foundation
@testable import HeedCore
import Testing

/// The guard decisions of a run's start: a run dismissed or failed under the start is not carried on, and a start that
/// cannot go on says why instead of sitting in "preparing".
struct BrowsePrepareTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)

    private func run(_ phase: BrowseRun.Phase) -> BrowseRun {
        BrowseRun(
            item: BrowseItem(
                repo: Repo(org: "acme", name: "docs"), number: 9,
                title: ExternalText("t", source: .issueTitle, author: .unknown)
            ),
            verb: .fix, agent: "claude", adapter: "claude via ACP", name: "n", branch: "b", worktree: "/w",
            phase: phase, startedAt: now, cap: 1
        )
    }

    @Test func theCheckpointTable() {
        let table: [(BrowseRun?, Bool, BrowsePrepare.Checkpoint)] = [
            (run(.preparing), true, .proceed),
            (run(.needsClone), true, .proceed),
            (run(.preparing), false, .itemGone("#9 is no longer in Browse's list")),
            (nil, true, .runGone),
            (nil, false, .runGone),
            (run(.closed("closed")), true, .notPreparing),
            (run(.failed("x")), true, .notPreparing),
            (run(.working), true, .notPreparing),
            (run(.done(.endTurn)), true, .notPreparing),
        ]
        for (run, known, expected) in table {
            #expect(
                BrowsePrepare.checkpoint(run: run, itemKnown: known) == expected,
                "\(String(describing: run?.phase))"
            )
        }
    }

    @Test func aWorktreeNobodyWorkedInGoesUnlessGitSaysCommitsAreNotPushed() {
        #expect(BrowsePrepare.cleanup(unpushed: 0) == .remove)
        #expect(BrowsePrepare.cleanup(unpushed: 2) == .keep(unpushed: 2))
    }
}

/// `s` on a run keeps it on screen, failed, until the session exists.
struct BrowseKeepFailureTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)

    private func run(_ phase: BrowseRun.Phase) -> BrowseRun {
        BrowseRun(
            item: BrowseItem(
                repo: Repo(org: "acme", name: "docs"), number: 9,
                title: ExternalText("t", source: .issueTitle, author: .unknown)
            ),
            verb: .fix, agent: "claude", adapter: "claude via ACP", name: "n", branch: "b", worktree: "/w",
            phase: phase, startedAt: now, cap: 1
        )
    }

    @Test func aFailedKeepLeavesTheRunFailedWithTheReason() {
        for phase: BrowseRun.Phase in [.working, .done(.endTurn), .failed("its agent exited")] {
            var run = run(phase)
            #expect(run.apply(.keepFailed("git said no"), at: now) == [])
            #expect(run.phase == .failed("git said no"), "\(phase)")
            #expect(run.isLive == false && run.phase.text.contains("git said no"))
        }
    }

    @Test func aClosedRunIsNotBroughtBack() {
        var run = run(.closed("closed"))
        #expect(run.apply(.keepFailed("x"), at: now) == nil)
        #expect(run.phase == .closed("closed"))
    }
}

/// The timeout is per turn.
struct BrowseTurnTimeoutTests {
    @Test func onlyTheTimerOfTheTurnThatIsStillWorkingStopsTheRun() {
        let table: [(Int, Int, BrowseRun.Phase, Bool)] = [
            (1, 1, .working, true),
            // A steered turn started a new timer: the first turn's timer finds a later turn.
            (1, 2, .working, false),
            (2, 2, .working, true),
            (1, 1, .done(.endTurn), false),
            (1, 1, .failed("x"), false),
            (1, 1, .closed("closed"), false),
        ]
        for (started, current, phase, stops) in table {
            #expect(BrowseTurnTimeout.shouldStop(started: started, current: current, phase: phase) == stops)
        }
    }
}
