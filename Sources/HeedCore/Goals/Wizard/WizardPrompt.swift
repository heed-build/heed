import Foundation

/// The inline prompt at the foot of the planner's chat, in every stage: what the stage stands at and what it offers
/// next. Pure, so each state has a test and a fixture; the view draws what it says.
public struct WizardPrompt: Hashable, Sendable {
    public enum Tone: String, Hashable, Sendable {
        /// The planner is at work: nothing to press.
        case working
        /// Not ready: the reasons, and a way on anyway.
        case warn
        /// Ready: the way on.
        case good
    }

    /// A button on the prompt: its label and the named command it runs.
    public struct Action: Hashable, Sendable {
        public var label: String
        public var command: String
        public var arguments: [String]

        public init(_ label: String, _ command: String, _ arguments: [String] = []) {
            self.label = label
            self.command = command
            self.arguments = arguments
        }
    }

    public var tone: Tone
    public var title: String
    /// One line under the title: what is under the bar, or what is met.
    public var line: String
    /// The quieter button (`Start anyway`, `Keep planning`).
    public var secondary: Action?
    /// The button that goes on (deep green when the bars are met).
    public var primary: Action?

    public init(tone: Tone, title: String, line: String, secondary: Action? = nil, primary: Action? = nil) {
        self.tone = tone
        self.title = title
        self.line = line
        self.secondary = secondary
        self.primary = primary
    }

    // MARK: Plan

    /// The Plan stage's prompt. `busy`: what the planner is doing now, when it is. `lenses`: the bars and their scores
    /// so far. `open`: the questions the planner still has open.
    public static func plan(
        readiness: PlanReadiness, busy: String?, lenses: [GoalScore.Lens], open: Int = 0
    ) -> WizardPrompt {
        switch readiness {
        case .working:
            return WizardPrompt(
                tone: .working, title: "Planner is working",
                line: (busy ?? "reviewing the plan") + " · bars update when it finishes"
            )
        case let .notReady(reasons):
            var parts = reasons.map(\.text)
            if open > 0 { parts.append("\(open) open question\(open == 1 ? "" : "s")") }
            return WizardPrompt(
                tone: .warn, title: "Not ready yet", line: parts.joined(separator: " · "),
                secondary: Action("Start anyway", "wizard.next", ["anyway"])
            )
        case .met:
            var parts = scores(lenses)
            parts.append(open == 0 ? "no open questions" : "\(open) open question\(open == 1 ? "" : "s")")
            return WizardPrompt(
                tone: .good, title: "Quality bars met", line: parts.joined(separator: " · "),
                secondary: Action("Keep planning", "wizard.keep"), primary: Action("Continue", "wizard.next")
            )
        }
    }

    /// `plan 7.6 · tests 7.5`, the lenses that have a score.
    static func scores(_ lenses: [GoalScore.Lens]) -> [String] {
        lenses.sorted { $0.lens < $1.lens }.compactMap { lens in
            lens.score.map { "\(lens.lens.title) \(GoalBarTable.number($0))" }
        }
    }

    // MARK: Done when

    /// The Done when stage's prompt: working while the planner drafts, not ready while a line has nothing that checks
    /// it, clear otherwise. `bars`: how many quality bars the lines set.
    public static func doneWhen(draft: DoneDraft, busy: String?, bars: Int) -> WizardPrompt {
        if let busy {
            return WizardPrompt(tone: .working, title: "Planner is working", line: busy)
        }
        guard draft.drafted else {
            return WizardPrompt(tone: .warn, title: "Not ready yet", line: "there are no lines yet")
        }
        let tally = Checkability.tally(draft.criteria)
        let counts = [
            "\(draft.criteria.count) line\(draft.criteria.count == 1 ? "" : "s")",
            "\(draft.notTheGoal.count) not the goal", "\(bars) bar\(bars == 1 ? "" : "s")",
        ].joined(separator: " · ")
        if tally.unchecked > 0 {
            return WizardPrompt(
                tone: .warn, title: "Not ready yet",
                line: "\(tally.unchecked) line\(tally.unchecked == 1 ? "" : "s") nothing checks · " + counts,
                secondary: Action("Continue anyway", "wizard.next", ["anyway"])
            )
        }
        return WizardPrompt(
            tone: .good, title: "Done when is clear", line: counts, primary: Action("Continue", "wizard.next")
        )
    }
}

/// How a done-when line is said to be checked, in a few words: `checked by the build`, `checked by a CI job and a
/// test`. Display only for now: nothing enforces it.
public enum CheckedBy {
    public static func text(_ check: CriterionCheck) -> String {
        switch check.kind {
        case .none: "nothing checks this yet"
        case .test: "checked by " + (check.proposed ? "a test to write" : "a test") + target(check)
        case .ci: "checked by " + (check.proposed ? "a CI step to add" : "CI") + target(check)
        case .command: "checked by a command" + target(check)
        }
    }

    private static func target(_ check: CriterionCheck) -> String {
        check.target.isEmpty ? "" : ": " + check.target
    }
}
