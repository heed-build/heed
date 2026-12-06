import Foundation

/// The three stages a new goal walks through, as the chevron flow shows them: Plan, Done when, Getting it done. Each is
/// one page with the planner or the sliders beside it. They stand on the six steps older wizards were saved with
/// (`WizardStep`), which the stored wizard keeps: the panel step is gone, and split, how careful and go are one page.
public enum WizardStage: String, Hashable, Sendable, Codable, CaseIterable, Comparable {
    case plan, doneWhen, gettingItDone

    public var title: String {
        switch self {
        case .plan: "Plan"
        case .doneWhen: "Done when"
        case .gettingItDone: "Getting it done"
        }
    }

    /// 1...3.
    public var number: Int { Self.allCases.firstIndex(of: self)! + 1 }

    public var next: WizardStage? { number < Self.allCases.count ? Self.allCases[number] : nil }
    public var previous: WizardStage? { number > 1 ? Self.allCases[number - 2] : nil }

    /// The stage an old step belongs to: plan and panel are the Plan; done is Done when; split, careful and go are
    /// Getting it done.
    public init(_ step: WizardStep) {
        switch step {
        case .plan, .panel: self = .plan
        case .done: self = .doneWhen
        case .split, .careful, .go: self = .gettingItDone
        }
    }

    /// The step that shows when the stage is entered, for the screens that still draw steps: the first of its steps
    /// that exists (Plan: plan; Done when: done; Getting it done: split).
    public var entry: WizardStep {
        switch self {
        case .plan: .plan
        case .doneWhen: .done
        case .gettingItDone: .split
        }
    }

    /// The step whose completion finishes the stage.
    public var closing: WizardStep {
        switch self {
        case .plan: .plan
        case .doneWhen: .done
        case .gettingItDone: .go
        }
    }

    /// A stage typed: its name, its short name or its number (`plan`, `done`, `go`, `getting it done`, `2`).
    public init?(word: String) {
        let key = word.lowercased().filter { $0.isLetter || $0.isNumber }
        switch key {
        case "plan", "1": self = .plan
        case "done", "donewhen", "2": self = .doneWhen
        case "go", "getting", "gettingitdone", "3": self = .gettingItDone
        default: return nil
        }
    }

    /// The steps a stage is made of, in order.
    public var steps: [WizardStep] {
        switch self {
        case .plan: [.plan, .panel]
        case .doneWhen: [.done]
        case .gettingItDone: [.split, .careful, .go]
        }
    }

    public static func < (lhs: WizardStage, rhs: WizardStage) -> Bool { lhs.number < rhs.number }
}

public extension WizardStep {
    var stage: WizardStage { WizardStage(self) }
}

public extension GoalWizard {
    /// The stage that shows.
    var stage: WizardStage { step.stage }

    /// Stages finished: Plan when its step is (the panel is gone, so it no longer has to be), Done when, and Getting it
    /// done once Go went.
    var completedStages: [WizardStage] { WizardStage.allCases.filter { completed.contains($0.closing) } }

    /// How the flow draws a stage: the one that shows, a finished one, or one still ahead.
    func stageState(of stage: WizardStage) -> WizardStepState {
        if stage == self.stage { return .now }
        return completed.contains(stage.closing) ? .done : .next
    }

    /// The furthest stage that may show: the one after the last finished, or the current one.
    var reachStage: WizardStage {
        let last = WizardStage.allCases.last { completed.contains($0.closing) }
        return max(stage, last?.next ?? .plan)
    }

    /// The stage that shows is finished: all its steps count as done and the next stage shows. Nil after the last: the
    /// wizard is finished.
    @discardableResult
    mutating func finishStage(at now: Date) -> WizardStage? {
        let finished = stage
        for step in finished.steps {
            complete(step)
        }
        updatedAt = now
        guard let next = finished.next else { return nil }
        step = next.entry
        return next
    }

    /// Shows another stage, one already reached. False when it is past the reach.
    @discardableResult
    mutating func showStage(_ target: WizardStage, at now: Date) -> Bool {
        guard target <= reachStage else { return false }
        step = target.entry
        updatedAt = now
        return true
    }

    /// The Getting it done settings as they stand: yours, else what the old Go and How careful steps came to, else the
    /// defaults.
    var settings: GettingItDone {
        gettingItDone ??
            (go != nil || careful != nil ? GettingItDone.migrating(careful: careful, go: go) : GettingItDone())
    }

    /// A wizard saved before the three stages, brought up to them: the panel step, which no longer exists, counts as
    /// done once the plan is (and a wizard sitting on it moves on to Done when), and settings made in the old Go and
    /// How careful steps carry over (`GettingItDone.migrating`). Idempotent; nothing is lost: the six steps stay as
    /// they
    /// were saved, for the screens that still draw them. Not applied when a wizard is read: those screens still walk
    /// the
    /// panel step, so the views change that retires them turns it on. The stage accessors above read the six steps as
    /// they are.
    func migrated() -> GoalWizard {
        var wizard = self
        if wizard.completed.contains(.plan) {
            wizard.complete(.panel)
            if wizard.step == .panel { wizard.step = .done }
        }
        if wizard.gettingItDone == nil, wizard.go != nil || wizard.careful != nil {
            wizard.gettingItDone = GettingItDone.migrating(careful: wizard.careful, go: wizard.go)
        }
        return wizard
    }
}

/// Where a goal opens: its wizard (at a stage), or its page.
public enum GoalOpening: Hashable, Sendable {
    case wizard(WizardStage)
    case page

    /// A goal with no plan opens the wizard at Plan, seeded from its handoff, whether it has a wizard yet or not; one
    /// whose wizard is unfinished opens it where it stopped; every other goal (a swarm ran, the wizard finished, a plan
    /// was written by hand in `GOAL.md`) opens its page. `doc`: the goal's `GOAL.md`.
    public static func of(wizard: GoalWizard?, swarm: GoalSwarm?, doc: GoalDoc?) -> GoalOpening {
        if swarm != nil { return .page }
        if let wizard {
            if wizard.finished { return .page }
            if wizard.plan.current == nil,
               WizardPlan.read(doc ?? GoalDoc(title: "")).steps.isEmpty { return .wizard(.plan) }
            return .wizard(wizard.stage)
        }
        let written = doc.map { !WizardPlan.read($0).steps.isEmpty } ?? false
        return written ? .page : .wizard(.plan)
    }
}
