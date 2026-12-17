import Foundation

/// Handing a session's work to a different agent in a new session (`session.handover`). The new session works in the
/// same worktrees and branch (nothing is copied, so uncommitted work carries over) with the target agent, started on
/// the brief. The old session stays, marked handed over, and the two link both ways.
///
/// This is not `agent.switch` (`Handoff`), which replaces the agent in the same session and stops the old one.
public enum Handover {
    /// What a handover makes: the new session and its layout, the old session as it stays, and what the app starts.
    public struct Plan: Sendable {
        public var session: Session
        public var layout: SessionLayout
        /// The old session with its link and the pull requests it gave up.
        public var old: Session
        /// The agent's own session id heed assigned at launch.
        public var agentSession: String
        /// The brief, when this agent takes its prompt typed once it is idle (`paste` and `file` delivery); nil when
        /// the launch command carries it.
        public var typed: Prompt?
        /// The pull requests that now belong to the new session.
        public var movedPulls: [PullRef]

        public var changes: [DomainChange] {
            [.sessionUpserted(old), .sessionUpserted(session), .layoutChanged(session: session.id, layout)]
        }
    }

    /// Why a handover cannot start, before anything is made.
    public enum Refusal: Error, Equatable, CustomStringConvertible {
        case sameAgent(String)
        case noDirectory
        case notAgent
        case alreadyHandedOver(String)

        public var description: String {
            switch self {
            case let .sameAgent(agent): "\(agent) is already the session's agent: pick another"
            case .noDirectory: "the session has no worktree or folder to carry on in"
            case .notAgent: "the session has no agent to hand over from (it is a shell)"
            case let .alreadyHandedOver(agent): "its work was already handed over to \(agent)"
            }
        }
    }

    /// The plan for handing `old` to `agent`: its new session in the same place, the agent launched on `brief`.
    /// `integration` and `signOff` are what Start work launches an agent with (heed's hooks, the sign-off rules).
    /// `layout` is the old session's: the new agent starts in its agent pane's directory, on the same machine.
    public static func plan(
        old: Session, layout: SessionLayout?, to agent: AgentProfile, brief: Prompt, integration: IntegrationFiles?,
        signOff: [String] = [], shellSplit: Bool = false, model: String? = nil, effort: String? = nil,
        sessionID: String = UUID().uuidString.lowercased(), agentSession: String = UUID().uuidString.lowercased(),
        now: Date = Date()
    ) throws -> Plan {
        guard old.agent != "shell" else { throw Refusal.notAgent }
        guard agent.name != old.agent else { throw Refusal.sameAgent(agent.name) }
        if let to = old.handover?.to, to.agent == agent.name { throw Refusal.alreadyHandedOver(agent.name) }
        let panes = layout?.tabs.flatMap(\.tree.panes) ?? []
        let origin = panes.first { $0.role == .agent } ?? panes.first
        guard let directory = origin?.directory ?? old.directory else { throw Refusal.noDirectory }
        let location = origin?.location ?? old.location

        var session = Session(
            id: sessionID, title: old.title, prompt: old.prompt, repos: old.repos, branch: old.branch,
            agent: agent.name,
            agentSessionID: AgentIntegration.preassignedSessionID(agent: agent, sessionID: agentSession),
            state: ObservedState(.idle, source: .guessed, reason: "taking over"), activity: "starting",
            lastActivity: now, createdAt: now, workspace: old.workspace
        )
        session.branches = old.branches
        session.worktreePaths = old.worktreePaths
        session.host = old.host
        session.kind = old.kind
        session.origin = old.origin
        session.issues = old.issues
        session.hiddenIssues = old.hiddenIssues
        session.untrackedPRs = old.untrackedPRs
        // The same task, in the same words, so naming and the sidebar read it as one piece of work.
        session.titleBy = old.titleBy
        session.handover = HandoverLink(from: HandoverLink.End(
            sessionID: old.id, agent: old.agent, title: old.title, at: now
        ))

        // Its pull requests go with the work: feedback must reach the agent that is alive.
        let pulls = old.trackedPRs
        var stays = old
        for pull in pulls {
            session.trackedPRs.append(pull)
            PullOwnership.release(pull, from: &stays, to: session, at: now)
        }
        stays.handover = HandoverLink(from: old.handover?.from, to: HandoverLink.End(
            sessionID: session.id, agent: agent.name, title: session.title, at: now
        ))
        stays.record("handed over to \(agent.name)", at: now)
        session.record(
            "taken over from \(old.agent) · same worktree, \(old.branch.isEmpty ? "same folder" : "branch \(old.branch)")",
            at: now
        )
        if !pulls
            .isEmpty { session.record("took over \(pulls.count) tracked PR\(pulls.count == 1 ? "" : "s")", at: now) }

        let extra = integration.map {
            AgentIntegration.launchArguments(agent: agent, sessionID: agentSession, files: $0, signOff: signOff)
        } ?? []
        let environment = integration.map { AgentIntegration.launchEnvironment(agent: agent, files: $0) } ?? [:]
        let command = agent.launchCommand(
            prompt: brief, extraArguments: extra, environment: environment, model: model, effort: effort
        )
        let carriesPrompt = agent.prompt == .argument || agent.prompt == .stdin
        let pane = PaneSpec(role: .agent, title: agent.name, directory: directory, command: command, location: location)
        var tab = PaneTab(title: "agent", tree: .leaf(pane))
        if shellSplit {
            tab.split(.horizontal, with: PaneSpec(
                role: .shell, title: "zsh \(session.branch)", directory: directory, location: location
            ))
            tab.focused = pane.id
        }
        return Plan(
            session: session, layout: SessionLayout(tabs: [tab]), old: stays, agentSession: agentSession,
            typed: carriesPrompt ? nil : brief, movedPulls: pulls
        )
    }
}
