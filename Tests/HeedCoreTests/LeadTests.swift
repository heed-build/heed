import Foundation
@testable import HeedCore
import Testing

// MARK: Pure parts

struct LeadFeedTests {
    @Test func aQuestionCardTakesOneAnswerAndTheDigestKeepsDecisions() {
        var feed = LeadFeed()
        feed.agent("Hel")
        feed.agent("lo")
        feed.ask(row: 7, "Which?", options: ["a", "b"])
        feed.ask(row: 7, "Which?", options: ["a", "b"])
        #expect(feed.items == [.agent("Hello"), .question(LeadQuestion(id: 7, text: "Which?", options: ["a", "b"]))])
        let first = feed.answer(7, with: "a")
        let second = feed.answer(7, with: "b")
        #expect(first)
        #expect(!second, "a card is answered once")
        for index in 0 ..< 30 {
            feed.line("n\(index)")
        }
        #expect(feed.digest(last: 3).contains("the owner answered \"a\""), "decisions outlive the window")
    }

    @Test func anAnswerGivenElsewhereReachesTheCardOnceAndEventLinesShowOnce() {
        var feed = LeadFeed()
        feed.ask(row: 3, "Q?", options: ["x"])
        let told = feed.reconcile(answers: [3: "x", 9: "y"])
        #expect(told.map(\.id) == [3])
        let again = feed.reconcile(answers: [3: "x"])
        #expect(again.isEmpty, "the lead hears of an answer once")
        feed.events([(row: 5, text: "worker started"), (row: 6, text: "PR opened")])
        feed.events([(row: 5, text: "worker started"), (row: 7, text: "merged")])
        let lines = feed.items.compactMap { if case let .line(text) = $0 { text } else { nil } }
        #expect(lines == ["worker started", "PR opened", "merged"])
    }

    @Test func readsCollapseIntoOneQuietLine() {
        var feed = LeadFeed()
        feed.read()
        feed.read()
        feed.read()
        #expect(feed.items == [.line("read 3 files")])
        feed.agent("done")
        feed.read()
        #expect(feed.items.last == .line("read 1 file"))
    }

    @Test func aReportThatChangesNothingIsDropped() {
        var feed = LeadFeed()
        let one = LeadPulse(done: 1, total: 4, barsMet: 0, barsTotal: 2, finishHours: 3, spend: 1)
        let firstShown = feed.report(since: "s", next: "n", pulse: one)
        let sameShown = feed.report(since: "again", next: "again", pulse: one)
        #expect(firstShown, "the first report says where things stand")
        #expect(!sameShown)
        var tiny = one
        tiny.spend += 0.02
        tiny.finishHours = 3.05
        let noiseShown = feed.report(since: "again", next: "again", pulse: tiny)
        #expect(!noiseShown, "noise is not a change")
        var moved = one
        moved.done = 2
        let movedShown = feed.report(since: "x", next: "y", pulse: moved)
        #expect(movedShown)
        guard case let .status(_, _, deltas)? = feed.items.last else {
            Issue.record("no status card")
            return
        }
        #expect(deltas == ["parts 1 to 2 of 4"])
        #expect(feed.items.count == 2)
    }

    @Test func theFeedSurvivesARoundTrip() throws {
        var feed = LeadFeed()
        feed.user("hi")
        feed.ask(row: 1, "Q?", options: ["a"])
        feed.propose(.skipTask("2.1"), why: "w", preview: ImpactPreview(
            refusal: nil, hoursBefore: 2, hoursAfter: 1, spendDelta: -0.5, asksYou: []
        ))
        feed.events([(row: 4, text: "e")])
        feed.report(since: "s", next: "n", pulse: LeadPulse(done: 0, total: 1))
        let data = try JSONEncoder().encode(feed)
        let back = try JSONDecoder().decode(LeadFeed.self, from: data)
        #expect(back == feed)
        #expect(back.eventHigh == 4)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lead-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        LeadFeedStore(url: url).save(feed)
        #expect(LeadFeedStore(url: url).load() == feed)
    }

    @Test func aProposalIsSettledOnce() {
        var feed = LeadFeed()
        let id = feed.propose(.pause, why: "w", preview: ImpactPreview(
            refusal: nil, hoursBefore: 0, hoursAfter: 0, spendDelta: nil, asksYou: []
        ))
        #expect(feed.pendingProposals.map(\.id) == [id])
        let first = feed.settle(id, .confirmed)
        let again = feed.settle(id, .dismissed)
        #expect(first)
        #expect(!again)
        #expect(feed.proposal(id)?.state == .confirmed)
        #expect(feed.digest().contains("proposal \"pause the goal\": the owner confirmed"))
    }
}

struct LeadImpactTests {
    private func task(_ id: String, _ minutes: Int, after: [String] = [], agent: String = "claude") -> SwarmTask {
        SwarmTask(
            id: "g/\(id)", title: id, phase: "build", owner: GoalItem.Owner(agent: agent), estimate: minutes,
            after: after.map { "g/\($0)" }
        )
    }

    private var plan: [SwarmTask] {
        [task("a", 60), task("b", 120, after: ["a"]), task("c", 60), task("d", 180, after: ["b", "c"])]
    }

    @Test func addingATaskOnTheChainMovesTheFinishByItsHours() throws {
        let tasks = plan
        let preview = LeadImpact.preview(
            .addTask(title: "extra", minutes: 120, after: ["g/d"]), tasks: tasks, done: ["g/a"], started: ["g/a"],
            autonomy: .planChanges, dollarsPerHour: 2
        )
        #expect(preview.refusal == nil)
        #expect(
            abs(preview.hoursDelta - 2.15) < 0.01,
            "two hours and the handoff before it starts: \(preview.hoursDelta)"
        )
        let delta = try #require(preview.spendDelta)
        #expect(abs(delta - 4) < 0.01, "2 h at $2 an hour")
        #expect(preview.asksYou == ["approve the plan change"])
        #expect(preview.lines.contains { $0.hasPrefix("finish +") })
    }

    @Test func aTaskThatHasStartedIsNeverTouched() {
        let preview = LeadImpact.preview(
            .skipTask("g/b"), tasks: plan, done: [], started: ["g/b"], autonomy: .toTheEnd, dollarsPerHour: nil
        )
        #expect(preview.refusal?.contains("has started") == true)
        let resize = LeadImpact.preview(
            .resizeTask("g/b", minutes: 30), tasks: plan, done: [], started: ["g/b"], autonomy: .toTheEnd,
            dollarsPerHour: nil
        )
        #expect(resize.refusal != nil)
    }

    @Test func skippingOffTheChainMovesNothingAndRunToTheEndAsksNothing() {
        let preview = LeadImpact.preview(
            .skipTask("g/c"), tasks: plan, done: [], started: [], autonomy: .toTheEnd, dollarsPerHour: nil
        )
        #expect(preview.refusal == nil)
        #expect(preview.asksYou.isEmpty)
        #expect(preview.spendDelta == nil, "no rate yet: no number rather than a guess")
        #expect(preview.hoursDelta <= 0)
        #expect(preview.lines.last == "asks you nothing")
    }

    @Test func resizingTheChainChangesTheFinishBothWays() {
        let shorter = LeadImpact.preview(
            .resizeTask("g/b", minutes: 60), tasks: plan, done: [], started: [], autonomy: .planChanges,
            dollarsPerHour: nil
        )
        #expect(abs(shorter.hoursDelta + 1) < 0.01)
        #expect(shorter.lines.first?.hasPrefix("finish -") == true)
    }

    @Test func aChangeAppliesAsAPlanThatTheOpsTake() throws {
        let added = try #require(LeadImpact.apply(.addTask(title: "Add Docs!", minutes: 30, after: []), to: plan))
        #expect(added.kind == .add)
        #expect(added.tasks.count == 5 && added.tasks.last?.id == "g/add-docs")
        let skipped = try #require(LeadImpact.apply(.skipTask("g/b"), to: plan))
        #expect(skipped.kind == .drop)
        #expect(!skipped.tasks.contains { $0.id == "g/b" })
        #expect(skipped.tasks.first { $0.id == "g/d" }?.after == ["g/c"], "what waited for it no longer does")
        #expect(LeadImpact.apply(.pause, to: plan) == nil)
    }

    @Test func changesParseFromArguments() {
        #expect(LeadChange.parse(["kind": "pause"]) == .success(.pause))
        #expect(LeadChange.parse(["kind": "skip_task", "task": "2.1"]) == .success(.skipTask("2.1")))
        #expect(LeadChange.parse(["kind": "add_task", "title": "t", "minutes": 30, "after": ["1.1"]])
            == .success(.addTask(title: "t", minutes: 30, after: ["1.1"])))
        for bad: JSONValue in [["kind": "add_task", "title": "t"], ["kind": "skip_task"], ["kind": "nuke"], [:]] {
            if case .success = LeadChange.parse(bad) { Issue.record("accepted \(bad)") }
        }
    }
}

struct LeadMiscTests {
    @Test func pulseDeltasNameWhatMoved() {
        let old = LeadPulse(done: 1, total: 4, barsMet: 1, barsTotal: 3, finishHours: 3, spend: 1)
        #expect(LeadPulse.deltas(from: old, to: old).isEmpty)
        let new = LeadPulse(done: 2, total: 4, barsMet: 2, barsTotal: 3, finishHours: 2, spend: 1.5)
        #expect(LeadPulse.deltas(from: old, to: new).count == 4)
    }

    @Test func theLeadIsTheAskedAgentWhenItHasAnACPWayAndIsInstalled() {
        let all: Set<String> = ["claude", "codex", "gemini"]
        #expect(LeadChoice.pick(agent: "claude", installed: all) == .init(
            adapter: ACPAgents.adapter(for: "claude")!, note: nil
        ))
        #expect(LeadChoice.pick(agent: "codex", installed: all)?.adapter.agent == "codex", "codex may lead")
        #expect(LeadChoice.pick(agent: "codex", installed: all)?.note == nil)
        #expect(LeadChoice.verified == ["claude"])
    }

    @Test func anAgentWithNoACPWayOrNoAdapterFallsToTheFirstThatHasOneClaudeFirst() {
        let all: Set<String> = ["gemini", "codex", "claude"]
        let cursor = LeadChoice.pick(agent: "cursor", installed: all)
        #expect(cursor?.adapter.agent == "claude")
        #expect(cursor?.note == "cursor has no chat lead, so claude leads")
        let noCodex = LeadChoice.pick(agent: "codex", installed: ["gemini", "claude"])
        #expect(noCodex?.adapter.agent == "claude")
        #expect(noCodex?.note == "codex-acp is not installed, so claude leads")
        let noClaude = LeadChoice.pick(agent: "claude", installed: ["gemini", "codex"])
        #expect(noClaude?.adapter.agent == "codex", "the order of the known agents, claude first")
        #expect(LeadChoice.pick(agent: "claude", installed: []) == nil)
        #expect(LeadChoice.pick(agent: "cursor", installed: []) == nil)
    }

    @Test func aGoalLedFromATerminalIsTheLegacyState() throws {
        #expect(LeadChoice.ranInATerminal(nil))
        #expect(LeadChoice.ranInATerminal(.terminal))
        #expect(!LeadChoice.ranInATerminal(.acp))
        // A swarm stored before the chat has no leadKind at all.
        let swarm = GoalSwarm(
            id: "g/swarm-1", goal: "g", number: 1, status: .running, settings: SwarmSettings(repos: ["a/b"]),
            plan: 1, startedAt: Date()
        )
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(swarm)) as? [String: Any])
        json["leadKind"] = nil
        let old = try JSONDecoder().decode(GoalSwarm.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(LeadChoice.ranInATerminal(old.leadKind))
    }

    @Test func thereIsNoLeadChatSettingAndAnOldKeyIsIgnoredQuietly() {
        let (decoded, problems) = ConfigLoader.decode("[goals]\nlead_chat = false\nlead_cap = 3.0\n")
        #expect(problems.isEmpty, "an old lead_chat key breaks nothing")
        #expect(decoded?.goals.lead.cap == 3)
        let reference = ConfigLoader.defaultSource
        #expect(!reference.contains("lead_chat"))
        #expect(!SettingsCatalog.entries.contains { $0.id.contains("lead_chat") })
        #expect(!Commands.all.contains { $0.name == "lead.terminal" || $0.name == "lead.open" })
    }

    @Test func theHigherTierIsOfferedOnlyForAComplexGoal() {
        let settings = LeadSettings()
        #expect(LeadChoice.model(settings, complexity: TaskCountComplexity(tasks: 3), higher: true) == "sonnet")
        #expect(LeadChoice.model(settings, complexity: TaskCountComplexity(tasks: 9), higher: false) == "sonnet")
        #expect(LeadChoice.model(settings, complexity: TaskCountComplexity(tasks: 9), higher: true) == "opus")
    }

    @Test func eventLinesComeFromTheLogAndNeverRepeat() {
        let now = Date()
        func row(_ id: Int64, _ kind: SwarmSteer.Kind, _ text: String) -> SwarmSteer {
            var steer = SwarmSteer(swarm: "s", goal: "g", at: now, actor: .heed, kind: kind, text: text)
            steer.id = id
            return steer
        }
        let rows = [
            row(1, .work, "worker started on 1.1"), row(2, .question, "a question"), row(3, .note, "a note"),
            row(4, .land, "PR #4 merged"), row(5, .pause, "paused"),
        ]
        #expect(LeadEvents.lines(rows, after: nil).map(\.text) == ["worker started on 1.1", "PR #4 merged", "paused"])
        #expect(LeadEvents.lines(rows, after: 4).map(\.row) == [5])
    }

    @Test func workersNotesAndQuestionsForTheLeadReachItButItsOwnRowsNeverDo() {
        let now = Date()
        func row(
            _ id: Int64,
            _ kind: SwarmSteer.Kind,
            _ actor: SwarmSteer.Actor,
            _ text: String,
            from: String? = nil,
            to: String? = nil
        )
            -> SwarmSteer
        {
            var steer = SwarmSteer(
                swarm: "s",
                goal: "g",
                at: now,
                actor: actor,
                kind: kind,
                text: text,
                from: from,
                to: to
            )
            steer.id = id
            if kind == .question { steer.state = .pending }
            return steer
        }
        let rows = [
            row(1, .note, .agent, "found a snag", from: "task:g/a"),
            row(2, .note, .lead, "my own note"),
            row(3, .question, .agent, "scope?", from: "task:g/a", to: "lead"),
            row(4, .question, .agent, "for the owner", from: "task:g/a", to: "you"),
            row(5, .limit, .heed, "budget reached"),
            row(6, .work, .heed, "worker started"),
        ]
        let found = LeadEvents.triggers(rows, after: nil, numbers: ["g/a": "1.1"])
        #expect(found.map(\.row) == [1, 3, 5])
        #expect(found[0].trigger == .workerNote(from: "task 1.1", text: "found a snag"))
        #expect(found[1].trigger.line.contains("question #3"))
        #expect(LeadEvents.triggers(rows, after: 3, numbers: [:]).map(\.row) == [5])
    }

    @Test func theSwarmServerOffersEveryToolAndRoutesACall() throws {
        let calls = LiveLog<String>()
        let server = SwarmMCPServer { tool, input in
            calls.append("\(tool) \(input?["question"]?.string ?? "")")
            return RecallToolResult(text: "asked", isError: false)
        }
        let list = try #require(server.handle(#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#))
        let names = JSONValue.parse(list)?["result"]?["tools"]?.array?.compactMap { $0["name"]?.string }
        #expect(names == [
            "plan_show",
            "ask",
            "answer",
            "note",
            "send",
            "brief",
            "report",
            "preview",
            "propose",
            "summary",
        ])
        let call = try #require(server.handle(
            #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"ask","arguments":{"question":"Q?"}}}"#
        ))
        #expect(JSONValue.parse(call)?["result"]?["content"]?.array?.first?["text"]?.string == "asked")
        #expect(calls.all == ["ask Q?"])
        let unknown = try #require(server
            .handle(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"rm"}}"#))
        #expect(JSONValue.parse(unknown)?["error"]?["code"]?.int == -32602)
        #expect(server.handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
    }

    @Test func aLeadSessionIsLockedToReadToolsAndNamesTheServer() {
        let params = ACP.leadSessionParams(cwd: "/r", mcpServers: [["name": "heed-goal"]], serverName: "heed-goal")
        #expect(params["mcpServers"]?.array?.count == 1)
        let settings = params["_meta"]?["claudeCode"]?["options"]?["settings"]
        #expect(settings?["permissions"]?["allow"]?.array?.compactMap(\.string).contains("mcp__heed-goal") == true)
        #expect(settings?["permissions"]?["deny"]?.array?.compactMap(\.string).contains("Bash") == true)
        #expect(params["_meta"]?["claudeCode"]?["options"]?["settingSources"]?.array?.isEmpty == true)
    }
}

// MARK: The session, against a fake adapter

/// An adapter that answers `initialize`, `session/new` and `set_*`, and runs a turn when told to: `prompt` replies come
/// from `finish`, so a test decides when a turn ends.
private final class FakeLeadAgent: ACPTransport, @unchecked Sendable {
    let lines: AsyncStream<String>
    private let sink: AsyncStream<String>.Continuation
    private let lock = NSLock()
    private var messages: [JSONValue] = []
    private var open: [JSONValue] = []
    /// What the adapter does the moment a prompt arrives (updates it streams); the turn then waits for `finish`.
    var onPrompt: @Sendable (String) -> [String] = { _ in [] }
    /// Replies to prompts at once, with end_turn.
    var autoFinish = true

    init() { (lines, sink) = AsyncStream<String>.makeStream() }

    var sent: [JSONValue] { lock.withLock { messages } }
    var prompts: [String] {
        sent.filter { $0["method"]?.string == "session/prompt" }
            .compactMap { $0["params"]?["prompt"]?.array?.first?["text"]?.string }
    }

    var cancels: Int { sent.count { $0["method"]?.string == "session/cancel" } }

    func send(_ line: String) async throws {
        let message = try #require(JSONValue.parse(line))
        lock.withLock { messages.append(message) }
        func reply(_ result: JSONValue) -> String {
            JSONValue.object(["jsonrpc": "2.0", "id": message["id"] ?? .null, "result": result]).text
        }
        switch message["method"]?.string {
        case "initialize": sink.yield(reply(["protocolVersion": 1]))
        case "session/new": sink.yield(reply(["sessionId": "s1"]))
        case "session/set_mode", "session/set_config_option": sink.yield(reply([:]))
        case "session/prompt":
            let text = message["params"]?["prompt"]?.array?.first?["text"]?.string ?? ""
            for line in onPrompt(text) {
                sink.yield(line)
            }
            if autoFinish {
                sink.yield(reply(["stopReason": "end_turn"]))
            } else {
                lock.withLock { open.append(message) }
            }
        case "session/cancel":
            if let prompt = lock.withLock({ open.popLast() }) {
                sink.yield(JSONValue.object([
                    "jsonrpc": "2.0",
                    "id": prompt["id"] ?? .null,
                    "result": ["stopReason": "cancelled"],
                ]).text)
            }
        default: break
        }
    }

    func finish() {
        guard let prompt = lock.withLock({ open.popLast() }) else { return }
        sink.yield(JSONValue.object([
            "jsonrpc": "2.0",
            "id": prompt["id"] ?? .null,
            "result": ["stopReason": "end_turn"],
        ]).text)
    }

    func update(_ body: String) -> String {
        #"{"jsonrpc":"2.0","method":"session/update","params":{"sessionId":"s1","update":"# + body + "}}"
    }

    func say(_ text: String) -> String {
        update(#"{"sessionUpdate":"agent_message_chunk","content":{"type":"text","text":"\#(text)"}}"#)
    }

    func tool(_ title: String, kind: String = "other") -> String {
        update(
            #"{"sessionUpdate":"tool_call","toolCallId":"t\#(UUID().uuidString.prefix(4))","title":"\#(title)","kind":"\#(kind)"}"#
        )
    }

    func usage(cost: Double) -> String {
        update(#"{"sessionUpdate":"usage_update","used":100,"size":1000,"cost":{"amount":\#(cost),"currency":"USD"}}"#)
    }

    func closeIt() { sink.finish() }
    func closedReason() async -> String? { "exit status 9" }
    func close() async { sink.finish() }
}

private final class FakeBackend: LeadBackend, @unchecked Sendable {
    let lock = NSLock()
    var answered: [(Int, String)] = []
    var applied: [LeadChange] = []
    var asked = 0
    var pulseValue: LeadPulse? = LeadPulse(done: 0, total: 3)
    var refuse: String?

    func call(_ tool: LeadTool, _: JSONValue?) async -> LeadBackendReply {
        if tool == .ask {
            lock.withLock { asked += 1 }
            return LeadBackendReply("asked", question: 40 + asked)
        }
        return LeadBackendReply("ok: \(tool.rawValue)")
    }

    func pulse() async -> LeadPulse? { lock.withLock { pulseValue } }
    func preview(_: LeadChange) async -> ImpactPreview {
        ImpactPreview(
            refusal: refuse,
            hoursBefore: 4,
            hoursAfter: 5,
            spendDelta: 1.5,
            asksYou: ["approve the plan change"]
        )
    }

    func apply(_ change: LeadChange) async -> String? {
        lock.withLock { applied.append(change) }
        return refuse
    }

    func answer(question: Int, with text: String) async -> String? {
        lock.withLock { answered.append((question, text)) }
        return nil
    }

    func answers() async -> [Int: String] { [:] }
    func events(after _: Int64) async -> [(row: Int64, text: String)] { [] }
    func newestRow() async -> Int64 { 0 }
    func triggers(after _: Int64) async -> [(row: Int64, trigger: LeadTrigger)] { [] }
    func stateBlock() async -> String { "state" }
}

private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var now = Date(timeIntervalSince1970: 1_000_000)
    var date: Date { lock.withLock { now } }
    func advance(_ seconds: TimeInterval) { lock.withLock { now = now.addingTimeInterval(seconds) } }
}

private func eventually(_ condition: () async -> Bool, line _: UInt = #line) async -> Bool {
    for _ in 0 ..< 2000 {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return false
}

struct LeadSessionTests {
    private func make(
        _ agents: [FakeLeadAgent], backend: FakeBackend? = FakeBackend(), clock: Clock = Clock(),
        cap: Double? = nil, state: Bool = true
    ) -> LeadSession {
        let next = LiveLog<Int>()
        var config = LeadSession.Config(
            directory: "/tmp", model: "sonnet", mode: "default", instructions: "You lead.", heed: "/bin/heed",
            serverEnvironment: ["HEED_SESSION_ID": "lead-1"],
            transport: {
                next.append(0)
                return agents[min(next.all.count - 1, agents.count - 1)]
            }
        )
        config.backend = backend
        if state { config.state = { "2 running, 1 waiting" } }
        config.triggerWindow = .seconds(3600)
        config.cap = cap
        config.clock = { clock.date }
        return LeadSession(config)
    }

    @Test func theFirstPromptCarriesHeedsStateAndTheSessionIsLeadShaped() async throws {
        let agent = FakeLeadAgent()
        agent.onPrompt = { [agent] _ in [agent.say("Hello.")] }
        let lead = make([agent])
        try await lead.start()
        #expect(await eventually { await lead.phase == .ready })
        #expect(agent.prompts.first?.hasPrefix("[heed state]\n2 running, 1 waiting\n[/heed state]") == true)
        let new = try #require(agent.sent.first { $0["method"]?.string == "session/new" })
        #expect(new["params"]?["mcpServers"]?.array?.first?["name"]?.string == "heed-goal")
        #expect(new["params"]?["mcpServers"]?.array?.first?["args"]?.array?.compactMap(\.string) == ["goal", "mcp"])
        #expect(await lead.feed.items == [.agent("Hello.")])
    }

    @Test func anAskBecomesACardATapIsRecordedAndTheLeadIsToldInTheNextTurn() async throws {
        let agent = FakeLeadAgent()
        let backend = FakeBackend()
        let lead = make([agent], backend: backend)
        try await lead.start()
        #expect(await eventually { await lead.phase == .ready })
        let result = await lead.handle(tool: "ask", arguments: ["question": "Which?", "options": ["a", "b"]])
        #expect(!result.isError)
        #expect(await lead.feed.openQuestions.map(\.id) == [41])
        await lead.answer(question: 41, with: "b")
        #expect(await eventually { agent.prompts.count == 2 })
        #expect(agent.prompts[1].contains("answered your question #41 (\"Which?\"): b"))
        #expect(backend.answered.map(\.1) == ["b"], "the tap is recorded as the owner's answer")
        await lead.answer(question: 41, with: "a")
        #expect(agent.prompts.count == 2, "a card is answered once")
    }

    @Test func typingWhileATurnRunsIsQueuedAndStopCancelsFirst() async throws {
        let agent = FakeLeadAgent()
        agent.autoFinish = false
        let lead = make([agent], state: false)
        try await lead.start()
        #expect(await eventually { await lead.phase == .turn })
        #expect(await eventually { agent.prompts.count == 1 })
        await lead.steer("and also this")
        #expect(agent.prompts.count == 1, "queued, not sent into a running turn")
        #expect(agent.cancels == 0)
        agent.finish()
        #expect(await eventually { agent.prompts.count == 2 })
        #expect(agent.prompts[1] == "and also this")
        await lead.steer("stop", urgent: true)
        #expect(await eventually { agent.cancels == 1 })
        #expect(await eventually { agent.prompts.count == 3 })
        #expect(await lead.turns.map(\.stop).contains(.cancelled))
    }

    @Test func triggersAreBatchedIntoOnePromptAndNeverSentIntoARunningTurn() async throws {
        let agent = FakeLeadAgent()
        let lead = make([agent], state: false)
        try await lead.start()
        #expect(await eventually { await lead.phase == .ready })
        await lead.trigger(.workerNote(from: "task 1.1", text: "found a snag"))
        await lead.trigger(.taskFinished(task: "1.2", onLongestChain: true))
        await lead.trigger(.finishMoved("the finish moved 1 h later"))
        #expect(agent.prompts.count == 1, "nothing is sent before the window ends")
        await lead.flushTriggers()
        #expect(await eventually { agent.prompts.count == 2 })
        let batch = agent.prompts[1]
        #expect(batch.contains("task 1.1 noted: found a snag") && batch.contains("task 1.2 finished")
            && batch.contains("longest chain") && batch.contains("1 h later"))
        await lead.flushTriggers()
        #expect(agent.prompts.count == 2, "an empty batch sends nothing")
    }

    @Test func aReportThatChangesNothingIsDroppedAndToolSearchIsQuiet() async throws {
        let agent = FakeLeadAgent()
        agent.onPrompt = { [agent] _ in
            [
                agent.tool("ToolSearch"),
                agent.tool("Read a.txt", kind: "read"),
                agent.tool("Read b.txt", kind: "read"),
                agent.tool("heed-goal: report"),
            ]
        }
        let backend = FakeBackend()
        let lead = make([agent], backend: backend)
        try await lead.start()
        #expect(await eventually { await lead.phase == .ready })
        #expect(await lead.feed.items == [.line("read 2 files")])
        let first = await lead.handle(tool: "report", arguments: ["since": "s", "next": "n"])
        #expect(first.text == "reported")
        let second = await lead.handle(tool: "report", arguments: ["since": "s2", "next": "n2"])
        #expect(second.text.hasPrefix("nothing changed"))
        #expect(await lead.feed.items.count { if case .status = $0 { true } else { false } } == 1)
    }

    @Test func aProposalCarriesHeedsNumbersAndConfirmApplies() async throws {
        let agent = FakeLeadAgent()
        let backend = FakeBackend()
        let lead = make([agent], backend: backend)
        try await lead.start()
        #expect(await eventually { await lead.phase == .ready })
        let preview = await lead.handle(tool: "preview", arguments: ["kind": "skip_task", "task": "2.1"])
        #expect(preview.text.contains("finish +1h") || preview.text.contains("finish +"))
        #expect(await lead.feed.pendingProposals.isEmpty, "preview shows nothing to the owner")
        let proposed = await lead.handle(
            tool: "propose",
            arguments: ["kind": "skip_task", "task": "2.1", "why": "not needed"]
        )
        #expect(!proposed.isError)
        let id = try #require(await lead.feed.pendingProposals.first?.id)
        #expect(backend.applied.isEmpty, "nothing changes until the owner confirms")
        await lead.settle(proposal: id, confirm: true)
        #expect(backend.applied == [.skipTask("2.1")])
        #expect(await lead.feed.proposal(id)?.state == .confirmed)
        #expect(await eventually { agent.prompts.last?.contains("confirmed your proposal") == true })
    }

    @Test func aRefusedProposalNeverReachesTheOwnerAndADismissedOneIsNotApplied() async throws {
        let agent = FakeLeadAgent()
        let backend = FakeBackend()
        let lead = make([agent], backend: backend)
        try await lead.start()
        #expect(await eventually { await lead.phase == .ready })
        backend.refuse = "task 2.1 has started"
        let refused = await lead.handle(tool: "propose", arguments: ["kind": "skip_task", "task": "2.1", "why": "w"])
        #expect(refused.isError)
        #expect(await lead.feed.pendingProposals.isEmpty)
        backend.refuse = nil
        _ = await lead.handle(tool: "propose", arguments: ["kind": "pause", "why": "w"])
        let id = try #require(await lead.feed.pendingProposals.first?.id)
        await lead.settle(proposal: id, confirm: false)
        #expect(backend.applied.isEmpty)
        #expect(await lead.feed.proposal(id)?.state == .dismissed)
    }

    @Test func aDeadAdapterIsRespawnedFromTheDigestAndAThirdDeathInTenMinutesLosesTheLead() async throws {
        let agents = [FakeLeadAgent(), FakeLeadAgent(), FakeLeadAgent(), FakeLeadAgent()]
        let clock = Clock()
        let lead = make(agents, clock: clock)
        try await lead.start()
        #expect(await eventually { await lead.phase == .ready })
        _ = await lead.handle(tool: "ask", arguments: ["question": "Which?", "options": ["a"]])
        await lead.answer(question: 41, with: "a")
        #expect(await eventually { agents[0].prompts.count == 2 })
        agents[0].closeIt()
        #expect(await eventually { agents[1].prompts.count == 1 })
        #expect(agents[1].prompts[0].contains("the owner answered \"a\""), "the digest carries the decision")
        clock.advance(60)
        agents[1].closeIt()
        #expect(await eventually { agents[2].prompts.count == 1 })
        clock.advance(60)
        agents[2].closeIt()
        #expect(await eventually { if case .lost = await lead.phase { true } else { false } })
        #expect(agents[3].prompts.isEmpty, "no third respawn inside the window")
        #expect(await lead.respawns == 2)
    }

    @Test func respawnsOutsideTheWindowDoNotCountTowardLosingTheLead() async throws {
        let agents = (0 ..< 5).map { _ in FakeLeadAgent() }
        let clock = Clock()
        let lead = make(agents, clock: clock)
        try await lead.start()
        for index in 0 ..< 3 {
            #expect(await eventually { await lead.phase == .ready })
            clock.advance(700)
            agents[index].closeIt()
            #expect(await eventually { agents[index + 1].prompts.count == 1 })
        }
        #expect(await lead.respawns == 3)
        if case .lost = await lead.phase { Issue.record("lost although the deaths were ten minutes apart") }
    }

    @Test func theLeadsSpendIsCountedAcrossSessionsAndACapHoldsItsNextTurn() async throws {
        let agents = [FakeLeadAgent(), FakeLeadAgent()]
        agents[0].onPrompt = { [a = agents[0]] _ in [a.usage(cost: 0.6)] }
        agents[1].onPrompt = { [a = agents[1]] _ in [a.usage(cost: 0.3)] }
        let lead = make(agents, cap: 1.0)
        try await lead.start()
        #expect(await eventually { await lead.phase == .ready })
        agents[0].closeIt()
        #expect(await eventually { agents[1].prompts.count == 1 })
        #expect(await eventually { await lead.phase == .ready })
        #expect(await abs(lead.spend - 0.9) < 0.0001, "0.6 of the first session and 0.3 of the second")
        agents[1].onPrompt = { [a = agents[1]] _ in [a.usage(cost: 0.5)] }
        await lead.steer("more")
        #expect(await eventually { await lead.phase == .ready })
        await lead.steer("and more")
        #expect(await eventually { await lead.phase == .capped })
        #expect(agents[1].prompts.count == 2, "capped: the third prompt is held")
        await lead.raiseCap(to: 5)
        #expect(await eventually { agents[1].prompts.count == 3 })
    }

    @Test func aRestoredFeedTellsTheLeadWhereItLeftOff() async throws {
        var feed = LeadFeed()
        feed.ask(row: 5, "Which?", options: ["a"])
        feed.answer(5, with: "a")
        let agent = FakeLeadAgent()
        var config = LeadSession.Config(
            directory: "/tmp", model: nil, mode: nil, instructions: "You lead.", heed: "h", serverEnvironment: [:],
            transport: { agent }
        )
        config.backend = FakeBackend()
        let lead = LeadSession(config, feed: feed)
        try await lead.start()
        #expect(await eventually { agent.prompts.count == 1 })
        #expect(agent.prompts[0].contains("heed restarted") && agent.prompts[0].contains("the owner answered \"a\""))
    }

    @Test func aFailingAdapterThrowsFromStartSoTheCallerCanFallBack() async {
        struct Boom: Error {}
        let config = LeadSession.Config(
            directory: "/tmp", model: nil, mode: nil, instructions: "x", heed: "h", serverEnvironment: [:],
            transport: { throw Boom() }
        )
        let lead = LeadSession(config)
        await #expect(throws: Boom.self) { try await lead.start() }
        if case .lost = await lead.phase {} else { Issue.record("not lost") }
    }
}
