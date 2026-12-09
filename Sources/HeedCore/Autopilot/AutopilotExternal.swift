import Foundation

/// What Autopilot does on a pull request from an external contributor (`ExternalGate`): by default it only watches
/// it. A run or helper on it would make a worktree of the contributor's branch, work in it and push to it, so heed
/// does not start one on its own, and not when you press the button either, unless `[pilot] external = "ask"` says
/// to ask first, naming what runs. Whatever the setting, heed's own bootstrap (installs, setup, copied files) never
/// runs for it.
public enum AutopilotExternal {
    /// `[pilot] external`, at every level (defaults, org, repo).
    public enum Policy: String, CaseIterable, Hashable, Sendable {
        /// Autopilot reports on it and does nothing else.
        case watch
        /// Autopilot acts on it only when you press the button, after a question that names what will run.
        case ask

        public static func named(_ text: String) -> Policy? {
            allCases.first { $0.rawValue == text.trimmingCharacters(in: .whitespaces).lowercased() }
        }
    }

    /// What Autopilot would do to a pull request.
    public enum Action: String, CaseIterable, Hashable, Sendable {
        /// Get it green and get it merged: feedback or a conflict to an agent that works in a worktree of its branch
        /// and pushes to it (a run, or a helper).
        case sendFeedback
        /// heed merges it (or turns GitHub's auto-merge on) once its rules hold.
        case autoMerge
        /// You merge it by hand (`zM`): GitHub merges it, nothing runs here.
        case mergeByHand

        public var title: String {
            switch self {
            case .sendFeedback: "Send it to an agent"
            case .autoMerge: "Merge it"
            case .mergeByHand: "Merge it by hand"
            }
        }
    }

    public enum Decision: Equatable, Sendable {
        case go
        /// Nothing is done, and this is why (the line the log and the flash say).
        case refuse(String)
        /// Ask first: the title, the lines naming what runs, and nothing else.
        case confirm(title: String, lines: [String])

        public var isRefusal: Bool { if case .refuse = self { true } else { false } }
    }

    /// The state the Watch row and the Can do cards show for a pull request heed only watches.
    public static let watchReason = "external contributor: heed only watches this one"

    /// What the PR card's `next` line says for a pull request Autopilot holds back: no round is coming, and why. The
    /// rounds that work in a worktree of the branch (a helper, a background run) become the reason; everything else
    /// (a paused PR, a closed one, a Copilot ask, merging) reads as it did.
    public static func step(_ step: PilotPlan.Step, outcome: ExternalGate.Outcome, policy: Policy) -> PilotPlan.Step {
        guard outcome.holdsBack else { return step }
        switch step {
        case .helper, .background:
            return .nothing(policy == .watch ? watchReason : "external contributor: heed acts on it only when you ask")
        default:
            return step
        }
    }

    /// `explicit`: you pressed the button, as against Autopilot acting on its own.
    public static func decide(
        _ action: Action, outcome: ExternalGate.Outcome, policy: Policy, explicit: Bool
    ) -> Decision {
        guard outcome.holdsBack, let work = outcome.work else { return .go }
        switch action {
        case .mergeByHand:
            return .go
        case .autoMerge:
            return .refuse("\(watchReason); merge it by hand (zM) once you have read it")
        case .sendFeedback:
            switch policy {
            case .watch:
                return .refuse(explicit ? "\(watchReason) ([pilot] external = \"ask\" asks before each action)"
                    : watchReason)
            case .ask:
                guard explicit else {
                    return .refuse("external contributor: heed acts on it only when you ask")
                }
                let unread = outcome.kind == .unknown
                return .confirm(
                    title: "Send it to an agent?",
                    lines: [
                        unread
                            ? "heed could not tell who wrote this pull request, so it counts as an external contributor's."
                            : "This pull request is from an external contributor (\(work.who)).",
                        "heed makes a worktree of its branch, an agent works in it and pushes to the branch. "
                            +
                            "It runs no installs, setup or copied files, but the agent can still run what it is allowed.",
                        "Continue?",
                    ]
                )
            }
        }
    }
}
