import Foundation
import HeedCore

/// What the memory tells agents: the recall tools (`heed mcp`, read-only) and a short brief at the start. HeedCore
/// decides what they say (`RecallTools`, `RecallBrief`); this wires them to sessions, the control socket and the
/// settings.
extension AppModel {
    /// `heed mcp`'s tool calls: answered for the org of the session the token names.
    func controlRecall(_ request: ControlRequest) async -> ControlReply {
        let session = request.session ?? ""
        let org = memoryNode(forSession: session)?.instance ?? memoryInstance(forSession: session)
        return await RecallServe.reply(
            request, library: recall, enabled: config.recall.mcp, crossOrg: config.recall.crossOrg, org: org
        )
    }

    /// `heed memory stats`: how the start brief did in `instance`.
    func recallStats(as instance: String) async -> String {
        guard let index = try? await recall.index(for: instance), let stats = try? await index.briefStats() else {
            return "no brief counters yet"
        }
        return stats.lines.joined(separator: "\n")
    }

    /// The plan with what the memory tells the agent, when the task names a component with settled decisions. The
    /// tools are named only to an agent that has them: Claude on this Mac, with the tools on.
    func withRecallBrief(_ plan: StartWorkPlan) async -> StartWorkPlan {
        guard config.recall.brief, !isFixture, plan.autostart, let agent = plan.agent, plan.promotion == nil else {
            return plan
        }
        let org = plan.repos.first.map { MindmapInstance.owner(of: $0.repo.slug, context: mindmap.context) }
            ?? MindmapInstance.personal
        let tools = integration.recallMCP && agent.name == "claude" && plan.location.hostName == nil
        guard let text = await RecallBrief.build(
            for: plan.sessionID, texts: [plan.prompt, plan.name], org: org, library: recall, tools: tools
        ) else { return plan }
        var told = plan
        told.recallBrief = text
        return told
    }

    /// `mcpServers` for an ACP session started for heed session `session`: the recall server, speaking for that
    /// session's token. None when the tools are off, there is no session to speak for, or the run is untrusted.
    func recallACPServers(session: String?, trusted: Bool = true) -> [JSONValue] {
        guard config.recall.mcp, !isFixture, trusted, let session, let heed = Helper.path else { return [] }
        let token = PaneTokens.keys.token(session: session, pane: nil)
        return [RecallMCPRegistration.acpServer(
            heed: heed,
            environment: RecallMCPRegistration.environment(
                session: session, token: token, control: HeedControl.socketPath()
            )
        )]
    }
}
