import Foundation

/// How a swarm's lead runs: as an ACP chat, or in a terminal tab (the way every swarm so far has). Nil on a stored
/// swarm means terminal.
public enum LeadKind: String, Hashable, Sendable, Codable {
    case acp, terminal
}

/// `[goals]`'s lead settings: whether new swarms get the chat lead, and what it costs.
public struct LeadSettings: Hashable, Sendable {
    /// `lead_chat`: new swarms get an ACP lead (the chat). Off: the terminal lead, as before.
    public var chat = false
    /// `lead_model`: the lead's model (mid-tier).
    public var model = "sonnet"
    /// `lead_model_complex`: the higher tier offered for a complex goal.
    public var complexModel = "opus"
    /// `lead_cap`: dollars one goal's lead may spend before it waits for you; 0: no cap.
    public var cap = 2.0

    public init(chat: Bool = false, model: String = "sonnet", complexModel: String = "opus", cap: Double = 2) {
        self.chat = chat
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
    /// What starts the lead of a new swarm: the chat over `adapter`, or the terminal with why.
    public enum Way: Equatable, Sendable {
        case chat(ACPAdapter)
        case terminal(why: String)
    }

    /// The agents whose ACP path has been run against heed: claude. Codex has an adapter and heed answers its
    /// permission asks itself, but it is not yet verified.
    public static let verified: Set<String> = ["claude"]

    public static func way(agent: String, settings: LeadSettings, adapterFound: Bool = true) -> Way {
        guard settings.chat else { return .terminal(why: "the chat lead is off ([goals] lead_chat)") }
        guard let adapter = ACPAgents.adapter(for: agent) else {
            return .terminal(why: "heed knows no ACP way to \(agent): its lead runs in a terminal")
        }
        guard adapterFound else {
            return .terminal(why: "\(adapter.executable) is not installed: the lead runs in a terminal")
        }
        return .chat(adapter)
    }

    /// The model the lead runs on: the mid-tier one, or the higher tier when the goal is complex and the owner took
    /// the offer.
    public static func model(_ settings: LeadSettings, complexity: LeadComplexity?, higher: Bool) -> String {
        higher && complexity?.isComplex == true ? settings.complexModel : settings.model
    }
}
