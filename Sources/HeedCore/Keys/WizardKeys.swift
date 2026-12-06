/// The new-goal wizard's commands and key scopes, kept together so the wizard's keys read in one place. `Commands.all`
/// and `DefaultKeys.scoped` take them in. The wizard has three stages (Plan, Done when, Getting it done); each has a
/// scope, and the keys every stage shares come first.
public enum WizardKeys {
    public static let commands: [CommandSpec] = [
        .init(
            "goal.wizard",
            "Goals: walk the goal through the new-goal wizard (plan, done when, getting it done); where it was left, "
                + "it resumes",
            .views, arguments: "[goal]"
        ),
        .init(
            "goal.tldr", "the goal's TL;DR: each step's summary, what is settled, what is still open (toggle)", .views
        ),
        .init("wizard.leave", "wizard: back to the goals; it keeps its place", .selection),
        .init(
            "wizard.discard",
            "wizard: discard this goal: deleted for good when nothing is attached to it, else archived (a in the "
                + "Goals list brings it back); asks first",
            .selection
        ),
        .init(
            "wizard.next",
            "wizard: on to the next stage (the prompt's Continue; with `anyway`, Start anyway while the bars are not "
                + "met); on Getting it done, the same as go.start",
            .selection, arguments: "[anyway]"
        ),
        .init(
            "wizard.keep", "wizard: keep planning: another round with the planner (the prompt's Keep planning)",
            .selection
        ),
        .init(
            "wizard.step",
            "wizard: show a stage already reached (prev, next, plan, done or go)",
            .selection,
            arguments: "<stage>"
        ),
        .init(
            "wizard.row", "wizard: the plan item or done-when line below (1) or above (-1)", .move,
            arguments: "<delta>"
        ),
        .init(
            "wizard.pick",
            "wizard: answer the planner's question with option n; on Done when, highlight replacement n",
            .selection, arguments: "<n>"
        ),
        .init("wizard.answer", "wizard: type to the planner", .selection),
        .init("wizard.expand", "wizard: Plan: open the item under the cursor, or fold it (again)", .selection),
        .init("wizard.raw", "wizard: Plan: read the full plan as it is written (toggle)", .selection),
        .init(
            "wizard.invite",
            "wizard: Plan: invite a reviewer (the picker; with a name, that one; at most three)", .selection,
            arguments: "[reviewer]"
        ),
        .init("wizard.invite.pick", "wizard: invite the reviewer under the cursor in the picker", .selection),
        .init("wizard.add", "wizard: Done when: add a line (type it; ↩ adds it)", .selection),
        .init("wizard.edit", "wizard: Done when: change the line under the cursor", .selection),
        .init("wizard.remove", "wizard: Done when: remove the line under the cursor", .selection),
        .init("wizard.use", "wizard: Done when: use the highlighted replacement for the line", .selection),
        .init(
            "wizard.define",
            "wizard: Done when: an agent reads the repo and proposes a check for the line", .selection,
            arguments: "[n]"
        ),
        .init(
            "go.row",
            "Getting it done: the row below (1) or above (-1): how granular, max budget, autonomy, Track on GitHub",
            .move, arguments: "<delta|row>"
        ),
        .init(
            "go.step", "Getting it done: the row's next (1) or previous (-1) notch; Track on GitHub flips",
            .selection, arguments: "<delta>"
        ),
        .init(
            "go.pick",
            "Getting it done: notch or dollars n on the row under the cursor",
            .selection,
            arguments: "<n>"
        ),
        .init(
            "go.part", "Getting it done: the part under the cursor on the board: next, prev or its number",
            .selection, arguments: "<next|prev|n>"
        ),
        .init(
            "go.pin",
            "Getting it done: the selected part on the next agent who could do it (with a name, that agent); it stays "
                + "there", .selection, arguments: "[agent]"
        ),
        .init("go.unpin", "Getting it done: the selected part back to where heed put it", .selection),
        .init(
            "go.tracker", "Getting it done: Track on GitHub: the tracker repo, typed as org/name", .selection,
            arguments: "[org/name]"
        ),
        .init("go.sub", "Getting it done: Track on GitHub: a sub-issue for each part, or none", .selection),
        .init(
            "go.lead", "Getting it done: take the lead tier the plan's complexity suggests (again: back)", .selection
        ),
        .init(
            "go.start",
            "Getting it done: Get it done: the split becomes the swarm's approved plan, the agents start, the goal's "
                + "page shows",
            .selection
        ),
        .init("go.save", "Getting it done: save it, start later; the wizard waits here", .selection),
        .init(
            "wizard.handoff.edit",
            "wizard: Plan: edit the session's handoff, which is GOAL.md's Handoff section (the wizard waits)",
            .selection
        ),
        .init("tldr.copy", "TL;DR: copy it as markdown", .selection),
        .init("tldr.act", "TL;DR: do the first open point's action", .selection),
    ] + SplitKeys.commands

    /// Keys every stage shares: ⌘↩ on, H L between the stages reached, j k rows, T the TL;DR, D discards the goal, ⎋
    /// out.
    static let shared: [(String, String)] = [
        ("<D-CR>", "wizard.next"), ("H", "wizard.step prev"), ("L", "wizard.step next"),
        ("j", "wizard.row 1"), ("k", "wizard.row -1"), ("<Down>", "wizard.row 1"), ("<Up>", "wizard.row -1"),
        ("T", "goal.tldr"), ("<Esc>", "wizard.leave"),
        ("D", "wizard.discard"),
    ]

    public static let scopes = [
        "wizardplan",
        "wizardraw",
        "wizarddone",
        "wizardgo",
        "wizardinvite",
        "tldr",
    ] + SplitKeys.scopes

    public static let scoped: [String: [(String, String)]] = [
        // Plan: 1…9 pick the planner's option, i types to it, ↩ opens an item, r reads the plan as written, + invites a
        // reviewer, I keeps planning, ⌘↩ goes on.
        "wizardplan": shared + [
            ("i", "wizard.answer"), ("e", "wizard.handoff.edit"), ("<CR>", "wizard.expand"), ("r", "wizard.raw"),
            ("+", "wizard.invite"), ("I", "wizard.keep"),
        ] + (1 ... 9).map { ("\($0)", "wizard.pick \($0)") },
        // The plan as written: ⎋ or r closes it.
        "wizardraw": [("r", "wizard.raw"), ("<Esc>", "wizard.raw"), ("T", "goal.tldr"), ("D", "wizard.discard")],
        // Done when: j k lines, i types to the planner, a adds a line, e changes one, x removes it, 1 2 3 a
        // replacement,
        // ↩ uses it, d defines it with an agent, ⌘↩ goes on.
        "wizarddone": shared + [
            ("i", "wizard.answer"), ("a", "wizard.add"), ("e", "wizard.edit"), ("x", "wizard.remove"),
            ("<CR>", "wizard.use"), ("d", "wizard.define"),
        ] + (1 ... 3).map { ("\($0)", "wizard.pick \($0)") },
        // Getting it done: j k rows, h l the row's notch, 1…5 a notch, J K the part on the board (p pins it, u lets it
        // go), t the tracker, s sub-issues, w the lead tier, ⌘↩ gets it
        // done, S saves for later.
        "wizardgo": [
            ("<D-CR>", "go.start"), ("H", "wizard.step prev"), ("L", "wizard.step next"), ("T", "goal.tldr"),
            ("<Esc>", "wizard.leave"), ("D", "wizard.discard"), ("j", "go.row 1"), ("k", "go.row -1"),
            ("<Down>", "go.row 1"), ("<Up>", "go.row -1"), ("h", "go.step -1"), ("l", "go.step 1"),
            ("<Left>", "go.step -1"), ("<Right>", "go.step 1"), ("S", "go.save"), ("J", "go.part next"),
            ("K", "go.part prev"), ("p", "go.pin"), ("u", "go.unpin"), ("t", "go.tracker"), ("s", "go.sub"),
            ("w", "go.lead"),
        ] + (1 ... 5).map { ("\($0)", "go.pick \($0)") },
        // The reviewer picker: j k, ↩ invites, ⎋ closes.
        "wizardinvite": [
            ("j", "wizard.row 1"), ("k", "wizard.row -1"), ("<Down>", "wizard.row 1"), ("<Up>", "wizard.row -1"),
            ("<CR>", "wizard.invite.pick"), ("<Esc>", "wizard.invite"),
        ],
        // The TL;DR: y copies it as markdown, d does the first open point, T or ⎋ closes.
        "tldr": [("y", "tldr.copy"), ("d", "tldr.act"), ("T", "goal.tldr"), ("<Esc>", "goal.tldr"), ("q", "goal.tldr")],
    ].merging(SplitKeys.scoped) { own, _ in own }
}
