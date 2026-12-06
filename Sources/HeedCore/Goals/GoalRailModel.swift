import Foundation

/// What the running goal's right rail shows, assembled from what heed already has, so the view only draws it: the parts
/// at work, the plan as a segmented bar with its outline, how close the goal is, the PRs, and the GitHub sync line.
/// Filtering (a text, agents toggled off) is pure over the rows, here, not in the view.
public struct GoalRailModel: Hashable, Sendable {
    /// A part at work now.
    public struct Working: Hashable, Sendable, Identifiable {
        public var id: String
        /// `2.1`, as the plan numbers it.
        public var number: String
        public var title: String
        public var agent: String?
        public var since: Date
        /// 0-0.95: time on the part over its estimate, never full until it is done.
        public var progress: Double
        /// Its worker looks stuck.
        public var stuck: Bool
        /// Hours the part has left by its estimate (never 0 while it runs).
        public var hoursLeft: Double = 0
    }

    /// One part in the plan's outline.
    public struct Part: Hashable, Sendable, Identifiable {
        public var id: String
        public var number: String
        public var title: String
        public var agent: String?
        public var state: SwarmTaskStatus.State
        public var reason: String?
        /// The plan's phase the part is in (`Foundation`, `Build`).
        public var phase: String = ""
        /// The numbers of the parts it waits for.
        public var after: [String] = []
        /// Minutes, as the plan estimated.
        public var estimate: Int?
    }

    /// One phase of the plan: its parts done of its parts.
    public struct Phase: Hashable, Sendable, Identifiable {
        public var name: String
        public var done: Int
        public var total: Int
        public var id: String { name }
        public var finished: Bool { total > 0 && done == total }
    }

    /// The plan's bar: parts by where they stand, in the order the segments are drawn (done first).
    public struct Plan: Hashable, Sendable {
        public var done: Int
        /// A PR open or merged, not done yet.
        public var landed: Int
        public var working: Int
        /// Waiting, ready, or paused.
        public var waiting: Int
        public var stalled: Int
        public var parts: [Part]
        /// The parts the plan has, whatever a filter hides from `parts`.
        public var total: Int
        public var version: Int
        /// The phases in plan order, with what is done in each.
        public var phases: [Phase] = []
        /// Hours the plan has left by its estimates (the longest chain is the lanes' business; this is the sum over
        /// the agents at work, as the footer's `about 12 h left`).
        public var hoursLeft: Double = 0
        /// The phase the work is in: the first not finished.
        public var currentPhase: String? { phases.first { !$0.finished }?.name }
        /// `Foundation ✓  Build 0/4  Verify 0/2`.
        public var phaseLine: String {
            phases.map { $0.finished ? "\($0.name) ✓" : "\($0.name) \($0.done)/\($0.total)" }.joined(separator: "  ")
        }
    }

    /// How close the goal is: its confidence, the done-when lines and the lenses at their bar.
    public struct Close: Hashable, Sendable {
        public var score: GoalScore?
        public var criteriaMet: Int
        public var criteriaTotal: Int
        public var lenses: [GoalScore.Lens]
    }

    /// A PR as a card: the part it is for, its state in a word, green or not.
    public struct Pull: Hashable, Sendable, Identifiable {
        public var ref: PullRef
        public var part: String
        public var title: String
        /// `draft`, `checks running`, `checks failing`, `green`, `merged`, `closed`.
        public var state: String
        public var agent: String?
        public var id: String { ref.description }
    }

    /// The GitHub sync line: `docs-planning #2850 · 3/8 sub-issues closed · synced 4m ago`.
    public struct Sync: Hashable, Sendable {
        public var repo: String
        public var meta: Int?
        public var closed: Int
        public var subIssues: Int
        public var perPart: Bool
        public var syncedAt: Date?
        /// Writes waiting for the next sync (the batch was full).
        public var pending: Int
        /// What went wrong in the last sync.
        public var error: String?
        public var now: Date

        /// The line.
        public var text: String {
            var words = ["\(repo)" + (meta.map { " #\($0)" } ?? "")]
            if perPart, subIssues > 0 { words.append("\(closed)/\(subIssues) sub-issues closed") }
            words.append(syncedAt.map { "synced \(Self.ago(now.timeIntervalSince($0)))" } ?? "not synced yet")
            return words.joined(separator: " · ")
        }

        /// The amber part: what is pending or wrong; nil when the mirror is in step.
        public var alert: String? {
            if let error { return error }
            return pending > 0 ? "\(pending) write\(pending == 1 ? "" : "s") waiting for the next sync" : nil
        }

        static func ago(_ seconds: TimeInterval) -> String {
            switch max(seconds, 0) {
            case ..<60: "just now"
            case ..<3600: "\(Int(seconds / 60))m ago"
            case ..<86400: "\(Int(seconds / 3600))h ago"
            default: "\(Int(seconds / 86400))d ago"
            }
        }
    }

    public var working: [Working]
    public var plan: Plan
    public var close: Close
    public var pulls: [Pull]
    public var sync: Sync?
    /// Every agent on the plan, in the order of their first part: the toggles.
    public var agents: [String]

    /// The rail for a running goal. `facts`: what heed knows of each task (its PR, its worker); `stuck`: tasks whose
    /// worker looks stuck; `mirror`: the goal's GitHub mirror.
    public static func build(
        board: SwarmBoard, states: [String: SwarmTaskStatus], facts: [String: SwarmTaskFacts] = [:],
        stuck: Set<String> = [], doc: GoalDoc?, lenses: [GoalScore.Lens] = [], score: GoalScore? = nil,
        mirror: GoalMirrorState = .off, now: Date
    ) -> GoalRailModel {
        let tasks = board.tasks
        let numbers = SwarmPlan.numbers(tasks)
        let swarm = board.swarm
        func number(_ id: String) -> String { numbers[id] ?? SwarmPlan.short(id) }
        var parts: [Part] = []
        var phaseCounts: [(name: String, done: Int, total: Int)] = []
        var hoursLeft = 0.0
        var working: [Working] = []
        var pulls: [Pull] = []
        var counts: [SwarmTaskStatus.State: Int] = [:]
        for task in tasks {
            let status = states[task.id] ?? SwarmTaskStatus(.waiting)
            counts[status.state, default: 0] += 1
            let agent = (swarm.lastWorker(on: task.id)?.owner ?? task.owner)?.agent
            parts.append(Part(
                id: task.id, number: number(task.id), title: task.title, agent: agent, state: status.state,
                reason: status.reason, phase: task.phase, after: task.after.map(number), estimate: task.estimate
            ))
            if let index = phaseCounts.firstIndex(where: { $0.name == task.phase }) {
                phaseCounts[index].total += 1
                if status.state == .done { phaseCounts[index].done += 1 }
            } else {
                phaseCounts.append((task.phase, status.state == .done ? 1 : 0, 1))
            }
            if status.state != .done { hoursLeft += Double(task.estimate ?? 90) / 60 }
            if status.state == .working, let worker = swarm.liveWorkers.last(where: { $0.task == task.id }) {
                let estimate = Double(max(task.estimate ?? 90, 1)) * 60
                let progress = min(now.timeIntervalSince(worker.startedAt) / estimate, 0.95)
                working.append(Working(
                    id: task.id, number: number(task.id), title: task.title, agent: worker.owner.agent,
                    since: worker.startedAt, progress: progress, stuck: stuck.contains(task.id),
                    hoursLeft: max((1 - progress) * estimate / 3600, 0.1)
                ))
            }
            if let fact = facts[task.id], let ref = fact.ref {
                pulls.append(Pull(
                    ref: ref, part: number(task.id), title: task.title, state: state(of: fact), agent: agent
                ))
            }
        }
        func count(_ states: SwarmTaskStatus.State...) -> Int { states.reduce(0) { $0 + (counts[$1] ?? 0) } }
        var agents: [String] = []
        for agent in parts.compactMap(\.agent) where !agents.contains(agent) {
            agents.append(agent)
        }
        let met = doc?.criteriaMet ?? (met: 0, total: 0)
        return GoalRailModel(
            working: working,
            plan: Plan(
                done: count(.done), landed: count(.pr, .green, .merged), working: count(.working),
                waiting: count(.waiting, .ready, .paused), stalled: count(.stalled), parts: parts, total: parts.count,
                version: swarm.plan, phases: phaseCounts.map { Phase(name: $0.name, done: $0.done, total: $0.total) },
                hoursLeft: hoursLeft
            ),
            close: Close(score: score, criteriaMet: met.met, criteriaTotal: met.total, lenses: lenses),
            pulls: pulls, sync: sync(mirror, tasks: tasks, now: now), agents: agents
        )
    }

    static func state(of fact: SwarmTaskFacts) -> String {
        switch fact.pr {
        case .none: return "no PR"
        case .merged: return "merged"
        case .closed: return "closed"
        case let .open(_, _, checks):
            if fact.green { return "green" }
            switch checks {
            case .draft: return "draft"
            case .running: return "checks running"
            case .failing: return "checks failing"
            case .passing: return "checks passing"
            }
        }
    }

    /// The sync line's facts; nil while mirroring is off or no tracker is set.
    static func sync(_ mirror: GoalMirrorState, tasks _: [SwarmTask], now: Date) -> Sync? {
        guard mirror.on, let repo = mirror.repo else { return nil }
        let items = mirror.items.values
        return Sync(
            repo: repo.split(separator: "/").last.map(String.init) ?? repo, meta: mirror.meta?.number,
            closed: items.count { !$0.open }, subIssues: items.count, perPart: mirror.subIssues == .perPart,
            syncedAt: mirror.syncedAt, pending: mirror.pending, error: mirror.error, now: now
        )
    }

    /// The rows that match: `query` in a part's title, number or agent; parts of agents not in `agents` (those toggled
    /// off) hidden. An empty query and every agent on is the whole rail.
    /// The parts a filter hides, for the outline to dim them instead of dropping them (the outline shows the whole
    /// plan; `filtered` is what the rail's own rows show).
    public func dimmed(query: String, agents on: Set<String>? = nil) -> Set<String> {
        let shown = Set(filtered(query: query, agents: on).plan.parts.map(\.id))
        return Set(plan.parts.map(\.id)).subtracting(shown)
    }

    public func filtered(query: String, agents on: Set<String>? = nil) -> GoalRailModel {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        func keep(title: String, number: String, agent: String?) -> Bool {
            if let on, let agent, !on.contains(agent) { return false }
            guard !needle.isEmpty else { return true }
            return [title, number, agent ?? ""].contains { $0.lowercased().contains(needle) }
        }
        var next = self
        next.working = working.filter { keep(title: $0.title, number: $0.number, agent: $0.agent) }
        next.plan.parts = plan.parts.filter { keep(title: $0.title, number: $0.number, agent: $0.agent) }
        next.pulls = pulls.filter { keep(title: $0.title, number: $0.part, agent: $0.agent) }
        return next
    }
}
