import Foundation

/// Where a goal is in its life, as the rail, the header and the glance say it: eight states, derived from what heed
/// already knows (the goal, its wizard, its swarm and the swarm's steering), never stored. The rules are the owner's
/// (2026-12-06):
///
/// - **stalled**: no progress for an hour (no worker activity, PR or evidence) while work remains, or everything that
///   remains is stalled, paused by a task, or rate-limited;
/// - **failed**: the swarm stopped, or its lead was lost, with the done-when unmet;
/// - **a limit or a budget is needs you**, never failed: the swarm paused itself and asks.
public enum GoalPhase: String, Hashable, Sendable, Codable, CaseIterable {
    /// Being planned: the wizard, or a swarm whose plan is not approved yet.
    case planning
    case running
    /// Something waits for you: a question, a limit, a plan change, a PR to merge.
    case needsYou
    case stalled
    case failed
    /// You paused it.
    case paused
    case done
    case archived

    /// `needs you`, `stalled`: the word the rail and the header use.
    public var title: String {
        switch self {
        case .planning: "planning"
        case .running: "running"
        case .needsYou: "needs you"
        case .stalled: "stalled"
        case .failed: "failed"
        case .paused: "paused"
        case .done: "done"
        case .archived: "archived"
        }
    }

    /// The rail's group order: what asks for you first, then what moves, then what rests.
    public var rank: Int { Self.allCases.firstIndex(of: self)! }

    /// Shown with attention: the rail pulses or colours it, the collapsed rail marks it with `!`.
    public var needsAttention: Bool { self == .needsYou || self == .stalled || self == .failed }

    /// The goal has work going, or could have: not finished, not parked.
    public var live: Bool {
        switch self {
        case .planning, .running, .needsYou, .stalled: true
        case .failed, .paused, .done, .archived: false
        }
    }

    /// How long a goal may go without progress while work remains before it is stalled.
    public static let stalledAfter: TimeInterval = 60 * 60

    /// The phase `facts` come to. Order matters: archived and done are final; a stopped or lost swarm with the
    /// done-when unmet is failed; what waits for you outranks pause and stall (a paused goal can still ask); a quiet
    /// hour with work left is stalled; otherwise it runs.
    public static func of(_ facts: GoalPhaseFacts) -> GoalPhase {
        switch facts.status {
        case .archived: return .archived
        case .done: return .done
        case .active: break
        }
        guard let swarm = facts.swarm else {
            // No swarm: still being planned, unless the goal runs by hand (sessions on it, no plan to speak of).
            return facts.hasWork ? .running : .planning
        }
        switch swarm.status {
        case .done:
            return facts.unmet ? .running : .done
        case .stopped:
            return facts.unmet ? .failed : .done
        case .planning:
            return swarm.approved == nil || !facts.started ? .planning : .running
        case .paused, .running, .landing:
            if facts.leadLost, facts.unmet { return .failed }
            if !facts.needs.isEmpty || swarm.held != nil { return .needsYou }
            if swarm.status == .paused { return .paused }
            if facts.stalled { return .stalled }
            return .running
        }
    }
}

/// What waits for you on a goal.
public enum GoalNeed: Hashable, Sendable {
    /// An agent's question whose ladder reached you.
    case question
    /// The swarm paused at a limit and asks to raise it, or keep it paused.
    case limit(SwarmLimit)
    /// A structural plan change waits for your approval.
    case planChange
    /// A PR waits for you to merge it (How careful's "you").
    case merge
    /// Something the swarm could not do on its own (PRs that would not move to their new base).
    case retarget

    public var text: String {
        switch self {
        case .question: "a question"
        case let .limit(limit): limit == .hours ? "the hours limit" : "the budget"
        case .planChange: "a plan change"
        case .merge: "a PR to merge"
        case .retarget: "PRs that could not move"
        }
    }
}

/// Everything `GoalPhase.of` reads: plain values, so every rule has a test and every state a fixture.
public struct GoalPhaseFacts: Hashable, Sendable {
    public var status: HeedGoal.Status
    /// The goal's swarm that is going, else its latest run; nil when it never had one.
    public var swarm: GoalSwarm?
    /// The goal has a plan (the wizard's, or a swarm's approved one).
    public var planned: Bool
    /// Sessions or PRs are on the goal and it has no swarm: it runs by hand.
    public var hasWork: Bool
    /// Its first worker started: the plan was approved and work began.
    public var started: Bool
    public var needs: [GoalNeed]
    /// Tasks (or items) not done yet.
    public var remaining: Int
    /// Every task left is stalled or paused by you, or every live worker is rate-limited: nothing can move.
    public var allBlocked: Bool
    /// The newest worker activity, PR event or evidence on the goal; nil when there is none yet.
    public var lastProgress: Date?
    /// The lead is gone and heed could not bring it back.
    public var leadLost: Bool
    public var criteriaMet: Int
    public var criteriaTotal: Int
    public var now: Date

    public init(
        status: HeedGoal.Status = .active, swarm: GoalSwarm? = nil, planned: Bool = false, hasWork: Bool = false,
        started: Bool = false, needs: [GoalNeed] = [], remaining: Int = 0, allBlocked: Bool = false,
        lastProgress: Date? = nil, leadLost: Bool = false, criteriaMet: Int = 0, criteriaTotal: Int = 0, now: Date
    ) {
        self.status = status
        self.swarm = swarm
        self.planned = planned
        self.hasWork = hasWork
        self.started = started
        self.needs = needs
        self.remaining = remaining
        self.allBlocked = allBlocked
        self.lastProgress = lastProgress
        self.leadLost = leadLost
        self.criteriaMet = criteriaMet
        self.criteriaTotal = criteriaTotal
        self.now = now
    }

    /// The done-when is not all met (a goal with none cannot say it is).
    public var unmet: Bool { criteriaTotal == 0 || criteriaMet < criteriaTotal }

    /// Work remains and nothing moved for an hour, or nothing can move.
    public var stalled: Bool {
        guard remaining > 0 else { return false }
        if allBlocked { return true }
        let since = lastProgress ?? swarm?.runningAt ?? swarm?.startedAt
        return since.map { now.timeIntervalSince($0) >= GoalPhase.stalledAfter } ?? false
    }

    /// The facts from the pieces the app has: the goal, its swarm's board and task states, the wizard, its GOAL.md.
    /// `progress`: the newest activity of a worker, PR or evidence; `limited`: every live worker is rate-limited;
    /// `retargets`: PRs heed could not move.
    public static func build(
        goal: HeedGoal, board: SwarmBoard?, states: [String: SwarmTaskStatus] = [:], wizard: GoalWizard? = nil,
        doc: GoalDoc? = nil, hasWork: Bool = false, progress: Date? = nil, limited: Bool = false,
        leadLost: Bool = false, mergeWaits: Int = 0, now: Date
    ) -> GoalPhaseFacts {
        let met = doc?.criteriaMet ?? (met: 0, total: 0)
        var facts = GoalPhaseFacts(
            status: goal.status, swarm: board?.swarm, planned: wizard?.plan.current != nil || board != nil,
            hasWork: hasWork, leadLost: leadLost, criteriaMet: met.met, criteriaTotal: met.total, now: now
        )
        guard let board else { return facts }
        facts.started = board.swarm.runningAt != nil || !board.swarm.workers.isEmpty
        var needs: [GoalNeed] = []
        let asking = board.openQuestions.filter {
            SwarmLadder.position($0.row, rows: board.steering).step == .you
        }
        if !asking.isEmpty { needs.append(.question) }
        if let held = board.swarm.held { needs.append(.limit(held)) }
        if board.pending != nil { needs.append(.planChange) }
        if mergeWaits > 0 { needs.append(.merge) }
        if !SwarmSteering.retargetFailures(board.steering).isEmpty { needs.append(.retarget) }
        facts.needs = needs
        let tasks = board.tasks
        let open = tasks.filter { states[$0.id]?.state != .done }
        facts.remaining = open.count
        let stuck: Set<SwarmTaskStatus.State> = [.stalled, .paused]
        facts.allBlocked = !open.isEmpty
            && (open.allSatisfy { stuck.contains(states[$0.id]?.state ?? .waiting) }
                || (limited && board.swarm.liveWorkers.count > 0))
        facts.lastProgress = [progress, board.swarm.workers.map { $0.endedAt ?? $0.startedAt }.max()]
            .compactMap { $0 }.max()
        return facts
    }
}

/// A goal in one glance (the rail's hover and the collapsed rail): its phase, the line that says why, progress n/m
/// and its confidence.
public struct GoalGlance: Hashable, Sendable, Identifiable {
    public var goal: String
    public var title: String
    public var phase: GoalPhase
    /// One line: `2 questions wait for you`, `quiet for 74 min`, `paused at its budget`.
    public var line: String
    /// Parts done of parts (tasks of the swarm's plan); 0 of 0 before there is a plan.
    public var done: Int
    public var total: Int
    /// 0-10, once something scored it.
    public var confidence: Double?
    /// What waits for you.
    public var needs: [GoalNeed]

    public var id: String { goal }

    public var progress: Double { total == 0 ? 0 : Double(done) / Double(total) }

    public init(
        goal: HeedGoal, facts: GoalPhaseFacts, states: [String: SwarmTaskStatus] = [:], tasks: [SwarmTask] = []
    ) {
        let phase = GoalPhase.of(facts)
        self.goal = goal.id
        title = goal.title
        self.phase = phase
        total = tasks.count
        done = tasks.count { states[$0.id]?.state == .done }
        confidence = goal.score
        needs = facts.needs
        line = Self.line(phase, facts)
    }

    static func line(_ phase: GoalPhase, _ facts: GoalPhaseFacts) -> String {
        switch phase {
        case .planning: return "being planned"
        case .running: return facts.remaining > 0 ? "\(facts.remaining) parts left" : "running"
        case .needsYou:
            var reasons = facts.needs.map(\.text)
            if let held = facts.swarm?.held, !facts.needs.contains(.limit(held)) {
                reasons.append(GoalNeed.limit(held).text)
            }
            // One reason in its words, several as a count: the rail's line is short.
            if reasons.count == 1 { return reasons[0] }
            return reasons.isEmpty ? "waits for you" : "\(reasons.count) things wait for you"
        case .stalled:
            if facts.allBlocked { return "nothing left can move" }
            let since = facts.lastProgress ?? facts.swarm?.runningAt ?? facts.swarm?.startedAt ?? facts.now
            return "quiet \(Int(facts.now.timeIntervalSince(since) / 60)) min"
        case .failed: return facts.leadLost ? "lead lost" : "done-when unmet"
        case .paused: return "paused by you"
        case .done: return "every criterion met"
        case .archived: return "archived"
        }
    }
}
