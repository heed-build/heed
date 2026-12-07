import Foundation

/// What heed tells the lead between its own moves. Triggers are batched into one prompt (`LeadSession.trigger`):
/// a quiet goal produces no turns and costs nothing.
public enum LeadTrigger: Hashable, Sendable {
    case answered(question: Int, text: String)
    case workerNote(from: String, text: String)
    case taskFinished(task: String, onLongestChain: Bool)
    case barCrossed(String)
    case finishMoved(String)
    case limit(String)

    var line: String {
        switch self {
        case let .answered(question, text): "the owner answered your question #\(question): \(text)"
        case let .workerNote(from, text): "\(from) noted: \(text)"
        case let .taskFinished(task, chain): "task \(task) finished" +
            (chain ? " (it was on the longest chain: check it)" : "")
        case let .barCrossed(text), let .finishMoved(text), let .limit(text): text
        }
    }
}

/// A goal's lead, as an ACP chat. Built the way a helper runs: an `ACPClient` over an adapter, a session with read
/// tools and the heed-goal MCP server, prompted a turn at a time. heed keeps the plan, the steering log and the feed,
/// so a lead that dies is respawned from a digest; the lead adds judgement, not state.
///
/// What the owner types while a turn runs is queued (or, when urgent, cancels the turn first). A tap on a question
/// card is the lead's next prompt. heed's triggers are batched, never sent while a turn runs, and every prompt starts
/// with heed's state block, so the lead never polls.
public actor LeadSession {
    public enum Phase: Equatable, Sendable {
        case idle, connecting, ready, turn, respawning
        /// Its spend cap is reached: it waits for the owner to raise it.
        case capped
        case lost(String)
    }

    public struct Config: Sendable {
        public var directory: String
        public var model: String?
        /// `session/set_mode` after `session/new` (claude: `default`), nil to leave it.
        public var mode: String?
        /// The lead's first prompt.
        public var instructions: String
        public var heed: String
        /// The environment of `heed goal mcp`: the lead's session id, its token, the control socket.
        public var serverEnvironment: [String: String]
        /// Starts the adapter: called again on each respawn.
        public var transport: @Sendable () throws -> any ACPTransport
        /// How heed's tools are answered; nil: the spike's in-memory ones (ask, note, report only).
        public var backend: (any LeadBackend)?
        /// heed's state, for the start of every prompt (what runs, what waits, spend, finish).
        public var state: (@Sendable () async -> String)?
        /// Respawns allowed within `restartWindow` before the lead is lost.
        public var maxRespawns = 2
        public var restartWindow: TimeInterval = 600
        /// Triggers within this long of each other go in one prompt.
        public var triggerWindow: Duration = .seconds(5)
        /// Dollars the lead may spend (this and earlier sessions); 0 or nil: no cap.
        public var cap: Double?
        public var clock: @Sendable () -> Date = { Date() }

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

    private var config: Config
    public private(set) var feed: LeadFeed
    public private(set) var phase: Phase = .idle
    public private(set) var usage = Usage()
    public private(set) var permissions: [Permission] = []
    public private(set) var turns: [Turn] = []
    public private(set) var respawns = 0
    /// How many steers arrived while a turn was running (queued, or cancelling it).
    public private(set) var steeredDuringTurn = 0
    public private(set) var sessionID: String?
    /// Every update kind the adapter sent, for reports.
    public private(set) var updateKinds: [String: Int] = [:]
    private var client: ACPClient?
    private var generation = 0
    private var queued: [String] = []
    private var triggers: [LeadTrigger] = []
    private var flushing: Task<Void, Never>?
    private var respawnTimes: [Date] = []
    private var stopped = false
    private var observer: (@Sendable () -> Void)?
    private var turnStart = Date()
    private var costBefore = 0.0
    private var sessionCost = 0.0
    private var costAtTurnStart = 0.0
    private var restored: Bool
    /// The newest steering row the lead has been told about.
    private var triggerHigh: Int64?

    /// `feed`: what the page showed before (restored from disk); a lead started with one is told where it left off.
    public init(_ config: Config, feed: LeadFeed = LeadFeed()) {
        self.config = config
        self.feed = feed
        restored = !feed.items.isEmpty
    }

    public func observe(_ observer: @escaping @Sendable () -> Void) { self.observer = observer }

    /// Dollars the lead has cost, over every session it has had.
    public var spend: Double { costBefore + sessionCost }

    // MARK: Lifecycle

    /// Connects and gives the lead its first prompt. Throws when the adapter does not start (the page says why and
    /// offers
    /// Restart the lead).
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
        if restored {
            await beginTurn(framed("""
            \(config.instructions)

            heed restarted and the chat is back. This is where you left off; do not repeat it.
            \(feed.digest())
            """))
        } else {
            await beginTurn(framed(config.instructions))
        }
    }

    /// Ends the lead for good.
    public func stop() async {
        stopped = true
        generation += 1
        flushing?.cancel()
        await client?.close()
        client = nil
        phase = .idle
        changed()
    }

    /// Kills the adapter as a crash would.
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
        _ = try await client.initialize(clientVersion: "lead")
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

    /// The owner taps an answer on a question card: the card shows it, the answer is recorded as the owner's through
    /// the backend, and the lead is told as its next prompt.
    public func answer(question id: Int, with option: String) async {
        guard let question = feed.openQuestions.first(where: { $0.id == id }), feed.answer(id, with: option) else {
            return
        }
        changed()
        if let backend = config.backend { _ = await backend.answer(question: id, with: option) }
        await deliver("The owner answered your question #\(id) (\"\(question.text)\"): \(option)", urgent: false)
    }

    /// The owner's chip on a proposal. Confirm applies it through the plan ops (the numbers on the chip are what
    /// they confirmed); the lead is told either way.
    public func settle(proposal id: Int, confirm: Bool) async {
        guard let proposal = feed.proposal(id), proposal.state == .pending else { return }
        if confirm {
            if let backend = config.backend, let why = await backend.apply(proposal.change) {
                feed.settle(id, .failed, note: why)
                changed()
                await deliver(
                    "The owner confirmed \"\(proposal.change.line)\" but heed could not apply it: \(why)",
                    urgent: false
                )
                return
            }
            feed.settle(id, .confirmed)
            changed()
            await deliver("The owner confirmed your proposal: \(proposal.change.line). heed applied it.", urgent: false)
        } else {
            feed.settle(id, .dismissed)
            changed()
            await deliver(
                "The owner dismissed your proposal: \(proposal.change.line). Do not repeat it unless asked.",
                urgent: false
            )
        }
    }

    /// A worker's permission ask, as a card: shown while it waits, and settled when it is answered.
    public func approval(id: String, text: String, state: String) {
        feed.approval(id: id, text: text, state: state)
        changed()
    }

    /// heed has something the lead should know (a note, a finished task, a bar crossed): batched with whatever else
    /// arrives within the trigger window, and sent as one prompt.
    public func trigger(_ trigger: LeadTrigger) {
        guard phase != .idle, !stopped else { return }
        triggers.append(trigger)
        guard flushing == nil else { return }
        let window = config.triggerWindow
        flushing = Task { [weak self] in
            try? await Task.sleep(for: window)
            guard !Task.isCancelled else { return }
            await self?.flushTriggers()
        }
    }

    /// Sends the batched triggers now as one prompt (the timer's end; tests call it directly).
    public func flushTriggers() async {
        flushing = nil
        guard !triggers.isEmpty else { return }
        let lines = triggers.map { "- " + $0.line }
        triggers.removeAll()
        await deliver("heed has news:\n" + lines.joined(separator: "\n"), urgent: false)
    }

    /// Brings the feed in line with the steering log: answers given elsewhere (Needs you), event lines for rows not
    /// shown yet. Answers given elsewhere are triggers; the lead hears each once.
    public func sync() async {
        guard let backend = config.backend else { return }
        let answered = await feed.reconcile(answers: backend.answers())
        await feed.events(backend.events(after: feed.eventHigh))
        changed()
        for question in answered {
            trigger(.answered(question: question.id, text: question.answer ?? ""))
        }
        if triggerHigh == nil { triggerHigh = await backend.newestRow() }
        let news = await backend.triggers(after: triggerHigh ?? 0)
        for entry in news {
            triggerHigh = max(triggerHigh ?? 0, entry.row)
            trigger(entry.trigger)
        }
    }

    private func deliver(_ text: String, urgent: Bool) async {
        switch phase {
        case .ready:
            await beginTurn(framed(text))
        case .turn:
            steeredDuringTurn += 1
            queued.append(text)
            if urgent, let client, let sessionID { await client.cancel(sessionID: sessionID) }
        case .connecting, .respawning, .capped:
            queued.append(text)
        case .idle, .lost:
            break
        }
    }

    /// `text` under heed's state block.
    private func framed(_ text: String) async -> String {
        guard let state = config.state else { return text }
        return await "[heed state]\n" + state() + "\n[/heed state]\n\n" + text
    }

    // MARK: Turns

    private func beginTurn(_ text: String) {
        guard let client, let sessionID else { return }
        if let cap = config.cap, cap > 0, spend >= cap {
            phase = .capped
            queued.append(text)
            feed.line("the lead waits: its spend cap of $\(String(format: "%.2f", cap)) is reached")
            changed()
            return
        }
        phase = .turn
        turnStart = config.clock()
        costAtTurnStart = spend
        feed.endBubble()
        changed()
        let mine = generation
        Task { [weak self] in
            do {
                let stop = try await client.prompt(sessionID: sessionID, text: .owner(text))
                await self?.turnEnded(text, stop: stop, error: nil, generation: mine)
            } catch {
                await self?.turnEnded(text, stop: nil, error: error, generation: mine)
            }
        }
    }

    /// The owner raised the cap: the lead goes on with what waited.
    public func raiseCap(to cap: Double?) async {
        config.cap = cap
        guard phase == .capped else { return }
        phase = .ready
        if !queued.isEmpty {
            let next = queued.joined(separator: "\n\n")
            queued.removeAll()
            await beginTurn(framed(next))
        }
    }

    private func turnEnded(_ prompt: String, stop: ACPStopReason?, error: Error?, generation mine: Int) async {
        guard mine == generation, !stopped else { return }
        turns.append(Turn(
            prompt: prompt, stop: stop, seconds: config.clock().timeIntervalSince(turnStart),
            error: error.map { "\($0)" }, cost: usage.cost.map { $0 - costAtTurnStart }
        ))
        if let error {
            await respawn(because: "\(error)")
            return
        }
        phase = .ready
        feed.endBubble()
        changed()
        if !queued.isEmpty {
            let next = queued.joined(separator: "\n\n")
            queued.removeAll()
            await beginTurn(framed(next))
        }
    }

    // MARK: Respawn

    /// Two respawns within ten minutes are allowed; a third means the lead is lost (the caller offers the terminal
    /// lead, and the goal fails with unmet criteria).
    private func respawn(because why: String) async {
        guard !stopped else { return }
        generation += 1
        let old = client
        client = nil
        costBefore += sessionCost
        sessionCost = 0
        await old?.close()
        let now = config.clock()
        respawnTimes.removeAll { now.timeIntervalSince($0) > config.restartWindow }
        guard respawnTimes.count < config.maxRespawns else {
            phase = .lost(why)
            feed.line("the lead is lost: \(why)")
            changed()
            return
        }
        respawnTimes.append(now)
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
        await beginTurn(framed(([digest] + more).joined(separator: "\n\n")))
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
            let ours = title.contains(SwarmMCPServer.name)
                || LeadTool.allCases.contains { title.hasSuffix($0.rawValue) }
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
            toolCall(call)
        case let .usage(used, size, cost, _):
            if let cost { sessionCost = cost }
            usage = Usage(used: used, size: size, cost: cost == nil && usage.cost == nil ? nil : spend)
        case let .other(kind):
            updateKinds[kind, default: 0] += 1
        default:
            break
        }
        changed()
    }

    /// A tool call, drawn quietly: heed's own tools show as their cards, ordinary reads collapse to one line, the
    /// adapter's tool lookup (`ToolSearch`) shows nothing.
    private func toolCall(_ call: ACPToolCall) {
        let title = call.title ?? "a tool call"
        if title.contains(SwarmMCPServer.name) {
            feed.endBubble()
        } else if title == "ToolSearch" || title.hasPrefix("ToolSearch") {
            return
        } else if call.kind == .read || call.kind == .search || title.hasPrefix("Read") || title.hasPrefix("Find") {
            feed.read()
        } else {
            feed.line(title)
        }
    }

    // MARK: Tools (what `heed goal mcp` calls)

    /// A tool call from the lead, over the control socket.
    public func handle(tool name: String, arguments: JSONValue?) async -> RecallToolResult {
        defer { changed() }
        guard let tool = LeadTool(rawValue: name) else { return .failure("no tool called \(name)") }
        switch tool {
        case .report:
            let since = arguments?["since"]?.string ?? ""
            let next = arguments?["next"]?.string ?? ""
            let shown = await feed.report(since: since, next: next, pulse: config.backend?.pulse())
            return RecallToolResult(
                text: shown ? "reported" : "nothing changed since the last report: heed did not show it. Say nothing "
                    + "until something does.", isError: false
            )
        case .preview, .propose:
            return await change(tool, arguments)
        case .ask:
            let question = arguments?["question"]?.string ?? ""
            let options = arguments?["options"]?.array?.compactMap(\.string) ?? []
            guard !question.isEmpty else { return .failure("ask needs a question") }
            guard !options.isEmpty else { return .failure("ask needs options the owner can tap") }
            if let backend = config.backend {
                let reply = await backend.call(.ask, arguments)
                guard !reply.isError, let row = reply.question else { return .failure(reply.text) }
                feed.ask(row: row, question, options: options)
                return RecallToolResult(
                    text: "Asked as question #\(row). The owner's answer arrives as your next message. End your turn "
                        + "now.", isError: false
                )
            }
            let row = (feed.openQuestions.map(\.id).max() ?? 0) + 1
            feed.ask(row: row, question, options: options)
            return RecallToolResult(
                text: "Asked as question #\(row). The owner's answer arrives as your next message. End your turn now.",
                isError: false
            )
        case .note:
            if let backend = config.backend {
                let reply = await backend.call(.note, arguments)
                if reply.isError { return .failure(reply.text) }
            }
            if let text = arguments?["text"]?.string, !text.isEmpty { feed.line("note: \(text)") }
            return RecallToolResult(text: "noted", isError: false)
        case .planShow, .send, .brief, .summary, .answer:
            guard let backend = config.backend else { return .failure("\(name) needs a running goal") }
            let reply = await backend.call(tool, arguments)
            return RecallToolResult(text: reply.text, isError: reply.isError)
        }
    }

    private func change(_ tool: LeadTool, _ arguments: JSONValue?) async -> RecallToolResult {
        let change: LeadChange
        switch LeadChange.parse(arguments) {
        case let .success(parsed): change = parsed
        case let .failure(error): return .failure(error.description)
        }
        guard let backend = config.backend else { return .failure("\(tool.rawValue) needs a running goal") }
        let preview = await backend.preview(change)
        if let refusal = preview.refusal { return .failure(refusal) }
        let numbers = preview.lines.joined(separator: "; ")
        if tool == .preview {
            return RecallToolResult(
                text: "If the owner confirmed \"\(change.line)\": \(numbers). Nothing changed.",
                isError: false
            )
        }
        let why = arguments?["why"]?.string ?? ""
        feed.propose(change, why: why, preview: preview)
        return RecallToolResult(
            text: "Proposed to the owner with heed's numbers (\(numbers)). Nothing changes until they confirm; the "
                + "result arrives as your next message. End your turn now.", isError: false
        )
    }

    private func changed() { observer?() }
}
