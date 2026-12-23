import Foundation

/// Where a step stands. What the agent calls pending, in progress and completed.
public enum PlanStepState: String, Codable, Hashable, Sendable {
    case done, current, next
}

/// A PR or issue a step produced, as `org/name#12`.
public struct PlanLink: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Hashable, Sendable { case pull, issue }

    public var kind: Kind
    public var ref: String

    public init(kind: Kind, ref: String) {
        self.kind = kind
        self.ref = ref
    }
}

/// One step of an agent's plan.
public struct PlanStep: Codable, Hashable, Sendable, Identifiable {
    /// Its place in the plan, from 0.
    public var id: Int
    public var title: String
    public var state: PlanStepState
    /// Waiting on you: the session asks or is blocked while this is the step it is on. Not stored, drawn from the
    /// session's state (`needsYouAt` and `answeredAt` keep when).
    public var needsYou = false
    public var links: [PlanLink]
    public var firstSeen: Date
    public var startedAt: Date?
    public var doneAt: Date?
    public var needsYouAt: Date?
    public var answeredAt: Date?

    public init(
        id: Int, title: String, state: PlanStepState, needsYou: Bool = false, links: [PlanLink] = [],
        firstSeen: Date, startedAt: Date? = nil, doneAt: Date? = nil, needsYouAt: Date? = nil,
        answeredAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.state = state
        self.needsYou = needsYou
        self.links = links
        self.firstSeen = firstSeen
        self.startedAt = startedAt
        self.doneAt = doneAt
        self.needsYouAt = needsYouAt
        self.answeredAt = answeredAt
    }
}

/// What an agent set out to do in one session, step by step, as far as its hooks said. One per session: a new list
/// from the agent is the same plan, replanned.
public struct AgentPlan: Codable, Hashable, Sendable {
    public var session: String
    /// `org` of the session's first repo, so a query can stay inside one org.
    public var org: String?
    public var agent: String
    /// Where it was read from (`PlanSource`).
    public var source: String
    /// The Goals `PlanItem` this session works, when it works one: the part is the plan's, nothing is copied.
    public var part: String?
    public var createdAt: Date
    public var updatedAt: Date
    public var endedAt: Date?
    public var outcome: String?
    /// How many times the list changed shape after it was first set.
    public var replans: Int
    public var steps: [PlanStep]

    public init(
        session: String, org: String? = nil, agent: String, source: String, part: String? = nil,
        createdAt: Date, updatedAt: Date, endedAt: Date? = nil, outcome: String? = nil, replans: Int = 0,
        steps: [PlanStep]
    ) {
        self.session = session
        self.org = org
        self.agent = agent
        self.source = source
        self.part = part
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.endedAt = endedAt
        self.outcome = outcome
        self.replans = replans
        self.steps = steps
    }

    /// The step the agent is on: the one marked current, else the first not done.
    public var currentStep: PlanStep? {
        steps.first { $0.state == .current } ?? steps.first { $0.state == .next }
    }

    public var doneCount: Int { steps.count { $0.state == .done } }
    public var isFinished: Bool { !steps.isEmpty && doneCount == steps.count }

    /// What is kept past `keep_days`, when the steps go (`PlanRollup`).
    public var rollup: PlanRollup {
        PlanRollup(
            steps: steps.count, done: doneCount, neededYou: steps.count { $0.needsYouAt != nil }, replans: replans,
            outcome: outcome
        )
    }
}

/// A plan's numbers: what stays on its row when the steps and events are dropped.
public struct PlanRollup: Codable, Hashable, Sendable {
    public var steps: Int
    public var done: Int
    public var neededYou: Int
    public var replans: Int
    public var outcome: String?

    public init(steps: Int, done: Int, neededYou: Int, replans: Int, outcome: String?) {
        self.steps = steps
        self.done = done
        self.neededYou = neededYou
        self.replans = replans
        self.outcome = outcome
    }
}

/// Where a plan was read from.
public enum PlanSource {
    public static let todoWrite = "claude.todowrite"
    public static let exitPlanMode = "claude.exitplanmode"
    public static let acp = "acp.plan"
}

/// What a hook or an ACP update says the plan is now: the whole list, in order. The agent rewrites the list each
/// time, so this replaces the steps (`PlanReducer`).
public struct PlanReport: Codable, Hashable, Sendable {
    public struct Step: Codable, Hashable, Sendable {
        public var title: String
        public var state: PlanStepState

        public init(title: String, state: PlanStepState) {
            self.title = title
            self.state = state
        }
    }

    public var source: String
    public var steps: [Step]
    /// What the payload looked like (key names and kinds, never values), for the first one of its shape.
    public var shape: String?

    public init(source: String, steps: [Step], shape: String? = nil) {
        self.source = source
        self.steps = steps
        self.shape = shape
    }
}

/// A change to a plan, for Insights to read later.
public struct PlanEvent: Hashable, Sendable {
    public enum Kind: String, Sendable {
        case set, started, done, dropped, replanned, needsYou = "needs_you", answered, linked
    }

    public var at: Date
    public var kind: Kind
    public var step: Int?
    public var detail: String?

    public init(at: Date, kind: Kind, step: Int? = nil, detail: String? = nil) {
        self.at = at
        self.kind = kind
        self.step = step
        self.detail = detail
    }
}
