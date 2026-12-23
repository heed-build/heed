import Foundation

/// How a plan changes: the pure half of tracking, with no clock, no store and no UI. Each function takes what it
/// knows and `now`, and returns the new plan with the events the change made (nil when nothing changed).
public enum PlanReducer {
    public struct Change: Hashable, Sendable {
        public var plan: AgentPlan
        public var events: [PlanEvent]
    }

    /// The agent wrote its list again. Steps are matched by title, so a step keeps when it started and finished, and
    /// what it produced, when the list around it is reordered or grows.
    public static func apply(
        _ report: PlanReport, to existing: AgentPlan?, session: String, org: String?, agent: String, part: String?,
        now: Date
    ) -> Change? {
        guard !report.steps.isEmpty else { return nil }
        var pool = existing?.steps ?? []
        var steps: [PlanStep] = []
        var events: [PlanEvent] = []
        for (index, item) in report.steps.enumerated() {
            let match = pool.firstIndex { $0.title == item.title && $0.id == index }
                ?? pool.firstIndex { $0.title == item.title }
            var step = match.map { pool.remove(at: $0) }
                ?? PlanStep(id: index, title: item.title, state: item.state, firstSeen: now)
            let before = match == nil ? nil : step.state
            step.id = index
            step.state = item.state
            switch item.state {
            case .current:
                if before != .current { step.startedAt = now }
                step.doneAt = nil
                if before != .current { events.append(PlanEvent(at: now, kind: .started, step: index)) }
            case .done:
                if before != .done {
                    step.doneAt = now
                    step.startedAt = step.startedAt ?? (before == nil ? nil : now)
                    events.append(PlanEvent(at: now, kind: .done, step: index))
                }
            case .next:
                if before == .current { step.startedAt = nil }
                step.doneAt = nil
            }
            if item.state != .current { step.needsYou = false }
            steps.append(step)
        }
        for gone in pool {
            events.append(PlanEvent(at: now, kind: .dropped, step: gone.id, detail: gone.title))
        }

        guard var plan = existing else {
            let first = PlanEvent(at: now, kind: .set, detail: report.shape)
            return Change(
                plan: AgentPlan(
                    session: session, org: org, agent: agent, source: report.source, part: part, createdAt: now,
                    updatedAt: now, steps: steps
                ),
                events: [first] + events
            )
        }
        let reshaped = plan.steps.map(\.title) != steps.map(\.title)
        // The agent moving from its plan to its todo list (a new source) is not a replan.
        let replanned = reshaped && plan.source == report.source
        if replanned {
            plan.replans += 1
            events.insert(
                PlanEvent(at: now, kind: .replanned, detail: "\(plan.steps.count) → \(steps.count)"), at: 0
            )
        }
        guard reshaped || plan.steps != steps || plan.source != report.source else { return nil }
        plan.steps = steps
        plan.source = report.source
        plan.agent = agent
        plan.updatedAt = now
        plan.endedAt = nil
        plan.outcome = nil
        return Change(plan: plan, events: events)
    }

    /// The session asks or is blocked (or stopped): the hand sits on the step it is on, and comes off when it moves.
    public static func needing(_ plan: AgentPlan, asking: Bool, now: Date) -> Change? {
        var plan = plan
        var events: [PlanEvent] = []
        if asking {
            guard let target = plan.currentStep, let index = plan.steps.firstIndex(where: { $0.id == target.id }),
                  !plan.steps[index].needsYou
            else { return nil }
            plan.steps[index].needsYou = true
            plan.steps[index].needsYouAt = now
            plan.steps[index].answeredAt = nil
            events.append(PlanEvent(at: now, kind: .needsYou, step: target.id))
        } else {
            for index in plan.steps.indices where plan.steps[index].needsYou {
                plan.steps[index].needsYou = false
                plan.steps[index].answeredAt = now
                events.append(PlanEvent(at: now, kind: .answered, step: plan.steps[index].id))
            }
            guard !events.isEmpty else { return nil }
        }
        return Change(plan: plan, events: events)
    }

    /// A PR or issue the session opened or linked: it belongs to the step the agent is on, else the last one done.
    public static func linking(_ link: PlanLink, in plan: AgentPlan, now: Date) -> Change? {
        let target = plan.currentStep.flatMap { $0.state == .current ? $0 : nil }
            ?? plan.steps.last { $0.state == .done }
        guard let target, let index = plan.steps.firstIndex(where: { $0.id == target.id }),
              !plan.steps.contains(where: { $0.links.contains(link) })
        else { return nil }
        var plan = plan
        plan.steps[index].links.append(link)
        plan.updatedAt = now
        return Change(plan: plan, events: [PlanEvent(at: now, kind: .linked, step: target.id, detail: link.ref)])
    }

    /// The session closed: the plan ends with what became of the work.
    public static func ending(_ plan: AgentPlan, outcome: String, now: Date) -> Change? {
        guard plan.endedAt == nil else { return nil }
        var plan = plan
        plan.endedAt = now
        plan.outcome = outcome
        for index in plan.steps.indices {
            plan.steps[index].needsYou = false
        }
        return Change(plan: plan, events: [])
    }

    /// A step's `needsYou` as stored: asked and not answered.
    public static func restored(_ step: PlanStep) -> PlanStep {
        var step = step
        step.needsYou = step.needsYouAt != nil && step.answeredAt == nil
        return step
    }
}
