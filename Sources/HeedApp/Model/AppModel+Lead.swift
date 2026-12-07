import Foundation
import HeedCore

/// The goal's lead as an ACP chat (`LeadSession`), behind `[goals] lead_chat`. heed starts it like a helper (an
/// `ACPClient` over the adapter, read tools and the heed-goal MCP server); everything it does goes through the ops a
/// terminal lead used through `heed swarm`, so the plan, the steering log and the numbers stay heed's. Its tools
/// (`heed goal mcp`) come back here over the control socket as `.lead` requests. A swarm that started with a terminal
/// lead keeps it (`GoalSwarm.leadKind` nil), and so does one whose agent has no ACP way or whose adapter will not
/// start.
extension AppModel {
    /// The page's model for `swarm`.
    func leadModel(_ swarm: String) -> LeadModel {
        if let known = leadModels[swarm] { return known }
        let made = LeadModel()
        leadModels[swarm] = made
        return made
    }

    /// Where a swarm's chat is kept, so the page opens at once and a restart picks up where it was.
    func leadFeedStore(_ swarm: GoalSwarm) -> LeadFeedStore {
        LeadFeedStore(url: goals.files.folder(swarm.goal).appendingPathComponent("lead-swarm-\(swarm.number).json"))
    }

    /// Starts the lead of `swarm`: the chat when it is on and can start, else the terminal lead, saying why.
    func startLead(_ swarm: GoalSwarm) {
        guard config.goals.lead.chat, !isFixture, tutor == nil else { return startTerminalLead(swarm) }
        Task { @MainActor in
            if let why = await startChatLead(swarm, higher: false) {
                leadModel(swarm.id).fallback = why
                say("the lead of \(goals.snapshot.goal(swarm.goal)?.title ?? "the goal") runs in a terminal: \(why)")
                startTerminalLead(swarm)
            }
        }
    }

    /// Starts the chat lead. Returns why it could not (the caller starts the terminal lead), nil when it runs.
    func startChatLead(_ swarm: GoalSwarm, higher: Bool) async -> String? {
        guard let goal = goals.snapshot.goal(swarm.goal), let ops = goals.ops else { return "Goals did not open" }
        let settings = swarm.settings
        let adapter: ACPAdapter
        var executable: String?
        let known = ACPAgents.adapter(for: settings.lead.agent)
        if let known { executable = await ToolLocator.shared.executable(known.executable).path }
        switch LeadChoice
            .way(agent: settings.lead.agent, settings: config.goals.lead, adapterFound: executable != nil)
        {
        case let .terminal(why): return why
        case let .chat(chosen): adapter = chosen
        }
        guard let executable, let heed = Helper.path else { return "heed's helper is not installed" }
        guard settings.location.hostName == nil else { return "the chat lead runs on this Mac, not on a host" }
        guard let first = settings.repos.compactMap({ slug in
            repos.first { $0.repo.slug == slug && $0.location == settings.location }
        }).first else { return "none of the goal's repos is on this Mac" }

        let id = "lead-\(swarm.id)"
        let token = PaneTokens.keys.token(session: id, pane: nil)
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = await ToolLocator.shared.executable(adapter.executable).pathVariable
        let environmentCopy = environment
        let model = leadModel(swarm.id)
        let store = leadFeedStore(swarm)
        let restored = model.open(store: store)
        let board = try? await ops.board(of: swarm.id)
        let lead = config.goals.lead
        let name = LeadChoice.model(
            lead,
            complexity: TaskCountComplexity(tasks: board?.tasks.count ?? 0),
            higher: higher
        )
        let leadHost = adapter.agent == "claude"
        let doc = goals.files.doc(goal.id).path
        let previous = goals.snapshot.swarms(of: goal.id).first { $0.id != swarm.id && $0.summary != nil }?.summary
        let swarmID = swarm.id
        let goalID = goal.id
        let backend = SwarmLeadBackend(
            ops: ops, goal: goalID, swarm: swarmID, leadSession: id,
            facts: { [weak self] in await MainActor.run { self?.leadFacts(goal: goalID, swarm: swarmID) ?? .init() } }
        )
        var config = LeadSession.Config(
            directory: first.path, model: leadHost ? name : nil, mode: leadHost ? "default" : nil,
            instructions: LeadPrompt.chat(goal: goal.title, doc: doc, swarm: swarm, previous: previous), heed: heed,
            serverEnvironment: RecallMCPRegistration.environment(
                session: id, token: token, control: HeedControl.socketPath()
            ),
            transport: {
                try ACPProcessTransport(
                    executable: executable, arguments: adapter.arguments, directory: first.path,
                    environment: environmentCopy
                )
            }
        )
        config.backend = backend
        config.state = { await backend.stateBlock() }
        config.cap = lead.cap
        let session = LeadSession(config, feed: restored ?? LeadFeed())
        leadSessions[id] = session
        await model.attach(session, cap: lead.cap)
        do {
            try await session.start()
        } catch {
            leadSessions[id] = nil
            model.stop()
            return "\(adapter.title) did not start: \(error)"
        }
        try? await ops.setLead(swarm: swarm.id, session: id, kind: .acp, now: Clock.now)
        applyGoalPointers()
        say("\(settings.lead.label) leads \(goal.title) as a chat")
        watchLeadApprovals(swarm.id)
        return nil
    }

    /// The lead's page asked for the higher tier on a complex goal, or to start again: the chat is closed and a new
    /// session opens from the saved feed.
    func restartLead(_ swarm: GoalSwarm, higher: Bool) {
        let model = leadModel(swarm.id)
        model.stop()
        leadSessions["lead-\(swarm.id)"] = nil
        Task { @MainActor in
            if let why = await startChatLead(swarm, higher: higher) {
                model.failure = why
            }
        }
    }

    /// The chat lead could not be kept: the terminal lead takes the swarm.
    func useTerminalLead(_ swarm: GoalSwarm) {
        let model = leadModel(swarm.id)
        model.stop()
        leadSessions["lead-\(swarm.id)"] = nil
        model.fallback = "you moved it to a terminal"
        startTerminalLead(swarm)
    }

    /// What only the app knows, for the lead's numbers: which tasks are done. (Bars are not counted yet.)
    func leadFacts(goal: String, swarm: String) -> SwarmLeadBackend.Facts {
        var done: Set<String> = []
        if let page = goalPage(goal) {
            for (id, state) in page.states where state.isDone {
                done.insert(id)
            }
        }
        return SwarmLeadBackend.Facts(done: done, leadSpend: leadModels[swarm]?.spend ?? 0)
    }

    /// The swarm's workers' permission asks, as cards on the Lead page while they wait (the approvals modal answers).
    private func watchLeadApprovals(_ swarm: String) {
        Task { @MainActor [weak self] in
            var shown: Set<String> = []
            while let self, let model = leadModels[swarm], model.isRunning {
                let sessions = Set(liveWorkers.values.filter { $0.swarm == swarm }.map(\.sessionID))
                let asks = approvals.queue.asks.filter { sessions.contains($0.session) }
                for ask in asks {
                    let what = ask.command ?? ask.paths.first ?? ""
                    model.approval(id: ask.id, text: "\(ask.agent) asks to use \(ask.tool) \(what)", state: "waiting")
                    shown.insert(ask.id)
                }
                let waiting = Set(asks.map(\.id))
                for id in shown.subtracting(waiting) {
                    let decision = approvals.queue.answered.first { $0.key == id }.map { "\($0.decision)" } ?? "answered"
                    model.approval(id: id, text: "a permission ask", state: decision)
                    shown.remove(id)
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// A tool call from a lead's `heed goal mcp`: answered by the session the token names.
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

    /// `lead.updates [card|prose]`: how the lead's status updates read; no word picks the other.
    func setLeadUpdates(_ word: String?) {
        goals.leadUpdates = word.flatMap(LeadUpdateStyle.init(rawValue:)) ?? goals.leadUpdates.other
    }
}
