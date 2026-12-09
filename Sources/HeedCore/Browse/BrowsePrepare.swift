import Foundation

/// The decisions of a run's start (`prepareBrowseRun`), which awaits between every step: whether the run is still
/// there to be started, and what happens to the worktree it made when it cannot go on.
public enum BrowsePrepare {
    /// Where the start stands after an await.
    public enum Checkpoint: Equatable, Sendable {
        /// Still preparing: the next step may run.
        case proceed
        /// The run is gone (dismissed while its worktree was made): stop, clean up what was made, say nothing.
        case runGone
        /// The run is no longer preparing (closed, or failed by something else): stop and clean up.
        case notPreparing
        /// The thread it works on left Browse's list: the run fails, saying so, instead of waiting forever.
        case itemGone(String)
    }

    public static func checkpoint(run: BrowseRun?, itemKnown: Bool = true) -> Checkpoint {
        guard let run else { return .runGone }
        guard run.phase == .preparing || run.phase == .needsClone || run.phase == .cloning else { return .notPreparing }
        guard itemKnown else { return .itemGone("#\(run.number) is no longer in Browse's list") }
        return .proceed
    }

    /// What becomes of a worktree a start made and could not use.
    public enum Cleanup: Equatable, Sendable {
        case remove
        /// Something is in it that nothing else has: it stays, and the run says so (`BrowseKept`).
        case keep(unpushed: Int)
    }

    /// No agent ever worked in it, so there is nothing of anyone's in it, unless git says a commit exists that no
    /// remote has: never delete that.
    public static func cleanup(unpushed: Int) -> Cleanup {
        unpushed > 0 ? .keep(unpushed: unpushed) : .remove
    }
}

/// `[pilot] run_timeout` is the time one turn may take, not the whole run: a turn you steer into gets the full time
/// again, and a timer that belongs to an earlier turn does nothing.
public enum BrowseTurnTimeout {
    /// Whether a timer started for turn `started` stops the run now: the run is still on that turn, working.
    public static func shouldStop(started: Int, current: Int, phase: BrowseRun.Phase) -> Bool {
        guard started == current, case .working = phase else { return false }
        return true
    }
}
