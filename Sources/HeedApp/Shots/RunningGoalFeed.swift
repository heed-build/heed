import Foundation
import HeedCore

/// The lead's chat in the fake world: invented work on an invented docs toolkit (`SwarmFixtures`' anchors goal). The
/// numbers on the status card and the confirm chip are what heed would count; the words are what a lead would say.
enum RunningGoalFeed {
    static func items(_ shot: AppModel.RunningGoalShot) -> [LeadItem] {
        var items: [LeadItem] = [
            .line("PR #2836 opened for part 1"),
            .line("Part 1 done, PR #2836 merged"),
            .line("Codex started part 3, anchor ids from heading text"),
            .status(
                since: "Part 1 finished; PR #2836 merged.", next: "Parts 2 and 3 are running now.",
                deltas: [
                    "parts 0 to 1 of 4", "bars 3 to 4 of 7", "finish sooner by 3 h, about 16 h away",
                    "spend $4.00 to $5.00",
                ]
            ),
            .line("Claude started part 2, redirects for moved pages"),
        ]
        switch shot {
        case .proposal:
            items.append(.user("Add a task: check the redirect rules against the real site map"))
            items.append(.agent("Added as a proposal. It runs after part 4 and does not touch the parts at work."))
            items.append(.proposal(LeadProposal(
                id: 1, change: .addTask(title: "Check redirects against the site map", minutes: 90, after: []),
                why: "It needs the validator from part 4, so it starts when that merges.",
                preview: ImpactPreview(
                    refusal: nil, hoursBefore: 16, hoursAfter: 17.5, spendDelta: 1.2, asksYou: []
                )
            )))
        case .stalled, .paused, .done, .lost, .terminal, .attach:
            break
        default:
            items.append(.approval(
                id: "fixture-ask",
                text: "Codex asks to run mise run docs in part 3's worktree",
                state: "waiting"
            ))
            items.append(.question(LeadQuestion(
                id: 1,
                text: "One decision for you. When a heading is removed, should its old anchor **redirect to the "
                    + "parent page** or **fail the build**? I suggest redirecting: it keeps links alive. Part 4 "
                    + "uses the answer; the rest keeps running.",
                options: ["Redirect to the parent", "Fail the build"]
            )))
        }
        if shot == .done {
            // The last report says it is over, as the card under it does.
            items = [
                .line("PR #2836 opened for part 1"), .line("Part 1 done, PR #2836 merged"),
                .line("Codex started part 3, anchor ids from heading text"),
                .line("Part 4 done, PR #2841 merged"),
                .status(
                    since: "Parts 2 to 4 finished; PRs #2839 to #2841 merged.",
                    next: "Nothing is running. The summary is written.",
                    deltas: ["parts 1 to 4 of 4", "bars 4 to 7 of 7", "spend $5.00 to $11.00"]
                ),
            ]
        }
        return items
    }

    /// What the two workers at work have done, as heed records it: their tool calls and the files their worktrees
    /// changed, by task.
    static func activity(now: Date) -> [String: [SwarmActivityLine]] {
        func call(_ minutes: Double, _ tool: String, _ input: String, error: Bool = false) -> SwarmActivityLine {
            SwarmActivityLine(
                at: now.addingTimeInterval(-minutes * 60),
                kind: .tool(ToolCall(tool: tool, input: input, error: error, digest: error ? "1 test failed" : nil))
            )
        }
        func files(_ minutes: Double, _ names: [String], _ added: Int, _ removed: Int) -> SwarmActivityLine {
            SwarmActivityLine(
                at: now.addingTimeInterval(-minutes * 60),
                kind: .files(FileActivity(files: names, insertions: added, deletions: removed))
            )
        }
        let speed = "\(SwarmFixtures.anchors)/validator-speed"
        let sample = "\(SwarmFixtures.anchors)/sample-site"
        return [
            speed: [
                call(38, "Read", "src/validate.ts"), call(31, "Edit", "src/validate.ts"),
                call(19, "Bash", "dotnet test --filter Validator", error: true), call(14, "Edit", "src/cache.ts"),
                call(6, "Bash", "dotnet test --filter Validator"),
                call(2, "Edit", "tests/10k-pages.fixture.ts"),
                files(1, ["src/validate.ts", "src/cache.ts", "tests/10k-pages.fixture.ts"], 118, 27),
            ],
            sample: [call(12, "Read", "sample-site/README.md"), call(4, "Edit", "sample-site/moved/a.md")],
        ]
    }
}
