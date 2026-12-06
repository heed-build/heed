import Foundation

/// The live distribution under the Getting it done sliders: the finest split coarsened to the granularity notch, put on
/// as
/// many agents as the budget pays for, scheduled, and priced. Pure and cheap (an assignment and a schedule over at most
/// a few dozen parts), so the board redraws on every tick of a slider; no model is called.
public struct SplitDistribution: Hashable, Sendable {
    /// The parts at the notch, each on an agent.
    public var draft: SplitDraft
    /// Which finest parts each merged part is made of.
    public var merged: SplitGranularity.Merged
    public var schedule: SplitSchedule
    public var stats: SplitStats
    /// The agents the parts are on, in the board's order: its lanes.
    public var agents: [FleetAgent]
    /// How many agents the budget pays for, up to the most asked for (`maxAgents`).
    public var agentCount: Int
    /// The most agents the parts could use at once.
    public var atOnce: Int
    /// The parts the finest split had.
    public var finest: Int
    public var notch: Int
    public var budget: Double
    /// The workers' extra (agents paid per use; subscriptions and included agents cost nothing beyond what you pay).
    public var workers: Double
    /// The reviews the autonomy's level runs.
    public var reviews: Double
    /// The lead, on its tier, for the length of the schedule.
    public var lead: Double
    /// Parts on agents whose cost heed cannot tell: the spend is a floor.
    public var unpriced: Int

    /// Everything counted against the budget.
    public var spend: Double { workers + reviews + lead }
    public var fits: Bool { spend <= budget }
    /// What stays unspent of the budget (0 when over it).
    public var unspent: Double { max(budget - spend, 0) }
    public var hours: Double { schedule.makespan }

    /// The most agents a goal is spread over: the lanes of the board.
    public static let maxAgents = 3

    /// The distribution of `finest` at `settings`. The agents are tried from the most the budget could pay for down to
    /// one: the first count whose spend fits the budget is used; when none fits, one agent, over budget (`fits` says
    /// so).
    /// Parts you pinned to an agent stay on it. `care`: the reviews the autonomy's level runs (`CarePlan.of`).
    public static func make(
        finest: SplitDraft, settings: GettingItDone, fleet: [FleetAgent], records: [AgentRecord], care: CarePlan?,
        maxAgents: Int = SplitDistribution.maxAgents
    ) -> SplitDistribution {
        let (coarse, merged) = finest.coarsened(notch: settings.granularity)
        let ranked = ranking(fleet, parts: coarse.active, records: records)
        guard !ranked.isEmpty else {
            return distribution(
                coarse, merged: merged, pool: [], finest: finest.active.count, settings: settings, records: records,
                care: care, fleet: fleet, agentCount: 0
            )
        }
        var best: SplitDistribution?
        let most = max(min(maxAgents, ranked.count), 1)
        for count in stride(from: most, through: 1, by: -1) {
            let pool = Array(ranked.prefix(count))
            let candidate = distribution(
                coarse, merged: merged, pool: pool, finest: finest.active.count, settings: settings, records: records,
                care: care, fleet: fleet, agentCount: count
            )
            best = candidate
            if candidate.fits { break }
        }
        return best!
    }

    /// The fleet's agents in the order a smaller budget gives them up: those that cost nothing extra first, then by how
    /// well they fit the parts; ties by name, so the same fleet always ranks the same.
    static func ranking(_ fleet: [FleetAgent], parts: [SplitPart], records: [AgentRecord]) -> [FleetAgent] {
        func fit(_ agent: FleetAgent) -> Double {
            parts.reduce(0) { $0 + SplitAssign.fit($1, agent, records: records) }
        }
        return fleet.sorted { a, b in
            if a.plan.extraIsFree != b.plan.extraIsFree { return a.plan.extraIsFree }
            let (fa, fb) = (fit(a), fit(b))
            return fa == fb ? a.id < b.id : fa > fb
        }
    }

    private static func distribution(
        _ coarse: SplitDraft, merged: SplitGranularity.Merged, pool: [FleetAgent], finest: Int,
        settings: GettingItDone, records: [AgentRecord], care: CarePlan?, fleet: [FleetAgent], agentCount: Int
    ) -> SplitDistribution {
        var draft = coarse
        // Parts the pool cannot hold (an owner you pinned that is not in it) are placed by assignment over the whole
        // fleet's pool plus their own agent.
        let pinned = Set(draft.active.filter(\.pinned).compactMap(\.agent))
        let usable = pool + fleet.filter { pinned.contains($0.id) && !pool.contains($0) }
        draft = SplitAssign.assign(draft, fleet: usable, records: records)
        let schedule = SplitSchedule.make(draft.parts)
        let stats = SplitStats(draft: draft, schedule: schedule, fleet: fleet)
        let reviews = care?.dollars(parts: draft.active.count) ?? 0
        let used = Set(draft.active.compactMap(\.agent))
        return SplitDistribution(
            draft: draft, merged: merged, schedule: schedule, stats: stats,
            agents: fleet.filter { used.contains($0.id) }, agentCount: agentCount,
            atOnce: max(1, min(schedule.maxParallel, 5)), finest: finest, notch: settings.granularity,
            budget: settings.budget, workers: stats.extra, reviews: reviews,
            lead: settings.lead.dollars(hours: schedule.makespan), unpriced: stats.unpriced
        )
    }

    /// `3 agents fit in this budget`, `1 agent is over this budget`.
    public var fitLine: String {
        let agents = "\(agentCount) agent\(agentCount == 1 ? "" : "s")"
        let spend = "$\(Int(spend.rounded(.up)))"
        return fits
            ? "\(agents) fit in this budget. About \(spend) would be spent, the rest stays unspent."
            : "Even \(agents) would spend about \(spend), over this budget."
    }
}
