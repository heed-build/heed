import Foundation
@testable import HeedCore
import Testing

/// The payloads are built from what Claude Code documents for `TodoWrite` and `ExitPlanMode`; the real shape is still
/// to be confirmed (`PlanCapture.shape` is what the log says on first sight), so every read must survive a miss.
struct PlanCaptureTests {
    private func todoInput(_ todos: [[String: Any]]) -> [String: Any] {
        ["tool_name": "TodoWrite", "tool_input": ["todos": todos]]
    }

    @Test func todoWriteReadsContentAndStatus() throws {
        let report = try #require(PlanCapture.todoWrite(todoInput([
            ["content": "Read the parser", "status": "completed", "activeForm": "Reading the parser"],
            ["content": "Write the test", "status": "in_progress", "activeForm": "Writing the test"],
            ["content": "Open the PR", "status": "pending", "activeForm": "Opening the PR"],
        ])))
        #expect(report.source == PlanSource.todoWrite)
        #expect(report.steps.map(\.title) == ["Read the parser", "Write the test", "Open the PR"])
        #expect(report.steps.map(\.state) == [.done, .current, .next])
    }

    @Test func todoWriteIgnoresWhatItDoesNotKnow() throws {
        let report = try #require(PlanCapture.todoWrite(todoInput([
            ["content": "Kept", "status": "somethingNew", "extra": 4, "id": "x"],
            ["status": "pending"],
            ["content": "  ", "status": "pending"],
            ["activeForm": "Only the active form"],
        ])))
        #expect(report.steps.map(\.title) == ["Kept", "Only the active form"])
        #expect(report.steps.map(\.state) == [.next, .next])
    }

    @Test func aPayloadThatIsNoPlanIsNothing() {
        let inputs: [[String: Any]] = [
            [String: Any](),
            ["tool_name": "TodoWrite"],
            ["tool_name": "TodoWrite", "tool_input": "not json"],
            ["tool_name": "TodoWrite", "tool_input": ["todos": "none"]],
            ["tool_name": "TodoWrite", "tool_input": ["todos": [1, "two", NSNull()]]],
            ["tool_name": "TodoWrite", "tool_input": ["todos": [Any]()]],
            ["tool_name": "Bash", "tool_input": ["todos": [["content": "x"]]]],
            ["tool_name": 7, "tool_input": 8],
        ]
        for input in inputs {
            #expect(PlanCapture.todoWrite(input) == nil, "\(input)")
        }
    }

    @Test func aToolInputSentAsAJSONStringIsRead() throws {
        let json = #"{"todos":[{"content":"One","status":"pending"}]}"#
        let report = try #require(PlanCapture.todoWrite(["tool_name": "TodoWrite", "tool_input": json]))
        #expect(report.steps.map(\.title) == ["One"])
    }

    @Test func aLongListAndALongStepAreCapped() throws {
        let todos = (0 ..< 200).map { ["content": String(repeating: "x", count: 1000) + "\($0)", "status": "pending"] }
        let report = try #require(PlanCapture.todoWrite(todoInput(todos)))
        #expect(report.steps.count == PlanCapture.maxSteps)
        #expect(report.steps.allSatisfy { $0.title.count <= PlanCapture.maxTitle })
    }

    @Test func aStepIsItsFirstLine() throws {
        let report = try #require(PlanCapture.todoWrite(todoInput([[
            "content": "First\nsecond line",
            "status": "pending",
        ]])))
        #expect(report.steps.map(\.title) == ["First"])
    }

    // MARK: ExitPlanMode

    private func exit(_ plan: Any) -> [String: Any] { ["tool_name": "ExitPlanMode", "tool_input": ["plan": plan]] }

    @Test func aNumberedPlanIsItsSteps() throws {
        let report = try #require(PlanCapture.exitPlanMode(exit("""
        # Plan

        ## Context
        - why we do it
        - another reason

        ## Steps
        1. **Add the model**
        2. Write the store
           - a detail of two
        3. [x] Done already
        ```
        4. not a step
        ```

        ## Verify
        - run the tests
        """)))
        #expect(report.source == PlanSource.exitPlanMode)
        #expect(report.steps.map(\.title) == ["Add the model", "Write the store", "Done already"])
        #expect(report.steps.map(\.state) == [.next, .next, .done])
    }

    @Test func aPlanWithOnlyBulletsUsesThem() throws {
        let report = try #require(PlanCapture.exitPlanMode(exit("- one\n* two\n  - nested\n+ [ ] three")))
        #expect(report.steps.map(\.title) == ["one", "two", "three"])
    }

    @Test func aPlanWithoutStepsIsNothing() {
        let inputs: [[String: Any]] = [
            exit("no list at all"), exit(5), exit(""), ["tool_name": "ExitPlanMode"],
            ["tool_name": "ExitPlanMode", "tool_input": 3],
        ]
        for input in inputs {
            #expect(PlanCapture.exitPlanMode(input) == nil, "\(input)")
        }
    }

    // MARK: The shape in the log

    @Test func theShapeNamesKeysAndKindsNeverValues() throws {
        let report = try #require(PlanCapture.todoWrite(todoInput([
            ["content": "secret customer name", "status": "pending", "activeForm": "x", "n": 3, "ok": true],
        ])))
        let shape = try #require(report.shape)
        #expect(shape == "{todos:[{activeForm:string,content:string,n:number,ok:bool,status:string}]x1}")
        #expect(!shape.contains("secret"))
    }

    // MARK: The hooks

    @Test func claudesHooksCarryThePlan() throws {
        let post = AgentIntegration.claudeHook(
            event: "PostToolUse", input: todoInput([["content": "A", "status": "in_progress"]])
        )
        let plans = post.compactMap { kind -> PlanReport? in
            if case let .plan(report) = kind { report } else { nil }
        }
        #expect(plans.map(\.source) == [PlanSource.todoWrite])
        #expect(post.contains(.state(.working, reason: "TodoWrite")))

        let pre = AgentIntegration.claudeHook(event: "PreToolUse", input: exit("1. Do it"))
        #expect(pre.contains(.state(.asking, reason: "plan to approve")))
        #expect(pre.contains { if case .plan = $0 { true } else { false } })
    }

    @Test func aSubagentsTodosAreNotTheSessionsPlan() {
        var input = todoInput([["content": "A", "status": "pending"]])
        input["agent_id"] = "sub-1"
        let kinds = AgentIntegration.claudeHook(event: "PostToolUse", input: input)
        #expect(!kinds.contains { if case .plan = $0 { true } else { false } })
    }

    @Test func aMessageWithAPlanSurvivesTheSocket() throws {
        let report = PlanReport(source: PlanSource.todoWrite, steps: [.init(title: "A", state: .current)], shape: "{}")
        let message = HookMessage(session: "s", kind: .plan(report))
        #expect(try HookMessage.decode(line: message.encodedLine()).kind == .plan(report))
    }
}
