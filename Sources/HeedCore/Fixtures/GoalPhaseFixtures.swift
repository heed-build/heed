import Foundation

/// One goal in each of the eight states, as plain domain values: the facts the rail, the header and the glance read, so
/// every view draws every state without a model, a swarm or a clock. Invented, as every fixture is.
public enum GoalPhaseFixtures {
    /// The goal the fixtures are about.
    public static func goal(_ phase: GoalPhase, now: Date = Clock.now) -> HeedGoal {
        HeedGoal(
            id: "anchors-\(phase.rawValue.lowercased())", title: "Anchors survive page moves",
            status: phase == .done ? .done : phase == .archived ? .archived : .active,
            createdAt: now.addingTimeInterval(-86400),
            score: phase == .planning ? nil : 7.4
        )
    }

    /// The facts of a goal in `phase`.
    public static func facts(_ phase: GoalPhase, now: Date = Clock.now) -> GoalPhaseFacts {
        let goal = goal(phase, now: now)
        func swarm(_ status: GoalSwarm.Status, approved: Int? = 1, held: SwarmLimit? = nil) -> GoalSwarm {
            GoalSwarm(
                id: "\(goal.id)/swarm-1", goal: goal.id, number: 1, status: status, settings: SwarmSettings(), plan: 1,
                approved: approved, startedAt: now.addingTimeInterval(-7200), runningAt: now.addingTimeInterval(-7000),
                held: held
            )
        }
        func facts(
            _ swarm: GoalSwarm?, needs: [GoalNeed] = [], remaining: Int = 5, quiet: Double = 5, lost: Bool = false,
            met: Int = 1
        ) -> GoalPhaseFacts {
            GoalPhaseFacts(
                status: goal.status, swarm: swarm, planned: swarm != nil, started: swarm?.runningAt != nil,
                needs: needs,
                remaining: remaining, lastProgress: now.addingTimeInterval(-quiet * 60), leadLost: lost,
                criteriaMet: met, criteriaTotal: 4, now: now
            )
        }
        switch phase {
        case .planning: return facts(nil, remaining: 0)
        case .running: return facts(swarm(.running))
        case .needsYou: return facts(swarm(.running), needs: [.question, .limit(.dollars)])
        case .stalled: return facts(swarm(.running), quiet: 74)
        case .failed: return facts(swarm(.running), lost: true)
        case .paused: return facts(swarm(.paused))
        case .done: return facts(swarm(.done), remaining: 0, met: 4)
        case .archived: return facts(swarm(.stopped), remaining: 0, met: 4)
        }
    }

    /// Every state's glance, in the rail's order.
    public static func glances(now: Date = Clock.now) -> [GoalGlance] {
        GoalPhase.allCases.map { phase in
            GoalGlance(goal: goal(phase, now: now), facts: facts(phase, now: now))
        }
    }
}
