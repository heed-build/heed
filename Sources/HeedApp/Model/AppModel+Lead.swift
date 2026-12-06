import Foundation
import HeedCore

/// L0 spike: the goal's lead as an ACP chat (`LeadSession`), behind `HEED_LEAD_CHAT=1`. The lead's tools
/// (`heed swarm mcp`) come back here over the control socket as `.lead` requests.
extension AppModel {
    /// Starts a lead on `goal`, in a scratch folder (the spike has no repo to read yet).
    func startLeadSpike(goal: HeedGoal) async {
        let model = lead
        model.failure = nil
        guard case let .ready(adapter, executable) = await helperAvailability(), let heed = Helper.path else {
            model.failure = "no ACP adapter to start the lead with: \(helpers.availability?.text ?? "unknown")"
            return
        }
        let id = "lead-\(goal.id)"
        let token = PaneTokens.keys.token(session: id, pane: nil)
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = await ToolLocator.shared.executable(adapter.executable).pathVariable
        let directory = (NSTemporaryDirectory() as NSString).appendingPathComponent("heed-lead-\(goal.id)")
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let environmentCopy = environment
        let config = LeadSession.Config(
            directory: directory, model: adapter.agent == "claude" ? "haiku" : nil,
            mode: adapter.agent == "claude" ? "default" : nil,
            instructions: """
            You lead the goal "\(goal.title)". The owner reads you in heed as a chat. You have three tools from the \
            heed-swarm server: ask (a question with tappable options), note and report. Say hello in one sentence, \
            then ask what to work on first with two or three options, and wait for the answer. Never edit files.
            """,
            heed: heed,
            serverEnvironment: RecallMCPRegistration.environment(
                session: id, token: token, control: HeedControl.socketPath()
            ),
            transport: {
                try ACPProcessTransport(
                    executable: executable, arguments: adapter.arguments, directory: directory,
                    environment: environmentCopy
                )
            }
        )
        let session = LeadSession(config)
        leadSessions[id] = session
        await model.attach(session, goal: goal.id)
        do {
            try await session.start()
        } catch {
            model.failure = "\(error)"
        }
    }

    /// A tool call from a lead's `heed swarm mcp`: answered by the session the token names.
    func controlLead(_ request: ControlRequest) async -> ControlReply {
        guard let id = request.session, let session = leadSessions[id] else {
            return .failure("no lead is running for this session", id: request.id)
        }
        guard let words = request.arguments, words.count == 2 else {
            return .failure("lead: a tool name and its arguments", id: request.id)
        }
        let result = await session.handle(tool: words[0], arguments: JSONValue.parse(words[1]))
        return result.isError ? .failure(result.text, id: request.id) : ControlReply(
            id: request.id,
            memory: result.text
        )
    }
}
