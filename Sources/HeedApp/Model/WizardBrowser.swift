import Foundation
import HeedCore
import Observation

/// The new-goal wizard's state in the Goals view: every goal's walk (`GoalWizard`, from `goals.sqlite`), the goal whose
/// wizard shows, the cursors of its steps, what is being typed, what is running, and the TL;DR. The domain is
/// `GoalWizard`; this holds only what the screen needs beside it. `AppModel+GoalWizard` acts on it.
@MainActor
@Observable
final class WizardBrowser {
    /// What is being typed, while it is.
    struct Typing: Equatable {
        enum Kind: Equatable {
            /// To the planner (Plan): an answer to its question, or what to change.
            case answer
            /// To the planner on Done when.
            case doneChat
            /// A new done-when line, or a line being changed.
            case addLine, editLine
            /// The tracker repo, `org/name` (Getting it done).
            case tracker
            /// The goal's page: an answer to your next step.
            case nextStep
            /// The Plan page: a plan item's description, which splits it again.
            case itemEdit
        }

        var kind: Kind
        var text = ""
    }

    /// Each goal's wizard, by goal id.
    private(set) var wizards: [String: GoalWizard] = [:]
    /// The goal whose wizard shows; nil: Goals as it is.
    var open: String?
    /// The plan item (Plan) or done-when line (Done when) under the cursor.
    var row = 0
    /// The replacement highlighted for the criterion under the cursor (0-based).
    var pick = 0
    var typing: Typing?
    /// The plan item whose description is being typed over on the running goal's Plan page.
    var itemEditing: String?
    /// The plan items opened out (by id), and whether the plan shows as it is written (`Read the full plan`).
    var expanded: Set<String> = []
    var raw = false
    /// The plan version each reviewer has read (`goal/reviewer` to version), so a round starts only those that have
    /// not.
    @ObservationIgnored var planRead: [String: Int] = [:]
    /// The Invite picker: the reviewers it offers and its cursor.
    var inviting: [ReviewerKind]?
    var inviteRow = 0
    /// What runs now, by goal ("heed is thinking", "the panel reads the plan").
    var busy: [String: String] = [:]
    /// The last thing that went wrong, by goal.
    var problem: [String: String] = [:]
    /// What runs in the background per goal (a plan turn, or discarding it), and the plan turns' tasks: discarding
    /// cancels the turn, and a reply that comes after is dropped.
    @ObservationIgnored var activity: [String: WizardActivity] = [:]
    @ObservationIgnored var planTurns: [UUID: Task<Void, Never>] = [:]
    /// The goal whose TL;DR shows.
    var tldr: String?
    /// TL;DRs of goals that never went through the wizard, by goal (not kept across launches).
    var looseTLDRs: [String: WizardTLDR] = [:]
    /// What the TL;DR of a goal that never went through the wizard showed when you last opened it.
    var looseSeen: [String: TLDRSeen] = [:]
    /// The TL;DR being written now, by goal.
    var writing: Set<String> = []

    // MARK: Split and the goal's page

    /// The part under the board's cursor, and whether it is folded out.
    var part: String?
    var folded = false
    /// The part the pointer is over: its one-line preview.
    var hover: String?
    /// Your agents and their records, as the board reads them (gathered off the main actor).
    var fleet: [FleetAgent] = []
    var records: [AgentRecord] = []
    /// Getting it done: the row under the cursor (a slider, or the GitHub row), the part picked on the board, the parts
    /// you pinned to an agent (by finest part id), the launch moment under way, and the GitHub row's confirmation.
    var goRow = GettingItDone.Row.granularity
    var goPart: String?
    var pins: [String: String] = [:]
    var launching: Launch?
    var confirmTracking = false

    /// The launch moment: when Get it done was pressed (nil: the clock is the shots').
    struct Launch: Equatable {
        var at: Date
        var agents: Int
        var tracking: Bool
    }

    /// The goal's page: the part under its cursor and whether it is folded out.
    var pagePart: String?
    var pageFolded = false

    /// The wizard that shows.
    var current: GoalWizard? { open.flatMap { wizards[$0] } }

    /// Goals Go started.
    var startedCount: Int { wizards.values.count { $0.swarm != nil } }

    func wizard(of goal: String) -> GoalWizard? { wizards[goal] }

    /// A goal with a wizard not finished: `goal.open` resumes it.
    func unfinished(_ goal: String) -> Bool { wizards[goal].map { !$0.finished } ?? false }

    func set(_ wizard: GoalWizard) {
        if wizards[wizard.goal] != wizard { wizards[wizard.goal] = wizard }
    }

    func replace(all fresh: [String: GoalWizard]) {
        if fresh != wizards { wizards = fresh }
    }

    /// The key scope while the wizard or the TL;DR shows; nil otherwise.
    var scope: String? {
        if tldr != nil { return "tldr" }
        guard let wizard = current else { return nil }
        if inviting != nil { return "wizardinvite" }
        if raw, wizard.stage == .plan { return "wizardraw" }
        return switch wizard.stage {
        case .plan: "wizardplan"
        case .doneWhen: "wizarddone"
        case .gettingItDone: "wizardgo"
        }
    }

    /// How many rows j and k move through on the stage that shows.
    var rowCount: Int {
        if let inviting { return inviting.count }
        guard let wizard = current else { return 0 }
        return switch wizard.stage {
        case .plan: wizard.plan.current?.itemsOrSteps.count ?? 0
        case .doneWhen: wizard.criteria.criteria.count
        case .gettingItDone: 0
        }
    }

    func moveRow(_ delta: Int) {
        if inviting != nil {
            inviteRow = min(max(inviteRow + delta, 0), max(rowCount - 1, 0))
            return
        }
        let next = min(max(row + delta, 0), max(rowCount - 1, 0))
        if next != row {
            row = next
            pick = 0
        }
    }

    /// The cursors back to the top, as a step shows.
    func resetCursors() {
        row = 0
        pick = 0
        inviting = nil
        typing = nil
        part = nil
        folded = false
        hover = nil
        goRow = .granularity
        goPart = nil
        raw = false
        confirmTracking = false
    }
}
