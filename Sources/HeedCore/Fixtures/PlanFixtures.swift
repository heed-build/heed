import Foundation

public extension Fixtures {
    /// Plans in the fake world: the cross-link validator is on its fourth step and waits for you to allow it;
    /// the anchors fix is partway through its list.
    static func agentPlans(now: Date) -> [String: AgentPlan] {
        func step(
            _ id: Int, _ title: String, _ state: PlanStepState, links: [PlanLink] = [], needsYou: Bool = false
        ) -> PlanStep {
            PlanStep(
                id: id, title: title, state: state, needsYou: needsYou, links: links,
                firstSeen: now.addingTimeInterval(-3600),
                startedAt: state == .next ? nil : now.addingTimeInterval(-1800),
                doneAt: state == .done ? now.addingTimeInterval(-900) : nil,
                needsYouAt: needsYou ? now.addingTimeInterval(-120) : nil
            )
        }
        let validator = AgentPlan(
            session: "s2", org: "acme", agent: "claude", source: PlanSource.todoWrite,
            createdAt: now.addingTimeInterval(-3600), updatedAt: now.addingTimeInterval(-300),
            steps: [
                step(0, "Read the assembly docs layout", .done),
                step(1, "Write AssemblyLinks.cs", .done),
                step(2, "Open a draft PR", .done, links: [PlanLink(kind: .pull, ref: "acme/docs-toolkit#2838")]),
                step(3, "Run dotnet publish", .current, needsYou: true),
                step(4, "Update the docs index", .next),
                step(5, "Mark the PR ready", .next),
            ]
        )
        let anchors = AgentPlan(
            session: "s1", org: "acme", agent: "claude", source: PlanSource.todoWrite,
            createdAt: now.addingTimeInterval(-3600), updatedAt: now.addingTimeInterval(-600),
            steps: [
                step(0, "List redirect targets without a heading", .done),
                step(1, "Fix the anchors in redirects.yml", .done),
                step(2, "Run the docs tests", .current),
                step(3, "Open the PR", .next),
            ]
        )
        return ["s1": anchors, "s2": validator]
    }

    /// A long plan with headings, inline code and wrapped lines, for the pane's shots (`HEED_FIXTURE_PLAN_KIND`):
    /// `progress` is how many steps are done (the next is current), `.max` for all.
    static func longPlan(session: String, done progress: Int, now: Date) -> AgentPlan {
        let titles = [
            "`SessionTokens`, a new singleton in `src/api/Service/Sessions/`:",
            "Request and event contract:",
            "Endpoint (`MapSessionEndpoint`): when `SessionId` is set and `Matches` is false, return 403 through `Problems.Problem` with a new problem type `session-token-required`.",
            "Gateway: no change to who mints the id; it still mints one when the request carries none, and `StreamTransformer.Process` adds `tokens.Issue(id)` to the start event.",
            "Builder: the editor mints the id. `BuilderTransformer` maps `session_set` to a start event with `tokens.Issue(sessionId)`.",
            "Inject `SessionTokens` into both transformers and register it in `ServicesExtension.AddServices`.",
            "Frontend, both clients:",
            "Contract docs: `OpenApi/Examples.cs` (the token in the stream example), `docs/data/api.md` (the new error type section).",
            "Ids stay in telemetry and logs: they are plain handles now. The token is never logged or tagged.",
        ]
        let finished = min(progress, titles.count)
        let steps = titles.enumerated().map { index, title -> PlanStep in
            let state: PlanStepState = index < finished ? .done : index == finished ? .current : .next
            return PlanStep(
                id: index, title: title, state: state,
                links: index == 2 && state == .done ? [PlanLink(kind: .pull, ref: "acme/api#412")] : [],
                firstSeen: now.addingTimeInterval(-3600),
                startedAt: state == .next ? nil : now.addingTimeInterval(-1800),
                doneAt: state == .done ? now.addingTimeInterval(-900) : nil
            )
        }
        return AgentPlan(
            session: session, org: "acme", agent: "claude", source: PlanSource.exitPlanMode,
            createdAt: now.addingTimeInterval(-3600), updatedAt: now.addingTimeInterval(-300), steps: steps
        )
    }
}
