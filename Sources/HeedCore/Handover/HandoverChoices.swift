import Foundation

/// One agent a session can be handed over to, and whether it can take it now.
public struct HandoverChoice: Equatable, Sendable, Identifiable {
    public var id: String { agent }
    public var agent: String
    /// False: it is not installed, logged out or broken, so nothing starts; `note` says why.
    public var available: Bool
    /// Why it cannot be picked, or a warning on one that can (rate limited until 3:00 PM).
    public var note: String?
    /// What heed knows of it, for the row: "installed · logged in · hooks".
    public var detail: String
    /// Whether its sessions' own history is something heed reads, so the brief can point at it.
    public var readsHistory: Bool

    public init(agent: String, available: Bool, note: String? = nil, detail: String = "", readsHistory: Bool = false) {
        self.agent = agent
        self.available = available
        self.note = note
        self.detail = detail
        self.readsHistory = readsHistory
    }
}

public enum HandoverChoices {
    /// The agents to pick from: every configured agent but the session's own and a plain shell, those that can start
    /// first (in the order Settings lists them), then those that cannot, each with its reason. `statuses` is what
    /// detection found (`AgentReadiness`, as Settings > Agents shows it); an agent with no status yet, or a custom one
    /// heed has no check for, can be picked. `limited`: agents known to be rate limited now, with when it lifts.
    public static func choices(
        current: String, agents: [AgentProfile], statuses: [LLMAgentStatus], limited: [String: Date?] = [:]
    ) -> [HandoverChoice] {
        let rows: [HandoverChoice] = agents.filter { $0.name != current && $0.name != "shell" }.map { agent in
            let status = statuses.first { $0.name == agent.name }
            let readiness = AgentReadiness.of(agent, status: status)
            let line = AgentReadiness.statusLine(agent, status: status, readiness: readiness, modified: 0)
            let reads = ["claude", "codex"].contains(agent.name)
            switch readiness {
            case .notInstalled:
                return HandoverChoice(
                    agent: agent.name,
                    available: false,
                    note: "not installed",
                    detail: line,
                    readsHistory: reads
                )
            case let .broken(reason):
                return HandoverChoice(
                    agent: agent.name,
                    available: false,
                    note: reason,
                    detail: line,
                    readsHistory: reads
                )
            case .ready, .unchecked:
                var note: String?
                if let known = limited[agent.name] {
                    note = known.map { "rate limited until \(AgentUsage.clock($0))" } ?? "rate limited"
                }
                return HandoverChoice(agent: agent.name, available: true, note: note, detail: line, readsHistory: reads)
            }
        }
        return rows.filter(\.available) + rows.filter { !$0.available }
    }

    /// The agent the offer names: the first that can start and is not rate limited, else the first that can start.
    public static func suggested(_ choices: [HandoverChoice]) -> String? {
        let ready = choices.filter(\.available)
        return (ready.first { $0.note == nil } ?? ready.first)?.agent
    }
}
