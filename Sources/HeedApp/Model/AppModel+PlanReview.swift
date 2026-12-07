import Foundation
import HeedCore

/// The reviewers read each planner round: when the planner's turn ends with a plan, the plan critic and the reviewers
/// you invited read it (`ReviewTrigger.planRound`, outside the day's budget), and the Plan stage shows what they said,
/// one line each, and the score they gave each item. They see the plan and nothing else (`WizardCalls.reviewPlan`, the
/// cheap model, no tools), so a round costs a few cents and no worktree. A reviewer that fails leaves its line saying
/// why; nothing is made up in its place.
extension AppModel {
    /// What one reader was started on.
    private struct PlanRead: Sendable {
        var kind: ReviewerKind
        var reviewer: String
        var run: String
        var known: [Objection]
    }

    /// The reviewers of `goal`'s plan: the plan critic, then the ones you invited, at most four.
    func planReaders(_ wizard: GoalWizard) -> [ReviewerKind] {
        var kinds: [ReviewerKind] = [.planCritic]
        for kind in wizard.invited ?? [] where !kinds.contains(kind) {
            kinds.append(kind)
        }
        return Array(kinds.prefix(PlanReviewerSuggestion.most + 1))
    }

    /// Starts the readers that have not read the plan as it stands: every one after a planner round, or `only` one
    /// (a reviewer just invited). Nothing runs in the fake world, whose reviewers come from its fixtures.
    func reviewPlanRound(_ goal: String, only: ReviewerKind? = nil) {
        guard !isFixture, tutor == nil, let wizard = goals.wizard.wizard(of: goal), let plan = wizard.plan.current,
              !plan.itemsOrSteps.isEmpty
        else { return }
        let version = wizard.plan.versions.last?.number ?? 1
        let kinds = (only.map { [$0] } ?? planReaders(wizard)).filter {
            goals.wizard.planRead["\(goal)/\($0.rawValue)"] != version
        }
        guard !kinds.isEmpty else { return }
        for kind in kinds {
            goals.wizard.planRead["\(goal)/\(kind.rawValue)"] = version
        }
        let now = Clock.now
        let table = config.goals.bars
        let basis = ReviewBasis(goalVersion: goals.snapshot.goal(goal)?.version ?? 0, heads: [])
        goals.run { ops -> [PlanRead] in
            var quality = try await ops.quality(of: goal, table: table)
            var reads: [PlanRead] = []
            for kind in kinds {
                var state = quality.reviewers.first { $0.config.kind == kind && !$0.config.removed }
                if state == nil {
                    try await ops.spawn(
                        ReviewerConfig(id: kind.rawValue, kind: kind),
                        goal: goal,
                        now: now,
                        table: table
                    )
                    quality = try await ops.quality(of: goal, table: table)
                    state = quality.reviewers.first { $0.config.kind == kind && !$0.config.removed }
                }
                guard let state, !state.running else { continue }
                let run = UUID().uuidString.lowercased()
                try await ops.runStarted(
                    ReviewRunStart(
                        id: run, reviewer: state.id, trigger: .planRound(version), basis: basis, agent: "heed"
                    ),
                    goal: goal, now: now, table: table
                )
                reads.append(PlanRead(kind: kind, reviewer: state.id, run: run, known: state.objections))
            }
            return reads
        } done: { [weak self] result in
            guard let self, case let .success(reads) = result else { return }
            for read in reads {
                readPlan(goal, plan: plan, read: read, basis: basis, table: table)
            }
        }
    }

    private func readPlan(_ goal: String, plan: WizardPlan, read: PlanRead, basis: ReviewBasis, table: GoalBarTable) {
        let calls = wizardCalls
        Task {
            var report: ReviewReport?
            var failure: String?
            var cost: WizardCost?
            do {
                let (made, spent) = try await calls.reviewPlan(kind: read.kind, plan: plan, known: read.known)
                report = made
                cost = spent
            } catch {
                failure = "\(error)"
            }
            let result = ReviewResult(
                run: read.run, reviewer: read.reviewer, basis: basis, report: report, failure: failure
            )
            let now = Clock.now
            if let cost { change(goal) { $0.spent(cost) } }
            goals.run { ops in try await ops.planReviewEnded(result, goal: goal, now: now, table: table) }
        }
    }
}
