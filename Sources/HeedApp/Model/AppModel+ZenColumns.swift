import Foundation
import HeedCore

/// What Zen's three columns and status line say, read from the model as the pure values `HeedCore/Zen/ZenColumns`
/// decides on. Nothing here is stored: it is the same domain the sidebar and the inspector read.
extension AppModel {
    /// One line per session, in the sidebar's order, the sessions of a folded group too: Zen has no folds.
    var zenSessionLines: [ZenSessionLine] {
        let current = currentSession?.id
        return list.everyone.map {
            ZenSessionLine(id: $0.id, title: $0.title, state: $0.state.state, current: $0.id == current)
        }
    }

    /// The context rail's facts for the session in view; nil without one.
    var zenContext: ZenContext? {
        guard let session = currentSession, session.chat == nil else { return nil }
        let pips = glancePips(of: session)
        let pulls = pips.map { pip in
            ZenPullLine(
                number: pip.ref.number,
                mark: ZenPullLine.mark(
                    failed: pip.checks.failed, pending: pip.checks.pending, changesRequested: pip.changesRequested,
                    ready: pip.state == .ready
                ),
                passed: pip.checks.passed, failed: pip.checks.failed, pending: pip.checks.pending,
                isDraft: pip.isDraft, ref: pip.ref
            )
        }
        let plan = currentPlan.flatMap { plan in
            ZenPlanLine.make(
                steps: plan.steps.map { ($0.title, $0.state, $0.needsYou) }, working: session.state.state == .working
            )
        }
        // What the Inspector's PR and Issues cards hold, folded: merged and closed PRs, then the linked issues.
        let finished = PullTriage.of(session.trackedPRs) { github.pull($0) }.finished.map { ref in
            let pull = github.pull(ref)
            return ZenFinishedLine(ref: ref, merged: pull?.state != .closed, title: pull?.title ?? "")
        }
        let issues = ZenIssueLine.ordered(issues(of: session).map { ref in
            ZenIssueLine(ref: ref, closed: issueInfo[ref]?.closed == true, title: issueInfo[ref]?.title ?? "")
        })
        return ZenContext(
            summary: railSummary(of: session).lead, pulls: ZenPulls.make(pulls), plan: plan,
            looseEnds: looseEnds(of: session).count,
            finished: ZenFolded.make(finished), issues: ZenFolded.make(issues)
        )
    }

    /// The status line for the session in view and the room the window leaves.
    func zenStatusLine(columns: ZenColumns) -> ZenStatusLine {
        let context = zenContext
        let session = currentSession
        let state = session?.state.state
        let worktree = statusWorktree
        let failingNames = session.map { glancePips(of: $0) }?.flatMap(\.checks.failedNames) ?? []
        let failing = session.map { glancePips(of: $0).count { $0.checks.failed > 0 } } ?? 0
        let chips = columns.chips
            ? ZenChip.make(
                asks: needsFacts.count, failingPulls: failing, looseEnds: context?.looseEnds ?? 0
            )
            : []
        return ZenStatusLine.make(
            mode: modeName.pill, key: session?.shortID,
            repo: worktree?.repo.name ?? session?.repos.first?.name,
            branch: worktree?.branch ?? session?.branch, asks: state == .asking || state == .blocked ? 1 : 0,
            failingChecks: failing, firstFailing: failingNames.first, notice: currentNotice?.text, chips: chips
        )
    }
}
