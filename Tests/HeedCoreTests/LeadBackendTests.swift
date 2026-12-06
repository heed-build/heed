import Foundation
@testable import HeedCore
import Testing

/// The lead's tools against real `GoalOps` (in memory): they are the existing ops under the lead's authority, so a
/// question is a steering row, a tap is the owner's answer, and a confirmed change is a new approved plan version.
struct LeadBackendTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func rig() async throws -> (GoalOps, SwarmLeadBackend, GoalSwarm) {
        let ops = try GoalOps(path: ":memory:", files: .fixture)
        let goal = try await ops.create(title: "G", statement: "x", now: now)
        var swarm = try await ops.startSwarm(goal: goal.id, settings: SwarmSettings(), now: now)
        swarm = try await ops.setLead(swarm: swarm.id, session: "lead-1", now: now)
        func task(_ slug: String, _ minutes: Int, after: [String] = []) -> SwarmTask {
            SwarmTask(
                id: "\(goal.id)/\(slug)", title: slug, phase: "Build", owner: GoalItem.Owner(agent: "claude"),
                estimate: minutes, after: after.map { "\(goal.id)/\($0)" }
            )
        }
        let input = SwarmPlanInput(
            tasks: [task("a", 60), task("b", 120, after: ["a"]), task("c", 60)], note: nil, scope: []
        )
        _ = try await ops.proposePlan(swarm: swarm.id, input: input, now: now)
        _ = try await ops.approvePlan(swarm: swarm.id, now: now)
        let backend = SwarmLeadBackend(
            ops: ops, goal: goal.id, swarm: swarm.id, leadSession: "lead-1", facts: { .init() }, now: { now }
        )
        return (ops, backend, swarm)
    }

    @Test func askingIsAQuestionRowTheOwnerAnswersAndTheLeadCannotAnswerItself() async throws {
        let (ops, backend, swarm) = try await rig()
        let reply = await backend.call(.ask, ["question": "Which greeting?", "options": ["hello", "hi"]])
        #expect(!reply.isError)
        let row = try #require(reply.question)
        let board = try await ops.board(of: swarm.id)
        let asked = try #require(board.questions.first { Int($0.id) == row })
        #expect(asked.row.actor == .lead && asked.row.options == ["hello", "hi"])
        #expect(await backend.answers().isEmpty)
        #expect(await backend.answer(question: row, with: "hi") == nil)
        #expect(await backend.answers() == [row: "hi"])
        let lines = await backend.events(after: 0).map(\.text)
        #expect(!lines.contains("Which greeting?"), "a question is a card, not an event line")
    }

    @Test func noteSendBriefAndSummaryGoThroughTheCliOpsAsTheLead() async throws {
        let (ops, backend, swarm) = try await rig()
        #expect(await backend.call(.note, ["text": "reading the config"]).isError == false)
        let tasks = try await ops.board(of: swarm.id).tasks
        let number = try #require(SwarmPlan.numbers(tasks)[tasks[0].id])
        #expect(await backend.call(.brief, ["task": .string(number), "text": "mind the cache"]).isError == false)
        #expect(await backend.call(.send, ["to": "@all", "text": "heads up"]).isError == false)
        let rows = try await ops.board(of: swarm.id).steering
        #expect(rows.contains { $0.kind == .note && $0.text == "reading the config" && $0.actor == .lead })
        #expect(rows.contains { $0.kind == .message && $0.text == "Brief: mind the cache" && $0.from == "lead" })
        let bad = await backend.call(.send, ["to": "9.9", "text": "x"])
        #expect(bad.isError)
        let show = await backend.call(.planShow, nil)
        #expect(show.text.contains("a") && !show.isError)
        let summary = await backend.call(.summary, ["outcome": "built", "decisions": ["d"], "follow_ups": ["f"]])
        #expect(!summary.isError)
    }

    @Test func aConfirmedChangeIsANewApprovedPlanVersionAndAStartedTaskIsRefused() async throws {
        let (ops, backend, swarm) = try await rig()
        let before = try await ops.board(of: swarm.id)
        let preview = await backend.preview(.addTask(title: "Docs", minutes: 30, after: []))
        #expect(preview.refusal == nil && preview.asksYou == ["approve the plan change"])
        let failure = await backend.apply(.addTask(title: "Docs", minutes: 30, after: []))
        #expect(failure == nil)
        let after = try await ops.board(of: swarm.id)
        #expect(after.swarm.plan == before.swarm.plan + 1 && after.swarm.approved == after.swarm.plan)
        #expect(after.tasks.contains { $0.title == "Docs" })
        let skip = await backend.apply(.skipTask(SwarmPlan.numbers(after.tasks)[after.tasks[2].id] ?? "1.3"))
        #expect(skip == nil)
        #expect(try await ops.board(of: swarm.id).tasks.count == after.tasks.count - 1)
        _ = try await ops.pauseSwarm(swarm.id, now: now)
        #expect(await backend.apply(.resume) == nil)
        #expect(try await ops.board(of: swarm.id).swarm.status != .paused)
    }

    @Test func aTaskThatHasAWorkerIsNeverChanged() async throws {
        let (ops, backend, swarm) = try await rig()
        var run = try await ops.board(of: swarm.id).swarm
        let first = try #require(try await ops.board(of: swarm.id).tasks.first)
        run.workers = [SwarmWorker(
            id: "w1", task: first.id, owner: GoalItem.Owner(agent: "claude"), host: "s", repo: "o/r", branch: "b",
            base: "main", worktree: "/w", startedAt: now
        )]
        let number = try await SwarmPlan.numbers(ops.board(of: swarm.id).tasks)[first.id] ?? "1.1"
        let live = SwarmLeadBackend(
            ops: ops, goal: run.goal, swarm: run.id, leadSession: "lead-1", facts: { .init(done: [first.id]) },
            now: { now }
        )
        let refusal = await live.apply(.skipTask(number))
        #expect(refusal?.contains("has started") == true)
    }

    @Test func thePulseCountsDoneTasksSpendAndTheLeadsOwnCost() async throws {
        let (ops, _, swarm) = try await rig()
        let tasks = try await ops.board(of: swarm.id).tasks
        let backend = SwarmLeadBackend(
            ops: ops, goal: swarm.goal, swarm: swarm.id, leadSession: "lead-1",
            facts: { .init(done: [tasks[0].id], barsMet: 1, barsTotal: 2, leadSpend: 0.4) }, now: { now }
        )
        let pulse = try #require(await backend.pulse())
        #expect(pulse.done == 1 && pulse.total == 3 && pulse.barsMet == 1 && pulse.barsTotal == 2)
        #expect(abs(pulse.spend - 0.4) < 0.0001, "no workers yet: the lead's line alone")
        #expect(pulse.finishHours != nil)
    }

    @Test func theStateBlockSaysWhatRunsAndWhatWaits() async throws {
        let (_, backend, _) = try await rig()
        _ = await backend.call(.ask, ["question": "Q?", "options": ["a"]])
        let block = await backend.stateBlock()
        #expect(block.contains("0 of 3 parts done") && block.contains("1 question(s) waiting"))
        #expect(block.contains("spend $0.00"))
        let missing = await backend.call(.answer, ["question": 99])
        #expect(missing.isError)
    }

    @Test func triggersCarryWorkersNotesToTheLeadWithTheirTaskNumber() async throws {
        let (ops, backend, swarm) = try await rig()
        let tasks = try await ops.board(of: swarm.id).tasks
        _ = try await ops.note(swarm: swarm.id, from: .task(tasks[0].id), text: "snag", actor: .agent, now: now)
        let found = await backend.triggers(after: 0)
        #expect(found.map(\.trigger) == [.workerNote(from: "task 1.1", text: "snag")])
        let high = try #require(found.last?.row)
        #expect(await backend.triggers(after: high).isEmpty)
    }
}
