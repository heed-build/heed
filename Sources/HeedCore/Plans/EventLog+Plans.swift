import Foundation

/// Agent plans in `heed.sqlite` (`plans`, `plan_steps`, `plan_events`). Local only, like screens and Start work
/// outcomes: nothing here is sent anywhere.
public extension EventLog {
    /// Keeps the plan as it is now and the events its change made, in one transaction.
    func savePlan(_ plan: AgentPlan, events: [PlanEvent]) {
        do {
            try database.transaction {
                let rollup = plan.rollup
                try database.run(
                    """
                    INSERT INTO plans (session, org, agent, source, part, created_at, updated_at, ended_at, outcome,
                                       steps_total, steps_done, needed_you, replans)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT (session) DO UPDATE SET org = excluded.org, agent = excluded.agent,
                        source = excluded.source, part = excluded.part, updated_at = excluded.updated_at,
                        ended_at = excluded.ended_at, outcome = excluded.outcome, steps_total = excluded.steps_total,
                        steps_done = excluded.steps_done, needed_you = excluded.needed_you, replans = excluded.replans
                    """,
                    [
                        .text(plan.session), SQLiteValue(plan.org), .text(plan.agent), .text(plan.source),
                        SQLiteValue(plan.part), SQLiteValue(plan.createdAt), SQLiteValue(plan.updatedAt),
                        SQLiteValue(plan.endedAt), SQLiteValue(plan.outcome), .integer(Int64(rollup.steps)),
                        .integer(Int64(rollup.done)), .integer(Int64(rollup.neededYou)),
                        .integer(Int64(rollup.replans)),
                    ]
                )
                guard let id = try database.scalar("SELECT id FROM plans WHERE session = ?", [.text(plan.session)])?
                    .int64
                else { return }
                try database.run("DELETE FROM plan_steps WHERE plan = ?", [.integer(id)])
                let insert = try database.prepare("""
                INSERT INTO plan_steps (plan, idx, content, state, first_seen, started_at, done_at, needed_you_at,
                                        answered_at, links)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """)
                for step in plan.steps {
                    let links = step.links.isEmpty ? nil
                        : (try? JSONEncoder.heed.encode(step.links)).map { String(decoding: $0, as: UTF8.self) }
                    try insert.bind([
                        .integer(id), .integer(Int64(step.id)), .text(step.title), .text(step.state.rawValue),
                        SQLiteValue(step.firstSeen), SQLiteValue(step.startedAt), SQLiteValue(step.doneAt),
                        SQLiteValue(step.needsYouAt), SQLiteValue(step.answeredAt), SQLiteValue(links),
                    ])
                    try insert.run()
                }
                let record = try database.prepare(
                    "INSERT INTO plan_events (at, plan, idx, kind, detail) VALUES (?, ?, ?, ?, ?)"
                )
                for event in events {
                    try record.bind([
                        SQLiteValue(event.at), .integer(id), SQLiteValue(event.step), .text(event.kind.rawValue),
                        SQLiteValue(event.detail),
                    ])
                    try record.run()
                }
            }
        } catch {
            NSLog("heed: could not keep a plan: \(error)")
        }
    }

    /// The plan of one session, with its steps; nil when it has none (or its steps went with `keep_days`).
    func plan(of session: String) throws -> AgentPlan? {
        try plans(where: "session = ?", [.text(session)]).first
    }

    /// Plans with steps, newest first; the ones of `org` only when given (the org boundary is a query, not a filter
    /// the caller remembers), and updated since a time when given.
    func plans(org: String? = nil, since: Date? = nil) throws -> [AgentPlan] {
        var clause = "updated_at >= ?"
        var values: [SQLiteValue] = [SQLiteValue(since ?? .distantPast)]
        if let org {
            clause += " AND org = ?"
            values.append(.text(org))
        }
        return try plans(where: clause, values)
    }

    /// What the plans of an org came to, kept after their steps are gone (`PlanRollup`), newest first.
    func rollups(org: String, since: Date = .distantPast) throws -> [(session: String, rollup: PlanRollup)] {
        try database.query(
            """
            SELECT session, steps_total, steps_done, needed_you, replans, outcome FROM plans
            WHERE org = ? AND updated_at >= ? ORDER BY updated_at DESC, id DESC
            """,
            [.text(org), SQLiteValue(since)]
        ) { row in
            (
                row[0].text ?? "",
                PlanRollup(
                    steps: row[1].int ?? 0, done: row[2].int ?? 0, neededYou: row[3].int ?? 0,
                    replans: row[4].int ?? 0, outcome: row[5].text
                )
            )
        }
    }

    /// Every change recorded for a session's plan, oldest first.
    func planEvents(of session: String) throws -> [PlanEvent] {
        try database.query(
            """
            SELECT e.at, e.kind, e.idx, e.detail FROM plan_events e JOIN plans p ON p.id = e.plan
            WHERE p.session = ? ORDER BY e.id
            """,
            [.text(session)]
        ) { row in
            PlanEvent(
                at: row[0].date ?? .distantPast, kind: PlanEvent.Kind(rawValue: row[1].text ?? "") ?? .set,
                step: row[2].int, detail: row[3].text
            )
        }
    }

    /// Drops the steps and events of plans last changed before `keepDays` ago; each plan's row, with its roll-up,
    /// stays. Returns how many plans lost their steps.
    @discardableResult
    func prunePlans(now: Date, keepDays: Int) -> Int {
        let cutoff = SQLiteValue(now.addingTimeInterval(-Double(keepDays) * 86400))
        do {
            return try database.transaction {
                try database.run(
                    "DELETE FROM plan_events WHERE plan IN (SELECT id FROM plans WHERE updated_at < ?)", [cutoff]
                )
                try database.run(
                    """
                    DELETE FROM plan_steps WHERE plan IN (SELECT id FROM plans WHERE updated_at < ?)
                    """,
                    [cutoff]
                )
                return database.changes
            }
        } catch {
            NSLog("heed: could not prune plans: \(error)")
            return 0
        }
    }

    /// Deletes a session's plan, rows and all (a session deleted for good).
    func deletePlan(of session: String) {
        try? database.run("DELETE FROM plans WHERE session = ?", [.text(session)])
    }

    private func plans(where clause: String, _ values: [SQLiteValue]) throws -> [AgentPlan] {
        let heads = try database.query(
            """
            SELECT id, session, org, agent, source, part, created_at, updated_at, ended_at, outcome, replans
            FROM plans WHERE \(clause) ORDER BY updated_at DESC, id DESC
            """,
            values
        ) { row in
            (id: row[0].int64 ?? 0, plan: AgentPlan(
                session: row[1].text ?? "", org: row[2].text, agent: row[3].text ?? "", source: row[4].text ?? "",
                part: row[5].text, createdAt: row[6].date ?? .distantPast, updatedAt: row[7].date ?? .distantPast,
                endedAt: row[8].date, outcome: row[9].text, replans: row[10].int ?? 0, steps: []
            ))
        }
        var result: [AgentPlan] = []
        for head in heads {
            var plan = head.plan
            plan.steps = try database.query(
                """
                SELECT idx, content, state, first_seen, started_at, done_at, needed_you_at, answered_at, links
                FROM plan_steps WHERE plan = ? ORDER BY idx
                """,
                [.integer(head.id)]
            ) { row in
                PlanReducer.restored(PlanStep(
                    id: row[0].int ?? 0, title: row[1].text ?? "",
                    state: PlanStepState(rawValue: row[2].text ?? "") ?? .next,
                    links: row[8].data.flatMap { try? JSONDecoder.heed.decode([PlanLink].self, from: $0) } ?? [],
                    firstSeen: row[3].date ?? .distantPast, startedAt: row[4].date, doneAt: row[5].date,
                    needsYouAt: row[6].date, answeredAt: row[7].date
                ))
            }
            if !plan.steps.isEmpty { result.append(plan) }
        }
        return result
    }
}
