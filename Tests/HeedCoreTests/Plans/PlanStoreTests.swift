import Foundation
@testable import HeedCore
import Testing

struct PlanStoreTests {
    private func log() throws -> EventLog {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("heed-plans-" + UUID().uuidString)
        return try EventLog(path: dir.appendingPathComponent("heed.sqlite").path)
    }

    private let now = Date(timeIntervalSince1970: 2_000_000)

    private func plan(_ session: String, org: String = "acme", updated: Date? = nil) -> AgentPlan {
        let when = updated ?? now
        var plan = AgentPlan(
            session: session, org: org, agent: "claude", source: PlanSource.todoWrite, createdAt: when, updatedAt: when,
            replans: 2,
            steps: [
                PlanStep(
                    id: 0, title: "A", state: .done, links: [PlanLink(kind: .pull, ref: "acme/app#3")], firstSeen: when,
                    startedAt: when, doneAt: when
                ),
                PlanStep(id: 1, title: "B", state: .current, firstSeen: when, startedAt: when, needsYouAt: when),
            ]
        )
        plan.part = "item-7"
        return plan
    }

    @Test func aPlanComesBackAsItWasKept() async throws {
        let log = try log()
        let kept = plan("s1")
        await log.savePlan(kept, events: [PlanEvent(at: now, kind: .set, detail: "{}")])
        let read = try #require(try await log.plan(of: "s1"))
        #expect(read.steps.map(\.title) == ["A", "B"])
        #expect(read.steps[0].links == [PlanLink(kind: .pull, ref: "acme/app#3")])
        #expect(read.steps[1].needsYou)
        #expect(read.part == "item-7")
        #expect(read.replans == 2)
        #expect(read.org == "acme")
        #expect(try await log.planEvents(of: "s1") == [PlanEvent(at: now, kind: .set, detail: "{}")])
    }

    @Test func savingAgainReplacesTheStepsAndAddsEvents() async throws {
        let log = try log()
        await log.savePlan(plan("s1"), events: [PlanEvent(at: now, kind: .set)])
        var next = plan("s1")
        next.steps.removeLast()
        await log.savePlan(next, events: [PlanEvent(at: now, kind: .dropped, step: 1)])
        #expect(try await log.plan(of: "s1")?.steps.count == 1)
        #expect(try await log.planEvents(of: "s1").map(\.kind) == [.set, .dropped])
        #expect(try await log.plans().count == 1)
    }

    @Test func queriesStayInsideAnOrg() async throws {
        let log = try log()
        await log.savePlan(plan("a", org: "acme"), events: [])
        await log.savePlan(plan("b", org: "other"), events: [])
        #expect(try await log.plans(org: "acme").map(\.session) == ["a"])
        #expect(try await log.plans(org: "other").map(\.session) == ["b"])
        #expect(try await log.rollups(org: "acme").map(\.session) == ["a"])
        #expect(try await log.plans().count == 2)
    }

    @Test func pastKeepDaysTheStepsGoAndTheRollupStays() async throws {
        let log = try log()
        let old = now.addingTimeInterval(-40 * 86400)
        await log.savePlan(plan("old", updated: old), events: [PlanEvent(at: old, kind: .set)])
        await log.savePlan(plan("fresh"), events: [PlanEvent(at: now, kind: .set)])
        #expect(await log.prunePlans(now: now, keepDays: 30) == 2)
        #expect(try await log.plan(of: "old") == nil)
        #expect(try await log.planEvents(of: "old").isEmpty)
        #expect(try await log.plan(of: "fresh") != nil)
        #expect(try await log.rollups(org: "acme").first { $0.session == "old" }?.rollup
            == PlanRollup(steps: 2, done: 1, neededYou: 1, replans: 2, outcome: nil))
    }

    @Test func theMigrationAddsTablesAndTouchesNothingElse() throws {
        let db = try SQLiteDatabase.inMemory()
        let before = Array(EventLog.schema.dropLast())
        try db.migrate(before)
        try db.run("INSERT INTO events (at, kind, text) VALUES (1, 'note', 'kept')")
        let version = try db.userVersion
        try db.migrate(EventLog.schema)
        #expect(try db.userVersion == version + 1)
        #expect(try db.scalar("SELECT text FROM events")?.text == "kept")
        #expect(try db.scalar("SELECT COUNT(*) FROM plans")?.int == 0)
        #expect(try db.scalar("SELECT COUNT(*) FROM plan_steps")?.int == 0)
        #expect(try db.scalar("SELECT COUNT(*) FROM plan_events")?.int == 0)
    }
}
