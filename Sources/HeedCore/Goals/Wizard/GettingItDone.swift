import Foundation

/// How much say you keep once work starts: the four notches of the Getting it done slider. One notch sets what used to
/// be three rows (how careful, who you are asked, who merges); the always-yours questions stay yours at every notch.
public enum GoalAutonomy: String, Hashable, Sendable, Codable, CaseIterable {
    /// Every question comes to you and you merge each PR.
    case askMe
    /// You hear about plan changes; heed answers small choices and merges after a reviewer passes.
    case planChanges
    /// You hear only when an agent is stuck or the budget is nearly used.
    case onlyWhenStuck
    /// No questions: heed decides and you read the summary.
    case handsOff

    /// 1...4, left to right.
    public var notch: Int { Self.allCases.firstIndex(of: self)! + 1 }

    public init?(notch: Int) {
        guard Self.allCases.indices.contains(notch - 1) else { return nil }
        self = Self.allCases[notch - 1]
    }

    public static let `default` = GoalAutonomy.planChanges

    public var title: String {
        switch self {
        case .askMe: "Ask me everything"
        case .planChanges: "Plan changes"
        case .onlyWhenStuck: "Only when stuck"
        case .handsOff: "Hands off"
        }
    }

    /// The line under the slider.
    public var line: String {
        switch self {
        case .askMe: "Every question comes to you and you merge each pull request. A reviewer checks every part."
        case .planChanges: "You hear about plan changes. heed answers small choices and merges after a reviewer passes."
        case .onlyWhenStuck:
            "You hear only when an agent is stuck or the budget is nearly used. heed merges after the checks pass."
        case .handsOff:
            "No questions. heed decides, merges after the checks pass, and you read the summary at the end."
        }
    }

    /// What has to pass before a part merges, as the launch row lists it.
    public var checks: [String] {
        switch self {
        case .askMe: ["CI", "Reviewer on every part", "You merge"]
        case .planChanges: ["CI", "Reviewer", "You at the end"]
        case .onlyWhenStuck: ["CI", "Reviewer on large parts"]
        case .handsOff: ["CI"]
        }
    }

    /// How careful follows from it: every part reviewed and yours at the top notch, less as you hand over.
    public var care: CareLevel {
        switch self {
        case .askMe: .thorough
        case .planChanges: .standard
        case .onlyWhenStuck, .handsOff: .quick
        }
    }

    /// Whether every question comes to you (the controller answers none).
    public var asksEverything: Bool { self == .askMe }

    /// Who merges a part's PR once its checks pass.
    public var merge: GoChoices.Merge { self == .askMe ? .askMe : .heed }

    /// The swarm's own setting for plan changes: checked in per phase, asked when the plan changes, or never asked.
    public var swarm: SwarmSettings.Autonomy {
        switch self {
        case .askMe: .eachPhase
        case .planChanges: .planChanges
        case .onlyWhenStuck, .handsOff: .toTheEnd
        }
    }

    /// The questions that are yours at every notch, whatever else is handed over: the goal, limits (and more agents or
    /// time), deleting data, merging to main.
    public static var alwaysYours: [SwarmAuthority.Category] {
        SwarmAuthority.Category.allCases.filter(\.alwaysYou)
    }
}

/// The model the goal's lead runs on. The lead is the judgement in a swarm (it briefs, checks, answers workers, writes
/// the summary), so it runs on a mid tier by default and its spend counts against the budget; a plan that is complex
/// is offered the higher tier (`LeadSuggestion`).
public enum LeadTier: String, Hashable, Sendable, Codable, CaseIterable {
    case economy, standard, strong

    public static let `default` = LeadTier.standard

    public var title: String {
        switch self {
        case .economy: "Light"
        case .standard: "Standard"
        case .strong: "Strong"
        }
    }

    /// The model tier it runs on: cheap, the next step up, or the agent's strongest.
    public var tier: LLMTier {
        switch self {
        case .economy: .cheap
        case .standard: .standard
        case .strong: .strong
        }
    }

    /// The model the lead's agent runs for this tier (`sonnet` for claude's standard); nil leaves the agent's own
    /// default.
    public func model(agent: String) -> String? { tier.model(agent: agent) }

    /// What a lead on this tier costs an hour, a rough figure until the lead is measured: it speaks in turns, only when
    /// something happens, so most of an hour it costs nothing.
    public var dollarsPerHour: Double {
        switch self {
        case .economy: 0.1
        case .standard: 0.4
        case .strong: 1.5
        }
    }

    /// The lead's share of the budget for `hours` of goal.
    public func dollars(hours: Double) -> Double { dollarsPerHour * max(hours, 0) }

    public var next: LeadTier? {
        let all = Self.allCases
        let index = all.firstIndex(of: self)! + 1
        return index < all.count ? all[index] : nil
    }
}

/// What makes a plan complex enough to offer the lead a higher tier: how many items, how deep the chain of items
/// waiting
/// for each other, how many the planner is unsure of, how many repos it touches, and what is riding on it.
public struct PlanComplexity: Hashable, Sendable {
    public var items: Int
    /// The longest chain of items waiting for each other.
    public var depth: Int
    public var unsure: Int
    public var repos: Int
    public var stakes: GoalProfile.Stakes?

    public init(items: Int, depth: Int = 1, unsure: Int = 0, repos: Int = 1, stakes: GoalProfile.Stakes? = nil) {
        self.items = items
        self.depth = depth
        self.unsure = unsure
        self.repos = repos
        self.stakes = stakes
    }

    public init(plan: WizardPlan, repos: Int = 1, stakes: GoalProfile.Stakes? = nil) {
        let items = plan.itemsOrSteps
        let byID = Dictionary(items.map { ($0.id, $0) }) { first, _ in first }
        var depth: [String: Int] = [:]
        func chain(_ id: String, _ seen: Set<String>) -> Int {
            if let known = depth[id] { return known }
            guard let item = byID[id], !seen.contains(id) else { return 0 }
            let longest = item.after.map { chain($0, seen.union([id])) }.max() ?? 0
            depth[id] = longest + 1
            return longest + 1
        }
        self.init(
            items: items.count, depth: items.map { chain($0.id, []) }.max() ?? 0,
            unsure: items.count(where: \.isUnsure), repos: repos, stakes: stakes
        )
    }

    /// Points toward a stronger lead: 2 for a plan of fifteen items or more (1 from ten), 1 for a chain of five or
    /// more,
    /// 1 for three items the planner is unsure of (2 from five), 1 for three repos or more, 1 when other code depends
    /// on it.
    public var points: Int {
        var points = 0
        points += items >= 15 ? 2 : items >= 10 ? 1 : 0
        points += depth >= 5 ? 1 : 0
        points += unsure >= 5 ? 2 : unsure >= 3 ? 1 : 0
        points += repos >= 3 ? 1 : 0
        points += stakes == .publicAPI ? 1 : 0
        return points
    }
}

/// An offer to run the lead a tier up, and why.
public struct LeadSuggestion: Hashable, Sendable {
    public var tier: LeadTier
    public var reason: String

    /// The points at which a plan is complex enough to offer the next tier.
    public static let threshold = 3

    /// The tier to offer above `current`, when the plan is complex (`PlanComplexity.points` reach the threshold); nil
    /// when it is not, or the lead is on the top tier already. Pure: the same plan always gets the same answer.
    public static func of(_ complexity: PlanComplexity, current: LeadTier = .default) -> LeadSuggestion? {
        guard complexity.points >= threshold, let next = current.next else { return nil }
        var why: [String] = []
        if complexity.items >= 10 { why.append("\(complexity.items) items") }
        if complexity.depth >= 5 { why.append("a chain of \(complexity.depth)") }
        if complexity.unsure >= 3 { why.append("\(complexity.unsure) the planner is unsure of") }
        if complexity.repos >= 3 { why.append("\(complexity.repos) repos") }
        if complexity.stakes == .publicAPI { why.append("other code depends on it") }
        return LeadSuggestion(
            tier: next,
            reason: "The plan is complex (" + why.joined(separator: ", ") + "): a \(next.title.lowercased()) lead "
                + "keeps it together, at about $\(String(format: "%.2f", next.dollarsPerHour)) an hour."
        )
    }
}

/// Tracking the goal on GitHub: one tracker repo, any repo you can write issues in, and whether each part gets a
/// sub-issue there. Off by default: tracking publishes, so turning it on is one confirmation.
public struct GoalTracking: Hashable, Sendable, Codable {
    public enum SubIssues: String, Hashable, Sendable, Codable, CaseIterable {
        /// The meta issue only: it lists the parts.
        case none
        /// A sub-issue per part, under the meta issue.
        case perPart

        public var title: String { self == .none ? "none" : "one per part" }
    }

    public var on: Bool
    /// `org/name`; nil until one is chosen.
    public var repo: String?
    public var subIssues: SubIssues

    public init(on: Bool = false, repo: String? = nil, subIssues: SubIssues = .perPart) {
        self.on = on
        self.repo = repo.flatMap(TrackerCheck.slug)
        self.subIssues = subIssues
    }

    public static let off = GoalTracking()

    /// What a new goal in `repo` starts with: the configured tracker for it and whether mirroring is on from the start
    /// (`[goals] mirror`, `tracker`, per org and repo).
    public static func defaults(_ settings: GoalMirrorSettings, repo: String?) -> GoalTracking {
        GoalTracking(
            on: settings.mirrors(for: repo) && settings.tracker(for: repo) != nil,
            repo: settings.tracker(for: repo)
        )
    }

    /// Why it cannot be applied yet, in words; nil when it can. On needs a tracker repo as `org/name`.
    public var problem: String? {
        guard on else { return nil }
        guard repo != nil else { return "pick the repo the issues go in: org/name" }
        return nil
    }

    /// What the row says it will do, for its confirm sheet: it publishes.
    public func preview(parts: Int) -> String? {
        guard on, let repo else { return nil }
        let subs = subIssues == .perPart ? " and \(parts) sub-issue\(parts == 1 ? "" : "s")" : ""
        return "heed will publish a meta issue\(subs) in \(repo)."
    }
}

public extension TrackerCheck {
    /// One line for under the tracker field: it works, or why not.
    var line: String { problem ?? "\(repo): issues are on and you can write there" }
}

/// The three sliders of Getting it done, the lead and GitHub: everything the last wizard step settles. Replaces the
/// Panel step and the Who works, Ask me and Merge rows. How careful is not a setting here: it follows from the
/// autonomy.
public struct GettingItDone: Hashable, Sendable, Codable {
    /// 1...`SplitGranularity.notches`: few big parts to many small ones.
    public var granularity: Int
    /// The most the goal may spend, dollars: the lead, the workers beyond what you pay already, the reviews.
    public var budget: Double
    public var autonomy: GoalAutonomy
    public var lead: LeadTier
    public var tracking: GoalTracking

    public static let budgetRange: ClosedRange<Double> = 5 ... 100
    public static let budgetStep = 5.0
    public static let defaultBudget = 25.0

    public init(
        granularity: Int = SplitGranularity.middle, budget: Double = GettingItDone.defaultBudget,
        autonomy: GoalAutonomy = .default, lead: LeadTier = .default, tracking: GoalTracking = .off
    ) {
        self.granularity = min(max(granularity, 1), SplitGranularity.notches)
        self.budget = Self.snap(budget)
        self.autonomy = autonomy
        self.lead = lead
        self.tracking = tracking
    }

    /// A budget on the slider's steps, inside its range.
    public static func snap(_ dollars: Double) -> Double {
        let stepped = (dollars / budgetStep).rounded() * budgetStep
        return min(max(stepped, budgetRange.lowerBound), budgetRange.upperBound)
    }

    /// How careful this comes to.
    public var care: CareLevel { autonomy.care }

    /// What a wizard that went through the old Go and How careful steps comes to in the new ones: its budget kept as it
    /// was; the autonomy its choices add up to (every question or every merge yours, or a thorough level: ask me; a
    /// quick level: only when stuck; else the default); the middle granularity.
    public static func migrating(careful: CareLevel?, go choices: GoChoices?) -> GettingItDone {
        var autonomy = GoalAutonomy.default
        if choices?.ask == .everyQuestion || choices?.merge == .askMe || careful == .thorough {
            autonomy = .askMe
        } else if careful == .quick {
            autonomy = .onlyWhenStuck
        }
        return GettingItDone(budget: choices?.budget ?? defaultBudget, autonomy: autonomy)
    }

    /// The old Go choices this comes to, for the parts of the app that still read them: helpers only (sessions mode is
    /// gone), `atOnce` parts together.
    public func choices(atOnce: Int) -> GoChoices {
        GoChoices(
            who: .helpers,
            atOnce: atOnce,
            ask: autonomy.asksEverything ? .everyQuestion : .planChanges,
            budget: budget,
            merge: autonomy.merge
        )
    }

    /// Go, as the swarm it starts: the split's settings (`GoLaunch.of`) with this step's choices written over them: the
    /// autonomy notch and the plan-change setting that follows, the lead's tier and model, and the budget as the dollar
    /// limit. Helpers only.
    public func launch(
        distribution: SplitDistribution, care: CarePlan, repos: [String], defaultAgent: String
    ) -> GoLaunch {
        var launch = GoLaunch.of(
            draft: distribution.draft, choices: choices(atOnce: distribution.atOnce), care: care, repos: repos,
            defaultAgent: defaultAgent
        )
        launch.settings.autonomy = autonomy.swarm
        launch.settings.notch = autonomy
        launch.settings.leadTier = lead
        launch.settings.lead.model = lead.model(agent: launch.settings.lead.agent) ?? launch.settings.lead.model
        launch.settings.limits.dollars = budget
        return launch
    }
}
