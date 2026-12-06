import Foundation

/// A goal's lead, as an ACP chat (L0 spike). Built the way a helper runs: an `ACPClient` over an adapter, a session
/// with read tools and the heed-swarm MCP server, prompted a turn at a time. heed keeps the feed, so a lead that dies
/// is respawned from a digest of it. What the owner types while a turn runs is queued (or, when urgent, cancels the
/// turn first); a question the lead asks becomes a card whose tap is the lead's next prompt.
public actor LeadSession {
    public enum Phase: Equatable, Sendable {
        case idle, connecting, ready, turn, respawning
        case lost(String)
    }

    public struct Config: Sendable {
        public var directory: String
        public var model: String?
        /// `session/set_mode` after `session/new` (claude: `default`; codex: `read-only`), nil to leave it.
        public var mode: String?
        /// The lead's first prompt.
        public var instructions: String
        public var heed: String
        /// The environment of `heed swarm mcp`: the lead's session id, its token, the control socket.
        public var serverEnvironment: [String: String]
        /// Starts the adapter: called again on each respawn.
        public var transport: @Sendable () throws -> any ACPTransport
        /// Respawns allowed before the lead is lost.
        public var maxRespawns = 2

        public init(
            directory: String, model: String?, mode: String?, instructions: String, heed: String,
            serverEnvironment: [String: String], transport: @escaping @Sendable () throws -> any ACPTransport
        ) {
            self.directory = directory
            self.model = model
            self.mode = mode
            self.instructions = instructions
            self.heed = heed
            self.serverEnvironment = serverEnvironment
            self.transport = transport
        }
    }

    public struct Usage: Equatable, Sendable {
        public var used = 0
        public var size = 0
        public var cost: Double?

        public init(used: Int = 0, size: Int = 0, cost: Double? = nil) {
            self.used = used
            self.size = size
            self.cost = cost
        }
    }

    /// A permission the adapter asked, and what heed answered.
    public struct Permission: Equatable, Sendable {
        public var title: String
        public var kind: ACPToolKind?
        public var allowed: Bool
    }

    public struct Turn: Equatable, Sendable {
        public var prompt: String
        public var stop: ACPStopReason?
        public var seconds: Double
        public var error: String?
        /// What the turn cost, from the adapter's running total (nil when it reports none).
        public var cost: Double?
    }

    private let config: Config
    public private(set) var feed = LeadFeed()
    public private(set) var phase: Phase = .idle
    public private(set) var usage = Usage()
    public private(set) var permissions: [Permission] = []
    public private(set) var turns: [Turn] = []
    public private(set) var respawns = 0
    /// How many steers arrived while a turn was running (queued, or cancelling it).
    public private(set) var steeredDuringTurn = 0
    public private(set) var sessionID: String?
    /// Every update the adapter sent, for the spike's report.
    public private(set) var updateKinds: [String: Int] = [:]
    private var client: ACPClient?
    private var generation = 0
    private var queued: [String] = []
    private var stopped = false
    private var observer: (@Sendable () -> Void)?
    private var turnStart = Date()
    private var firstPrompt = true
    /// The cost of the sessions before this one (a respawn starts a new session whose total starts at zero), and
    /// this one's, and the total when the turn began.
    private var costBefore = 0.0
    private var sessionCost = 0.0
    private var costAtTurnStart = 0.0

    public init(_ config: Config) { self.config = config }

    public func observe(_ observer: @escaping @Sendable () -> Void) { self.observer = observer }

    // MARK: Lifecycle

    /// Connects and gives the lead its first prompt. Throws when the adapter does not start.
    public func start() async throws {
        phase = .connecting
        changed()
        do {
            try await connect()
        } catch {
            phase = .lost("\(error)")
            changed()
            throw error
        }
        phase = .ready
        beginTurn(config.instructions)
    }

    /// Ends the lead for good.
    public func stop() async {
        stopped = true
        generation += 1
        await client?.close()
        client = nil
        phase = .idle
        changed()
    }

    /// Kills the adapter as a crash would (the spike's check of the respawn).
    public func kill() async { await client?.close() }

    private func connect() async throws {
        generation += 1
        let mine = generation
        let transport = try config.transport()
        let client = ACPClient(transport: transport)
        await client.start()
        self.client = client
        Task { [weak self] in
            for await event in client.events {
                await self?.receive(event, generation: mine)
            }
        }
        _ = try await client.initialize(clientVersion: "lead-spike")
        let server = SwarmMCPRegistration.acpServer(heed: config.heed, environment: config.serverEnvironment)
        let session = try await client.newLeadSession(
            cwd: config.directory, mcpServers: [server], serverName: SwarmMCPServer.name, timeout: .seconds(120)
        )
        sessionID = session
        if let mode = config.mode { try? await client.setMode(sessionID: session, mode: mode) }
        if let model = config.model { try? await client.setModel(sessionID: session, model: model) }
    }

    // MARK: What the owner does

    /// The owner types: a bubble, and a turn now when the lead is between turns, else after the current one (or,
    /// `urgent`, after cancelling it).
    public func steer(_ text: String, urgent: Bool = false) async {
        feed.user(text)
        changed()
        await deliver(text, urgent: urgent)
    }

    /// The owner taps an answer on a question card: the card shows it, and the lead is told as its next prompt.
    public func answer(question id: Int, with option: String) async {
        guard let question = feed.openQuestions.first(where: { $0.id == id }),
              feed.answer(id, with: option) else { return }
        changed()
        await deliver("The owner answered your question #\(id) (\"\(question.text)\"): \(option)", urgent: false)
    }

    private func deliver(_ text: String, urgent: Bool) async {
        switch phase {
        case .ready:
            beginTurn(text)
        case .turn:
            steeredDuringTurn += 1
            queued.append(text)
            if urgent, let client, let sessionID { await client.cancel(sessionID: sessionID) }
        case .connecting, .respawning:
            queued.append(text)
        case .idle, .lost:
            break
        }
    }

    // MARK: Turns

    private func beginTurn(_ text: String) {
        guard let client, let sessionID else { return }
        phase = .turn
        turnStart = Date()
        costAtTurnStart = costBefore + sessionCost
        feed.endBubble()
        changed()
        let mine = generation
        let prompt = firstPrompt ? text : text
        firstPrompt = false
        Task { [weak self] in
            do {
                let stop = try await client.prompt(sessionID: sessionID, text: .owner(prompt))
                await self?.turnEnded(prompt, stop: stop, error: nil, generation: mine)
            } catch {
                await self?.turnEnded(prompt, stop: nil, error: error, generation: mine)
            }
        }
    }

    private func turnEnded(_ prompt: String, stop: ACPStopReason?, error: Error?, generation mine: Int) async {
        guard mine == generation, !stopped else { return }
        turns.append(Turn(
            prompt: prompt, stop: stop, seconds: Date().timeIntervalSince(turnStart), error: error.map { "\($0)" },
            cost: usage.cost.map { $0 - costAtTurnStart }
        ))
        if error != nil {
            await respawn(because: "\(error!)")
            return
        }
        phase = .ready
        feed.endBubble()
        changed()
        if !queued.isEmpty {
            let next = queued.joined(separator: "\n\n")
            queued.removeAll()
            beginTurn(next)
        }
    }

    // MARK: Respawn

    private func respawn(because why: String) async {
        guard !stopped else { return }
        generation += 1
        let old = client
        client = nil
        costBefore += sessionCost
        sessionCost = 0
        await old?.close()
        guard respawns < config.maxRespawns else {
            phase = .lost(why)
            feed.line("the lead is lost: \(why)")
            changed()
            return
        }
        respawns += 1
        phase = .respawning
        feed.line("lead reconnecting")
        changed()
        do {
            try await connect()
        } catch {
            await respawn(because: "\(error)")
            return
        }
        let digest = """
        \(config.instructions)

        You were restarted: your adapter exited. This is what happened so far; do not repeat it.
        \(feed.digest())
        """
        phase = .ready
        let more = queued
        queued.removeAll()
        beginTurn(([digest] + more).joined(separator: "\n\n"))
    }

    // MARK: What the adapter sends

    private func receive(_ event: ACPEvent, generation mine: Int) async {
        guard mine == generation else { return }
        switch event {
        case let .update(_, update):
            apply(update)
        case let .permission(id, _, request):
            let call = request.toolCall
            let title = call.title ?? "a tool call"
            let ours = title.contains(SwarmMCPServer.name) || ["ask", "note", "report"].contains { title.hasSuffix($0) }
            let safe = ours || call.kind == .read || call.kind == .search
            let option = safe ? (request.option(.allowOnce) ?? request.option(.allowAlways))
                : (request.option(.rejectOnce) ?? request.option(.rejectAlways))
            permissions.append(Permission(title: title, kind: call.kind, allowed: safe && option != nil))
            await client?.answerPermission(id, optionID: option?.id)
            changed()
        case let .closed(reason):
            guard !stopped else { return }
            await respawn(because: reason ?? "the adapter exited")
        }
    }

    private func apply(_ update: ACPUpdate) {
        switch update {
        case let .agentMessage(text):
            updateKinds["message", default: 0] += 1
            feed.agent(text)
        case .agentThought:
            updateKinds["thought", default: 0] += 1
        case let .toolCall(call):
            updateKinds["tool", default: 0] += 1
            let title = call.title ?? "a tool call"
            if !title.contains(SwarmMCPServer.name) {
                feed.line(title)
            } else {
                feed.endBubble()
            }
        case let .usage(used, size, cost, _):
            if let cost { sessionCost = cost }
            usage = Usage(
                used: used,
                size: size,
                cost: cost == nil && usage.cost == nil ? nil : costBefore + sessionCost
            )
        case let .other(kind):
            updateKinds[kind, default: 0] += 1
        default:
            break
        }
        changed()
    }

    // MARK: Tools (what `heed swarm mcp` calls)

    /// A tool call from the lead, over the control socket.
    public func handle(tool: String, arguments: JSONValue?) -> RecallToolResult {
        defer { changed() }
        switch LeadTool(rawValue: tool) {
        case .ask:
            guard let text = arguments?["question"]?.string, !text.isEmpty else {
                return .failure("ask needs a question")
            }
            let options = arguments?["options"]?.array?.compactMap(\.string) ?? []
            guard !options.isEmpty else { return .failure("ask needs options the owner can tap") }
            let question = feed.ask(text, options: options)
            return RecallToolResult(
                text: "Asked as question #\(question.id). The owner's answer arrives as your next "
                    + "message. End your turn now.",
                isError: false
            )
        case .note:
            guard let text = arguments?["text"]?.string, !text.isEmpty else { return .failure("note needs text") }
            feed.line("note: \(text)")
            return RecallToolResult(text: "noted", isError: false)
        case .report:
            feed.status(since: arguments?["since"]?.string ?? "", next: arguments?["next"]?.string ?? "")
            return RecallToolResult(text: "reported", isError: false)
        case nil:
            return .failure("no tool called \(tool)")
        }
    }

    private func changed() { observer?() }
}
