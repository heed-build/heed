import Foundation

/// What the Getting it done page needs beside its numbers: the rows the keys move over, what each slider's line says,
/// the sequence of the launch moment, and what turning GitHub tracking on will publish. Pure.
public extension GettingItDone {
    /// A row of the page: the three sliders, then the GitHub row.
    enum Row: Int, CaseIterable, Hashable, Sendable {
        case granularity, budget, autonomy, tracking

        public var title: String {
            switch self {
            case .granularity: "How granular"
            case .budget: "Max budget"
            case .autonomy: "Autonomy"
            case .tracking: "Track on GitHub"
            }
        }

        /// The word `go.row` takes.
        public init?(word: String) {
            switch word.lowercased() {
            case "granularity", "granular", "parts": self = .granularity
            case "budget", "spend": self = .budget
            case "autonomy": self = .autonomy
            case "tracking", "github", "track": self = .tracking
            default: return nil
            }
        }

        public var word: String {
            switch self {
            case .granularity: "granularity"
            case .budget: "budget"
            case .autonomy: "autonomy"
            case .tracking: "tracking"
            }
        }
    }

    /// One notch along a row: granularity and autonomy move a notch, the budget a step; the GitHub row flips. Stops at
    /// the ends; the granularity is a new distribution, so the parts you pinned are dropped by the caller.
    mutating func step(_ row: Row, by delta: Int) {
        switch row {
        case .granularity:
            granularity = min(max(granularity + delta, 1), SplitGranularity.notches)
        case .budget:
            budget = Self.snap(budget + Double(delta) * Self.budgetStep)
        case .autonomy:
            autonomy = GoalAutonomy(notch: min(max(autonomy.notch + delta, 1), GoalAutonomy.allCases.count)) ?? autonomy
        case .tracking:
            if delta != 0 { tracking.on.toggle() }
        }
    }

    /// Sets a row from a number: the granularity or autonomy notch, the budget in dollars, tracking 0 or 1.
    mutating func set(_ row: Row, to value: Int) {
        switch row {
        case .granularity: granularity = min(max(value, 1), SplitGranularity.notches)
        case .budget: budget = Self.snap(Double(value))
        case .autonomy: autonomy = GoalAutonomy(notch: value) ?? autonomy
        case .tracking: tracking.on = value != 0
        }
    }

    /// The pill beside a slider.
    func value(_ row: Row, parts: Int) -> String {
        switch row {
        case .granularity: "\(parts) part\(parts == 1 ? "" : "s")"
        case .budget: "$\(Int(budget))"
        case .autonomy: autonomy.title
        case .tracking: tracking.on ? "will publish on launch" : "optional"
        }
    }

    /// The slider's position, 0...1.
    func position(_ row: Row) -> Double {
        switch row {
        case .granularity: Double(granularity - 1) / Double(SplitGranularity.notches - 1)
        case .budget:
            (budget - Self.budgetRange.lowerBound) / (Self.budgetRange.upperBound - Self.budgetRange.lowerBound)
        case .autonomy: Double(autonomy.notch - 1) / Double(GoalAutonomy.allCases.count - 1)
        case .tracking: tracking.on ? 1 : 0
        }
    }

    /// What the granularity slider says under it, from how many parts the notch comes to.
    static func granularityLine(notch: Int, parts: Int) -> String {
        switch min(max(notch, 1), SplitGranularity.notches) {
        case 1: "\(parts) large parts: fewest pull requests, hardest to review."
        case 2: "\(parts) parts: a few large pull requests."
        case 3: "\(parts) parts: the plan as written, one pull request each."
        case 4: "\(parts) smaller parts: easier to review, more can run at once."
        default: "\(parts) small parts: the most parallel, the most pull requests."
        }
    }

    /// The checks the launch bar lists once the plan, the done-when and the budget are in: what is settled.
    static func launchChecks(plan: Bool, doneWhenLines: Int, fits: Bool) -> [String] {
        var checks: [String] = []
        if plan { checks.append("Plan agreed") }
        if doneWhenLines > 0 { checks.append("Done when: \(doneWhenLines) line\(doneWhenLines == 1 ? "" : "s")") }
        if fits { checks.append("Budget covers the plan") }
        return checks
    }
}

/// The launch moment after Get it done: the lines the button shows in turn and when each is up, so the agents light up
/// one by one before the goal's page opens. Pure; the view runs the clock.
public enum LaunchMoment {
    public struct Step: Hashable, Sendable {
        public var label: String
        /// Seconds after the press.
        public var at: Double
    }

    /// Seconds between one agent lighting up and the next.
    public static let lightGap = 0.35
    /// Seconds before the first lights.
    public static let lightStart = 0.5

    /// When agent `index` lights up.
    public static func lights(_ index: Int) -> Double { lightStart + Double(index) * lightGap }

    /// The lines in order. `agents`: how many lanes light; `tracking`: the tracker issue is made first.
    public static func steps(agents: Int, tracking: Bool) -> [Step] {
        var steps: [Step] = []
        var clock = 0.0
        if tracking {
            steps.append(Step(label: "Creating the tracker issue", at: 0))
            clock = 0.7
        }
        steps.append(Step(label: "Briefing the agents", at: clock))
        let lit = lights(max(agents, 1) - 1) + lightGap
        steps.append(Step(label: "Working", at: max(clock, lit)))
        steps.append(Step(label: "Landing on the overview", at: max(clock, lit) + 2.1))
        return steps
    }

    /// The line showing `elapsed` seconds after the press.
    public static func line(_ steps: [Step], at elapsed: Double) -> String? {
        steps.last { $0.at <= elapsed }?.label
    }

    /// Whether the goal's page may open: the last line has been up.
    public static func finished(_ steps: [Step], at elapsed: Double) -> Bool {
        guard let last = steps.last else { return true }
        return elapsed >= last.at + 0.6
    }
}

public extension GoalTracking {
    /// The rows the preview shows under the GitHub row once it is on: the meta issue, and the first parts as
    /// sub-issues.
    func previewLines(parts: [String], meta title: String) -> [String] {
        guard on, let repo else { return [] }
        var lines = ["Meta issue in \(repo): \(title)"]
        switch subIssues {
        case .none:
            lines.append("No sub-issues: progress shows in the meta issue.")
        case .perPart:
            lines.append("\(parts.count) sub-issue\(parts.count == 1 ? "" : "s"), closed when the part is done:")
            lines += parts.prefix(4).map { "☐ " + $0 }
            if parts.count > 4 { lines.append("…and \(parts.count - 4) more") }
        }
        return lines
    }
}
