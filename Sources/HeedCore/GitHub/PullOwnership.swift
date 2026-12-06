import Foundation

/// A pull request is tracked by one session at a time. The rules that tracked it before (its branch, a link from a
/// PR the session tracks, the agent that opened it, the swarm's worker) are each fine alone, but nothing stopped two
/// sessions from satisfying them: two sessions on one worktree both follow its branch, and a session tracking PR 1
/// takes the open PR 2 that mentions it even when PR 2 has a session of its own. This decides which session is the
/// one. The PR's state is a single record keyed by the PR (`GitHubState.pull`), so it reads the same wherever the PR
/// shows; the only thing that varies is which session's card carries it.
public enum PullOwnership {
    /// Whether the session is a candidate: a repo session that did not stop tracking the PR by hand, and either
    /// tracks it already or has been on its head branch in the PR's repo.
    public static func claims(_ session: Session, pull: PullRequest) -> Bool {
        guard !session.isChat, !session.untrackedPRs.contains(pull.ref) else { return false }
        return session.trackedPRs.contains(pull.ref)
            || (session.branches.contains(pull.headBranch) && session.repos.contains(pull.ref.repo))
    }

    /// Whether a worktree of the session is on the PR's head branch right now, which is what owning the PR means:
    /// its branch history and its trackers do not say where the work is going on.
    public static func onBranch(_ session: Session, pull: PullRequest, worktrees: [Worktree]) -> Bool {
        worktrees.contains { worktree in
            guard worktree.repo == pull.ref.repo, worktree.branch == pull.headBranch else { return false }
            // A session that has its worktrees by path owns those; `owns` matching the first branch is for sessions
            // that predate paths, and would make every session that ever started on this branch name an owner.
            return session.worktreePaths.isEmpty
                ? session.owns(worktree)
                : session.owns(worktree) && session.worktreePaths.contains(worktree.path)
        }
    }

    /// The session that tracks the PR among those that claim it: the one on its branch now, then one that already
    /// tracks it (so the owner does not change as sessions come and go), then the most recently active, then by id.
    public static func winner(among claimants: [Session], pull: PullRequest, worktrees: [Worktree]) -> Session? {
        func rank(_ session: Session) -> (Bool, Bool, Date) {
            (
                onBranch(session, pull: pull, worktrees: worktrees), session.trackedPRs.contains(pull.ref),
                session.lastActivity
            )
        }
        return claimants.min { left, right in
            let (one, other) = (rank(left), rank(right))
            if one.0 != other.0 { return one.0 }
            if one.1 != other.1 { return one.1 }
            if one.2 != other.2 { return one.2 > other.2 }
            return left.id < right.id
        }
    }

    /// The session stops tracking the PR because `owner` does, and no rule adds it back (`gU` still does).
    public static func release(_ ref: PullRef, from session: inout Session, to owner: Session, at date: Date) {
        guard session.trackedPRs.contains(ref) else { return }
        session.trackedPRs.removeAll { $0 == ref }
        if !session.untrackedPRs.contains(ref) { session.untrackedPRs.append(ref) }
        session.record("PR \(ref.repo.name)#\(ref.number) is tracked by \(owner.title)", at: date)
    }

    /// `owner` takes the PR on purpose (the agent opened it, `gU`, `heed pr add`): every other session stops
    /// tracking it. The changes for those other sessions; the owner's own change is the caller's.
    public static func release(_ ref: PullRef, besides owner: Session, in sessions: [Session], at date: Date)
        -> [DomainChange]
    {
        sessions.compactMap { session in
            guard session.id != owner.id, session.trackedPRs.contains(ref) else { return nil }
            var other = session
            release(ref, from: &other, to: owner, at: date)
            return .sessionUpserted(other)
        }
    }

    /// Whether a session other than `session` tracks the PR, or is on its branch now: a rule that would add the PR
    /// to `session` leaves it alone.
    public static func isTaken(
        _ ref: PullRef, besides session: Session, in sessions: [Session], pull: PullRequest?, worktrees: [Worktree]
    ) -> Bool {
        sessions.contains { other in
            guard other.id != session.id, !other.isChat, !other.untrackedPRs.contains(ref) else { return false }
            return other.trackedPRs.contains(ref)
                || pull.map { onBranch(other, pull: $0, worktrees: worktrees) } == true
        }
    }
}
