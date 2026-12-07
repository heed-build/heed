import Foundation

/// How a swarm's lead runs. Every lead is an ACP chat now; a stored swarm with no kind had a terminal lead before it.
public enum LeadKind: String, Hashable, Sendable, Codable {
    case acp, terminal
}

/// `[goals]`'s lead settings: the lead's models and what it costs.
public struct LeadSettings: Hashable, Sendable {
    /// `lead_model`: the lead's model (mid-tier).
    public var model = "sonnet"
    /// `lead_model_complex`: the higher tier offered for a complex goal.
    public var complexModel = "opus"
    /// `lead_cap`: dollars one goal's lead may spend before it waits for you; 0: no cap.
    public var cap = 2.0

    public init(model: String = "sonnet", complexModel: String = "opus", cap: Double = 2) {
        self.model = model
        self.complexModel = complexModel
        self.cap = cap
    }
}

/// Whether a goal is complex enough to offer the lead's higher tier. The rule belongs to the goal's core models
/// (`GoalComplexity` there once it lands); until then a swarm of this many tasks or more counts.
public protocol LeadComplexity: Sendable {
    var isComplex: Bool { get }
}

public struct TaskCountComplexity: LeadComplexity {
    public static let threshold = 8
    public var tasks: Int
    public init(tasks: Int) { self.tasks = tasks }
    public var isComplex: Bool { tasks >= Self.threshold }
}

public enum LeadChoice {
    /// The agents whose ACP path has been run against heed: claude. The others (codex, opencode, gemini) have an ACP
    /// way and can lead, but are not yet verified.
    public static let verified: Set<String> = ["claude"]

    /// What leads: `adapter`, and `note` (one short line for the Lead page) when it is not the agent the goal asked
    /// for.
    public struct Pick: Equatable, Sendable {
        public var adapter: ACPAdapter
        public var note: String?
    }

    /// The agent that leads: `agent` when heed knows an ACP way to it and its adapter is installed, else the first
    /// agent that has one (claude first, then the order of `ACPAgents.known`). Nil when no adapter is installed.
    /// `installed` holds the agents whose adapter was found.
    public static func pick(agent: String, installed: Set<String>) -> Pick? {
        let asked = ACPAgents.adapter(for: agent)
        if let asked, installed.contains(asked.agent) { return Pick(adapter: asked, note: nil) }
        guard let next = ACPAgents.known.first(where: { installed.contains($0.agent) }) else { return nil }
        let why = asked.map { "\($0.executable) is not installed" } ?? "\(agent) has no chat lead"
        return Pick(adapter: next, note: "\(why), so \(next.agent) leads")
    }

    /// A goal whose lead ran as a terminal tab (every swarm before the chat): it has no chat to show. The Lead page
    /// says so once, with one action that starts the chat lead from the plan and the log.
    public static func ranInATerminal(_ kind: LeadKind?) -> Bool { kind != .acp }

    public static let terminalNote = "This goal's lead ran in a terminal."

    /// The model the lead runs on: the mid-tier one, or the higher tier when the goal is complex and the owner took
    /// the offer.
    public static func model(_ settings: LeadSettings, complexity: LeadComplexity?, higher: Bool) -> String {
        higher && complexity?.isComplex == true ? settings.complexModel : settings.model
    }
}
