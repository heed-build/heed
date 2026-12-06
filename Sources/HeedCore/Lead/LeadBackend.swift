import Foundation

/// What a lead's tool call came to: text for the lead, and the steering row a question became.
public struct LeadBackendReply: Equatable, Sendable {
    public var text: String
    public var isError: Bool
    public var question: Int?

    public init(_ text: String, isError: Bool = false, question: Int? = nil) {
        self.text = text
        self.isError = isError
        self.question = question
    }
}

/// How the lead reaches heed's state: the steering log, the plan and the swarm's numbers. The app's is
/// `SwarmLeadBackend` over `GoalOps`; tests give a fake. Nothing here lets the lead act as the owner: it can ask,
/// note, brief, message, report and propose; confirming a proposal, answering and approving are the owner's.
public protocol LeadBackend: Sendable {
    /// `plan_show`, `ask`, `note`, `send`, `brief`, `summary`: the existing ops, as the lead.
    func call(_ tool: LeadTool, _ arguments: JSONValue?) async -> LeadBackendReply
    /// The counts a status card shows, now.
    func pulse() async -> LeadPulse?
    func preview(_ change: LeadChange) async -> ImpactPreview
    /// The owner confirmed `change`: apply it through the plan ops. Returns why not, when it could not.
    func apply(_ change: LeadChange) async -> String?
    /// The owner's tap on a card: the answer, as the owner's (never the lead's).
    func answer(question: Int, with text: String) async -> String?
    /// Answers given so far by question row, and event lines for rows after `high`.
    func answers() async -> [Int: String]
    func events(after high: Int64) async -> [(row: Int64, text: String)]
    /// What heed tells the lead about steering rows after `high`.
    func triggers(after high: Int64) async -> [(row: Int64, trigger: LeadTrigger)]
    /// heed's state, for the start of every prompt.
    func stateBlock() async -> String
    /// The highest steering row now.
    func newestRow() async -> Int64
}

/// The lead's backend over a swarm's `GoalOps`. The lead is the swarm's `lead` session, so `SwarmControl` treats its
/// calls as the lead's (`SwarmAuthority` holds unchanged); the app supplies what only it knows (which tasks are
/// done, the bars, the lead's own spend).
public struct SwarmLeadBackend: LeadBackend {
    public struct Facts: Sendable {
        public var done: Set<String>
        public var barsMet: Int
        public var barsTotal: Int
        /// What the lead itself has cost.
        public var leadSpend: Double

        public init(done: Set<String> = [], barsMet: Int = 0, barsTotal: Int = 0, leadSpend: Double = 0) {
            self.done = done
            self.barsMet = barsMet
            self.barsTotal = barsTotal
            self.leadSpend = leadSpend
        }
    }

    let ops: GoalOps
    let goal: String
    let swarm: String
    let leadSession: String
    let facts: @Sendable () async -> Facts
    let now: @Sendable () -> Date

    public init(
        ops: GoalOps, goal: String, swarm: String, leadSession: String,
        facts: @escaping @Sendable () async -> Facts = { Facts() }, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.ops = ops
        self.goal = goal
        self.swarm = swarm
        self.leadSession = leadSession
        self.facts = facts
        self.now = now
    }

    public func call(_ tool: LeadTool, _ arguments: JSONValue?) async -> LeadBackendReply {
        func text(_ key: String) -> String? { arguments?[key]?.string?.trimmingCharacters(in: .whitespacesAndNewlines) }
        var command: GoalCommand
        switch tool {
        case .planShow:
            command = GoalCommand(.planShow, goal: goal)
        case .ask:
            guard let question = text("question"), !question.isEmpty else { return .init(
                "ask needs a question",
                isError: true
            ) }
            let options = arguments?["options"]?.array?.compactMap(\.string) ?? []
            guard !options.isEmpty else { return .init("ask needs options the owner can tap", isError: true) }
            command = GoalCommand(.ask, goal: goal, text: question, options: options, to: text("to"))
        case .answer:
            guard let question = arguments?["question"]?.int, let body = text("text"), !body.isEmpty else {
                return .init("answer needs a question number and text", isError: true)
            }
            command = GoalCommand(.swarmAnswer, goal: goal, text: body, question: Int64(question))
        case .note:
            guard let note = text("text"), !note.isEmpty else { return .init("note needs text", isError: true) }
            command = GoalCommand(.swarmNote, goal: goal, text: note)
        case .send, .brief:
            let to = tool == .send ? text("to") : text("task")
            guard let to, !to.isEmpty, let body = text("text"), !body.isEmpty else {
                return .init("\(tool.rawValue) needs \(tool == .send ? "to" : "task") and text", isError: true)
            }
            command = GoalCommand(.swarmSend, goal: goal, text: tool == .brief ? "Brief: \(body)" : body, to: to)
        case .summary:
            command = GoalCommand(.swarmSummary, goal: goal, text: text("outcome"))
            command.decisions = arguments?["decisions"]?.array?.compactMap(\.string)
            command.followUps = arguments?["follow_ups"]?.array?.compactMap(\.string)
        case .report, .preview, .propose:
            return .init("\(tool.rawValue) is answered by heed itself", isError: true)
        }
        do {
            guard let found = try await ops.snapshot().goal(goal) else {
                return .init("no goal \(goal)", isError: true)
            }
            let reply = try await SwarmControl.run(
                command, goal: found, caller: GoalCaller(session: leadSession, title: "lead"), ops: ops, now: now()
            )
            return .init(reply.message, isError: reply.exit != .ok, question: reply.question.map(Int.init))
        } catch {
            return .init("\(error)", isError: true)
        }
    }

    public func pulse() async -> LeadPulse? {
        guard let board = try? await ops.board(of: swarm) else { return nil }
        let facts = await facts()
        let tasks = board.tasks
        let remaining = LeadImpact.remaining(tasks, done: facts.done)
        let finish = remaining.isEmpty ? nil : SplitSchedule.make(remaining.map { SplitPart(task: $0) }).makespan
        let spend = SwarmUsageRollup.of(board.swarm, lead: facts.leadSpend, now: now()).dollars
        return LeadPulse(
            done: tasks.count { facts.done.contains($0.id) }, total: tasks.count, barsMet: facts.barsMet,
            barsTotal: facts.barsTotal, finishHours: finish, spend: spend
        )
    }

    public func preview(_ change: LeadChange) async -> ImpactPreview {
        guard let board = try? await ops.board(of: swarm) else {
            return ImpactPreview(
                refusal: "the swarm is not there",
                hoursBefore: 0,
                hoursAfter: 0,
                spendDelta: nil,
                asksYou: []
            )
        }
        let facts = await facts()
        let started = Set(board.swarm.workers.map(\.task)).union(facts.done)
        let rollup = SwarmUsageRollup.of(board.swarm, now: now())
        let hours = rollup.agentTime / 3600
        let rate: Double? = hours > 0.05 && rollup.dollars > 0 ? rollup.dollars / hours : nil
        return LeadImpact.preview(
            change, tasks: board.tasks, done: facts.done, started: started,
            autonomy: board.swarm.settings.autonomy, dollarsPerHour: rate
        )
    }

    public func apply(_ change: LeadChange) async -> String? {
        do {
            switch change {
            case .pause: _ = try await ops.pauseSwarm(swarm, now: now())
            case .resume: _ = try await ops.resumeSwarm(swarm, now: now())
            default:
                let board = try await ops.board(of: swarm)
                let preview = await preview(change)
                if let refusal = preview.refusal { return refusal }
                guard let applied = LeadImpact.apply(change, to: board.tasks)
                else { return "heed cannot make that change" }
                guard try await ops.changePlan(
                    swarm: swarm, tasks: applied.tasks, kind: applied.kind, text: applied.text, now: now()
                ) != nil else { return "the plan already says that" }
                // The owner confirmed it on the chip, which is the approval.
                _ = try await ops.approvePlan(swarm: swarm, now: now())
            }
            return nil
        } catch {
            return "\(error)"
        }
    }

    public func answer(question: Int, with text: String) async -> String? {
        do {
            _ = try await ops.answer(swarm: swarm, question: Int64(question), text: text, actor: .you, now: now())
            return nil
        } catch {
            return "\(error)"
        }
    }

    public func answers() async -> [Int: String] {
        guard let board = try? await ops.board(of: swarm) else { return [:] }
        var found: [Int: String] = [:]
        for question in board.questions {
            if let answer = question.answer { found[Int(question.id)] = answer.text }
        }
        return found
    }

    public func events(after high: Int64) async -> [(row: Int64, text: String)] {
        guard let board = try? await ops.board(of: swarm) else { return [] }
        return LeadEvents.lines(board.steering, after: high)
    }

    public func triggers(after high: Int64) async -> [(row: Int64, trigger: LeadTrigger)] {
        guard let board = try? await ops.board(of: swarm) else { return [] }
        let numbers = SwarmPlan.numbers(board.tasks)
        return LeadEvents.triggers(board.steering, after: high, numbers: numbers)
    }

    public func stateBlock() async -> String {
        guard let board = try? await ops.board(of: swarm), let pulse = await pulse() else { return "no plan yet" }
        let live = board.swarm.liveWorkers.count
        var lines = [
            "plan v\(board.swarm.plan), \(board.swarm.status.rawValue): \(live) at work, \(pulse.done) of \(pulse.total) "
                + "parts done, \(max(0, pulse.total - pulse.done - live)) not started",
        ]
        if let finish = pulse.finishHours { lines.append("finish about \(SplitSchedule.text(finish)) away") }
        lines.append("spend $\(String(format: "%.2f", pulse.spend)) (yours included)")
        let open = board.openQuestions.count
        if open > 0 { lines.append("\(open) question(s) waiting for the owner") }
        return lines.joined(separator: "\n")
    }

    public func newestRow() async -> Int64 {
        await (try? ops.board(of: swarm))?.steering.compactMap(\.id).max() ?? 0
    }
}
