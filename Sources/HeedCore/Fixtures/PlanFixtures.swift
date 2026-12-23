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
}
