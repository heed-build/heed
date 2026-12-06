import HeedCore

/// The lead's chat in the fake world: invented work on an invented docs toolkit (`SwarmFixtures`' anchors goal). The
/// numbers on the status card and the confirm chip are what heed would count; the words are what a lead would say.
enum RunningGoalFeed {
    static func items(_ shot: AppModel.RunningGoalShot) -> [LeadItem] {
        var items: [LeadItem] = [
            .line("PR #2837 opened for part 2"),
            .line("PR #2836 opened for part 1"),
            .line("Part 2 done, PR #2837 merged"),
            .line("pa started part 4, cross-link validator"),
            .status(
                since: "Parts 1 and 2 finished; PRs #2836 and #2837 merged.", next: "Parts 3, 4 and 5 are running now.",
                deltas: [
                    "parts 0 to 1 of 8", "bars 0 to 1 of 4", "finish sooner by 3 h, about 16 h away",
                    "spend $4.00 to $5.00",
                ]
            ),
            .line("Part 1 done, PR #2836 merged"),
            .line("ef started part 3, anchor ids from heading text"),
            .line("hu started part 5, validator in ci"),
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
        case .stalled, .paused, .done, .lost, .terminal:
            break
        default:
            items.append(.approval(
                id: "fixture-ask",
                text: "ef asks to run `mise run docs` in part 3's worktree",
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
            items
                .append(
                    .agent("Every done-when line is met. I wrote what was built, what was decided and what is left.")
                )
        }
        return items
    }
}
