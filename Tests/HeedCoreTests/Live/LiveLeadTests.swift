import Foundation
@testable import HeedCore
import Testing

/// The L0 spike of the ACP lead against the real adapters: `LeadSession` starts one, the lead asks a question through
/// the heed-goal MCP server (`heed goal mcp`, over a real control socket), a tap answers it, steering arrives while
/// a turn runs, and the adapter is killed and respawned. Findings go to `$HEED_LIVE_CAPTURE/lead-<adapter>.txt`.
@Suite(.enabled(if: Live.enabled, "live: HEED_LIVE=1 calls a model"), .serialized)
struct LiveLeadTests {
    @Test(.timeLimit(.minutes(10))) func claudeLeadAsksIsAnsweredSteeredAndRespawned() async throws {
        let rig = try await LeadRig.make(
            name: "claude", command: "npx -y @agentclientprotocol/claude-agent-acp", model: "haiku", mode: "default",
            environment: ["ANTHROPIC_MODEL": Live.model]
        )
        defer { rig.cleanUp() }
        var report: [String] = []
        let lead = rig.lead

        // 1. ask -> card -> tap -> continue, in one turn each.
        try await lead.start()
        let asked = await rig.poll(60) { await !lead.feed.openQuestions.isEmpty }
        report.append("1. question card appeared: \(asked) after \(rig.elapsed)s")
        #expect(asked, "the lead asked through the MCP tool")
        let question = try #require(await lead.feed.openQuestions.first)
        report.append("   card: \(question.text) \(question.options)")
        #expect(question.options.count >= 2)
        // Wait for the first turn to end (it was told to stop after asking).
        _ = await rig.poll(60) { await lead.phase == .ready }
        let tap = question.options[0]
        let before = Date()
        await lead.answer(question: question.id, with: tap)
        let continued = await rig.poll(90) { await lead.isReady(turns: 2) }
        let afterTap = await lead.feed.items
        report.append("   tap '\(tap)' -> continued: \(continued) in \(Int(Date().timeIntervalSince(before)))s")
        report.append("   feed: \(afterTap)")
        #expect(continued)
        let notes = afterTap.filter { if case let .line(text) = $0 { text.hasPrefix("note:") } else { false } }
        report.append("   notes after tap: \(notes.count)")

        // 2. steer while a turn runs: queued, then delivered as the next turn.
        let turnsBefore = await lead.turns.count
        await lead.steer(LeadRig.longTurn("one", count: 8))
        _ = await rig.poll(30) { await lead.phase == .turn }
        await lead.steer("Also, after that: call note once more with the word PINEAPPLE.")
        let queuedDelivered = await rig.poll(180) { await lead.isReady(turns: turnsBefore + 2) }
        let items = await lead.feed.items
        let pine = items.contains { item in
            if case let .line(text) = item { text.contains("PINEAPPLE") } else { false }
        }
        await report.append("2. steer queued then delivered: \(queuedDelivered), PINEAPPLE note seen: \(pine), "
            + "steered during a turn: \(lead.steeredDuringTurn)")
        await report.append("   turns: \(lead.turns.map { ($0.stop?.rawValue ?? "err", Int($0.seconds)) })")
        #expect(queuedDelivered)
        #expect(pine)

        // 2b. urgent steering cancels the turn.
        let beforeUrgent = await lead.turns.count
        let toolsBefore = await lead.updateKinds["tool", default: 0]
        await lead.steer(LeadRig.longTurn("two", count: 40))
        _ = await rig.poll(30) { await lead.phase == .turn }
        _ = await rig.poll(30) { await lead.updateKinds["tool", default: 0] >= toolsBefore + 5 }
        let cutAt = Date()
        await lead.steer("STOP. Reply with just: stopped.", urgent: true)
        let cancelled = await rig.poll(120) { await lead.isReady(turns: beforeUrgent + 2) }
        let stops = await lead.turns.suffix(2).map { $0.stop?.rawValue ?? "err" }
        let twoNotes = await lead.feed.items
            .filter { if case let .line(text) = $0 { text.hasPrefix("note: two") } else { false } }
        report.append(
            "2b. urgent steer: \(cancelled), stops \(stops), cancel to next answer \(Int(Date().timeIntervalSince(cutAt)))s, "
                + "notes written before the cut: \(twoNotes.count) of 40"
        )
        #expect(stops.first == "cancelled")

        // 3. kill and respawn: the chat recovers from the digest.
        await lead.kill()
        _ = await rig.poll(30) { await lead.respawns >= 1 }
        let recovered = await rig.poll(120) { await lead.isReady(turns: 0, respawns: 1) }
        await report.append("3. respawned: \(recovered), respawns \(lead.respawns)")
        await lead.steer("In one short sentence: which answer did the owner tap for your question?")
        let beforeAnswer = await lead.turns.count
        _ = await rig.poll(90) { await lead.isReady(turns: beforeAnswer + 1) }
        let last = await lead.feed.items.reversed().compactMap { item -> String? in
            if case let .agent(text) = item { text } else { nil }
        }.first ?? ""
        report.append("   after respawn the lead says: \(last)")
        #expect(last.localizedCaseInsensitiveContains(tap), "the digest carried the tapped answer")

        // Cost and permissions.
        let usage = await lead.usage
        await report.append("usage: \(usage) turns \(lead.turns.count) permissions asked \(lead.permissions)")
        await report.append("per-turn cost: \(lead.turns.map { $0.cost.map { String(format: "%.5f", $0) } ?? "-" })")
        await report.append("update kinds: \(lead.updateKinds)")
        await lead.stop()
        rig.keep(report)
    }

    /// The lead over real `GoalOps`: its ask is a steering row, the tap is the owner's answer, and a proposal carries
    /// heed's numbers and applies only on confirm.
    @Test(.timeLimit(.minutes(10))) func claudeLeadOverRealOpsAsksProposesAndIsConfirmed() async throws {
        let ops = try GoalOps(path: ":memory:", files: .fixture)
        let now = Date()
        let goal = try await ops.create(title: "G", statement: "x", now: now)
        var swarm = try await ops.startSwarm(goal: goal.id, settings: SwarmSettings(), now: now)
        swarm = try await ops.setLead(swarm: swarm.id, session: "lead-1", kind: .acp, now: now)
        func task(_ slug: String, _ minutes: Int, after: [String] = []) -> SwarmTask {
            SwarmTask(
                id: "\(goal.id)/\(slug)", title: slug, phase: "Build", owner: GoalItem.Owner(agent: "claude"),
                estimate: minutes, after: after.map { "\(goal.id)/\($0)" }
            )
        }
        _ = try await ops.proposePlan(swarm: swarm.id, input: SwarmPlanInput(
            tasks: [task("setup", 60), task("build", 120, after: ["setup"]), task("polish", 30)], note: nil, scope: []
        ), now: now)
        _ = try await ops.approvePlan(swarm: swarm.id, now: now)
        let backend = SwarmLeadBackend(ops: ops, goal: goal.id, swarm: swarm.id, leadSession: "lead-1")
        let rig = try await LeadRig.make(
            name: "claude-ops", command: "npx -y @agentclientprotocol/claude-agent-acp", model: "haiku",
            mode: "default",
            environment: ["ANTHROPIC_MODEL": Live.model], backend: backend,
            instructions: """
            You lead a goal. The owner reads you in heed, as a chat. Tools from the heed-goal server: plan_show, ask, \
            note, preview, propose. Do this in order. 1: call ask once with the question "Skip polish?" and the options \
            ["yes", "no"], then end your turn. 2: when the owner answers yes, call plan_show, then preview with kind \
            skip_task and the number of the task titled polish, then propose the same change with why "not needed". \
            Then end your turn. Never edit files and never run commands.
            """
        )
        defer { rig.cleanUp() }
        let lead = rig.lead
        var report: [String] = []
        try await lead.start()
        #expect(await rig.poll(60) { await !lead.feed.openQuestions.isEmpty })
        let question = try #require(await lead.feed.openQuestions.first)
        let rows = try await ops.board(of: swarm.id).questions
        #expect(rows.contains { Int($0.id) == question.id && $0.row.actor == .lead }, "the ask is a steering row")
        _ = await rig.poll(60) { await lead.isReady(turns: 1) }
        await lead.answer(question: question.id, with: "yes")
        let answers = await backend.answers()
        #expect(answers[question.id] == "yes", "the tap is the owner's answer in the steering log")
        #expect(await rig.poll(120) { await !lead.feed.pendingProposals.isEmpty })
        let proposal = try #require(await lead.feed.pendingProposals.first)
        report.append("proposal: \(proposal.change.line); heed's numbers: \(proposal.preview.lines)")
        let before = try await ops.board(of: swarm.id).tasks.count
        #expect(before == 3, "nothing changed before the owner confirmed")
        #expect(proposal.change == .skipTask("2.1") || proposal.change.line.hasPrefix("skip"))
        _ = await rig.poll(60) { await lead.isReady(turns: 2) }
        await lead.settle(proposal: proposal.id, confirm: true)
        let after = try await ops.board(of: swarm.id).tasks.map(\.title)
        report.append("plan after confirm: \(after)")
        #expect(!after.contains("polish") && after.count == 2)
        await report.append("usage \(lead.usage) spend \(lead.spend) permissions \(lead.permissions)")
        await lead.stop()
        rig.keep(report)
    }

    /// A quiet hour: twelve batched triggers (one every five minutes) on a lead whose context grows turn by turn.
    @Test(.timeLimit(.minutes(10))) func aQuietHourOnClaudeCostsLittle() async throws {
        let rig = try await LeadRig.make(
            name: "claude-hour", command: "npx -y @agentclientprotocol/claude-agent-acp", model: "haiku",
            mode: "default",
            environment: ["ANTHROPIC_MODEL": Live.model]
        )
        defer { rig.cleanUp() }
        let lead = rig.lead
        try await lead.start()
        _ = await rig.poll(60) { await lead.isReady(turns: 1) }
        let question = try #require(await lead.feed.openQuestions.first)
        await lead.answer(question: question.id, with: question.options[0])
        _ = await rig.poll(60) { await lead.isReady(turns: 2) }
        for hour in 1 ... 12 {
            let at = await lead.turns.count
            await lead.steer("""
            heed, minute \(hour * 5): state: 3 tasks running, 2 waiting, 1 done; spend $0.42 of $5; finish about 2h \
            left. A worker's note: "task 2.1 reads the config and found nothing odd". Nothing needs you. If nothing \
            changed that the owner should see, reply "quiet" and call no tool.
            """)
            _ = await rig.poll(60) { await lead.isReady(turns: at + 1) }
        }
        let turns = await lead.turns
        var report = ["12 quiet triggers after a first two turns"]
        report.append("per-turn cost: \(turns.map { $0.cost.map { String(format: "%.5f", $0) } ?? "-" })")
        report.append("per-turn seconds: \(turns.map { Int($0.seconds) })")
        let usage = await lead.usage
        await report
            .append(
                "total: \(usage) over \(turns.count) turns; tools used: \(lead.updateKinds["tool", default: 0])"
            )
        await lead.stop()
        rig.keep(report)
    }

    @Test(.timeLimit(.minutes(5))) func codexAcceptsTheMCPServer() async throws {
        let rig = try await LeadRig.make(
            name: "codex", command: "npx -y @agentclientprotocol/codex-acp", model: nil, mode: nil, environment: [:]
        )
        defer { rig.cleanUp() }
        var report: [String] = []
        do {
            try await rig.lead.start()
            await report.append("codex session/new accepted the server; phase \(rig.lead.phase)")
            _ = await rig.poll(90) { await rig.lead.hasFinishedATurn }
            await report.append("feed: \(rig.lead.feed.items) turns \(rig.lead.turns)")
        } catch {
            report.append("codex failed to start: \(error)")
        }
        await report.append("permissions: \(rig.lead.permissions)")
        await rig.lead.stop()
        rig.keep(report)
    }
}

/// A lead on a real adapter in a throwaway repo, with a real control socket the real `heed goal mcp` calls.
final class LeadRig: @unchecked Sendable {
    let lead: LeadSession
    let server: ControlServer
    let folder: URL
    let name: String
    let transports = LiveLog<RecordingTransport>()
    let started = Date()

    /// A turn that takes a while: `count` notes, one call at a time.
    static func longTurn(_ tag: String, count: Int) -> String {
        "Call note \(count) times, one call at a time, each with the text '\(tag) 1', '\(tag) 2' and so on up to "
            + "'\(tag) \(count)'. Wait for each call to return before the next. Then reply 'done'."
    }

    var elapsed: Int { Int(Date().timeIntervalSince(started)) }

    init(lead: LeadSession, server: ControlServer, folder: URL, name: String) {
        self.lead = lead
        self.server = server
        self.folder = folder
        self.name = name
    }

    static func make(
        name: String, command: String, model: String?, mode: String?, environment extra: [String: String],
        backend: (any LeadBackend)? = nil, instructions: String? = nil
    ) async throws -> LeadRig {
        let folder = try Live.scratch("lead-\(name)")
        let repo = try await Live.repo(in: folder, files: [
            "a.txt": "alpha\n", "b.txt": "bravo\n", "c.txt": "charlie\n",
        ])
        let heed = try Live.heedBinary()
        let socket = folder.appendingPathComponent("c.sock").path
        let holder = LeadHolder()
        let server = ControlServer(path: socket) { request in
            guard request.method == .lead, let words = request.arguments, words.count == 2,
                  let lead = holder.lead else { return .failure("no lead", id: request.id) }
            let result = await lead.handle(tool: words[0], arguments: JSONValue.parse(words[1]))
            return result.isError ? .failure(result.text, id: request.id)
                : ControlReply(id: request.id, memory: result.text)
        }
        try server.start()
        let adapter = try #require(ACPAgents.chosen(
            HelperSettings(agent: name, command: command), defaultAgent: name
        ))
        let executable = adapter.executable.contains("/") ? adapter.executable : try Live.which(adapter.executable)
        var base = Live.cleanEnvironment()
        for (key, value) in extra {
            base[key] = value
        }
        let environment = base
        let log = LiveLog<RecordingTransport>()
        let config = LeadSession.Config(
            directory: repo, model: model, mode: mode,
            instructions: instructions ?? """
            You lead a tiny goal in this repo (three text files). The owner reads you in heed, as a chat. You have \
            three tools from the heed-goal server: ask, note, report. First, call ask exactly once with the \
            question "Which greeting should the README use?" and options ["hello", "hi"], then end your turn without \
            saying more. When the owner's answer arrives, call note once with a line that names the answer, then \
            reply with one short sentence. Never edit files and never run commands.
            """,
            heed: heed,
            serverEnvironment: [
                HeedEnvironment.sessionID: "lead-1", HeedEnvironment.token: "tok", HeedControl.socketVariable: socket,
            ],
            transport: {
                let process = try ACPProcessTransport(
                    executable: executable, arguments: adapter.arguments, directory: repo, environment: environment
                )
                let recording = RecordingTransport(process)
                log.append(recording)
                return recording
            }
        )
        var config2 = config
        config2.backend = backend
        if backend != nil { config2.state = { await backend?.stateBlock() ?? "" } }
        let lead = LeadSession(config2)
        holder.lead = lead
        let rig = LeadRig(lead: lead, server: server, folder: folder, name: name)
        rig.captured = log
        return rig
    }

    var captured: LiveLog<RecordingTransport>?

    func poll(_ seconds: Double, _ condition: () async -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return await condition()
    }

    func keep(_ report: [String]) {
        let text = report.joined(separator: "\n")
        print("LEAD SPIKE [\(name)]\n\(text)")
        Live.keep("lead-\(name).txt", text)
        for (index, transport) in (captured?.all ?? []).enumerated() {
            Live.keep("lead-\(name)-acp\(index).jsonl", transport.log.all.joined(separator: "\n"))
        }
    }

    func cleanUp() {
        server.stop()
        try? FileManager.default.removeItem(at: folder)
    }
}

final class LeadHolder: @unchecked Sendable {
    private let lock = NSLock()
    private var current: LeadSession?
    var lead: LeadSession? {
        get { lock.withLock { current } }
        set { lock.withLock { current = newValue } }
    }
}

extension LeadSession {
    func isReady(turns: Int, respawns: Int = 0) -> Bool {
        phase == .ready && self.turns.count >= turns && self.respawns >= respawns
    }
}

extension LeadSession {
    var hasFinishedATurn: Bool { phase == .ready || !turns.isEmpty }
}
