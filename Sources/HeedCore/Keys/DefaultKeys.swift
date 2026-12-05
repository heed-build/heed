/// The default bindings, per mode, in the same notation as `[keys.<mode>]` in config.toml. Config entries are laid over
/// these; `"gC" = ""` unbinds a default.
public enum DefaultKeys {
    /// INSERT's way out. Configurable as `insert_escape` because `<C-\>` is also SIGQUIT in a terminal.
    public static let insertEscape = "<C-\\>"

    public static let normal: [(String, String)] = [
        ("j", "row.next"), ("k", "row.prev"), ("<Down>", "row.next"), ("<Up>", "row.prev"),
        ("gg", "row.first"), ("G", "row.last"), ("/", "session.filter"),
        ("<C-d>", "row.halfpage.down"), ("<C-u>", "row.halfpage.up"), ("}", "group.next"), ("{", "group.prev"),
        ("h", "pane.left"), ("l", "pane.right"),
        ("o", "work.start"), ("O", "work.again"), ("gc", "chat.new"), ("gA", "agent.switch"), (
            "ga",
            "session.attention"
        ),
        ("gZ", "summary"),
        (
            "zz",
            "session.park"
        ),
        ("x", "session.close"), ("m", "session.pin"), ("''", "session.back"),
        ("'1", "pin.jump 1"), ("'2", "pin.jump 2"), ("'3", "pin.jump 3"), ("'4", "pin.jump 4"), ("'5", "pin.jump 5"),
        ("'6", "pin.jump 6"), ("'7", "pin.jump 7"), ("'8", "pin.jump 8"), ("'9", "pin.jump 9"),
        ("gN", "asks.focus"), ("gG", "view.goals"), ("'g", "goal.jump"), ("gP", "goal.promote"), ("gL", "panel.ask"),
        ("ge", "helpers.loose"),
        ("gh", "view.insights"), ("gw", "view.autopilot"), ("gM", "merge.queue"), (
            "gH",
            "host.open"
        ),
        (
            "@",
            "host.filter"
        ),
        ("<C-w>v", "pane.split.right"), ("<C-w>s", "pane.split.below"), ("<C-w>z", "pane.zoom"),
        ("<C-w>q", "pane.close"), ("<C-w>h", "pane.left"), ("<C-w>l", "pane.right"), ("<C-w>j", "pane.down"),
        ("<C-w>k", "pane.up"), ("<C-w>c", "tab.close"),
        // Sizes as in vim: the focused pane grows or shrinks; = makes them all equal again.
        ("<C-w>>", "pane.wider"), ("<C-w><lt>", "pane.narrower"), ("<C-w>+", "pane.taller"),
        ("<C-w>-", "pane.shorter"), ("<C-w>=", "pane.equalize"),
        ("gt", "tab.next"), ("gT", "tab.prev"), ("gn", "tab.new"), ("!", "task.run"),
        ("g>", "tab.move.right"), ("g<lt>", "tab.move.left"),
        // A helper on the session's PR: watch it in a split, or take it over (the band over its panes says so).
        ("gW", "helper.watch"), ("gO", "helper.takeover"),
        ("gs", "view.sessions"), ("gF", "browse.foryou"), ("gb", "view.browse"), ("gr", "view.recall"),
        ("gl", "links.pick"), ("gI", "issue.add"), ("go", "overlay.item"), (
            "gd",
            "overlay.diff"
        ), ("gS", "pr.session"),
        ("<C-o>", "jump.back"), ("gB", "open.browser"), ("gR", "open.repo"), ("gU", "pr.track"), (
            "gC",
            "cleanup.run"
        ),
        ("gy", "approvals.open"), ("gX", "refresh.pulls"), ("gm", "notices.log"), ("gD", "notices.details"), (
            "gp",
            "worktree.menu"
        ),
        ("zI", "rowcard.show"), ("zP", "glance.pulls"), ("zB", "glance.repos"), ("gV", "rail.timeline"), (
            "gQ",
            "rail.pulls"
        ), (
            "gi",
            "rail.issues"
        ), ("gx", "rail.ports"), ("zy", "rail.pill"),
        ("zi", "inspector.toggle"), ("zs", "sidebar.toggle"), ("zl", "rail.toggle"), ("zt", "sidebar.titles"),
        // The pilot, the same keys everywhere: the PR under the cursor, the open PR, or the session's PRs.
        ("z?", "pilot.why"), ("zv", "pilot.reviewers"), ("gv", "pilot.run"), ("zx", "pilot.run.stop"),
        ("zw", "pilot.watch"), ("zg", "pilot.green"), ("zf", "pilot.green.now"), ("zm", "pilot.merge"), (
            "zM",
            "pilot.merge.now"
        ), (
            "zp",
            "pilot.pause"
        ), (
            "zr",
            "pilot.retry"
        ), (
            "<CR>",
            "open.reader"
        ),
        ("i", "mode.insert"), ("v", "mode.visual"), ("V", "mode.visual"), (":", "mode.command"),
        ("F", "mode.hint"), ("f", "mode.hint"),
        ("?", "overlay.help"), ("<D-/>", "overlay.help"), ("<Esc>", "overlay.close"),
        ("<D-,>", "settings.open"), ("<D-T>", "tutor"), ("<D-.>", "tutor.exit"),
    ]

    public static let visual: [(String, String)] = [
        ("j", "row.next"), ("k", "row.prev"), ("gg", "row.first"), ("G", "row.last"),
        ("<Space>", "select.toggle"), ("d", "select.remove"), ("m", "select.pin"), ("y", "select.copy"),
        ("o", "select.open"), ("zp", "pilot.pause"),
        // On the Sessions list: close and park what is selected, as they do in NORMAL (`m` pins, above).
        ("x", "session.close"), ("zz", "session.park"),
        ("<Esc>", "mode.normal"), ("?", "overlay.help"), ("<D-/>", "overlay.help"),
    ]

    public static let insert: [(String, String)] = [
        (insertEscape, "mode.normal"), ("<S-Esc>", "mode.normal"), ("<D-/>", "overlay.help"),
        ("<D-T>", "tutor"), ("<D-.>", "tutor.exit"),
    ]

    public static let command: [(String, String)] = [
        ("<Esc>", "mode.normal"), ("<CR>", "command.submit"), ("<Tab>", "command.complete"),
        ("<S-Tab>", "command.complete.prev"), ("<Down>", "command.complete"), ("<Up>", "command.complete.prev"),
        ("<D-/>", "overlay.help"),
    ]

    public static let hint: [(String, String)] = [
        ("<Esc>", "mode.normal"), ("<D-/>", "overlay.help"),
    ]

    /// Bindings that only apply in one view, keyed by view name.
    public static let scoped: [String: [(String, String)]] = [
        // ↩ on a session types into its agent; go, gB and gl still read or open its PRs and issues.
        "sessions": sessions,
        // The Runs card under the agent has the keys (⌃w j onto it): RUN, a named state over NORMAL. Only its own keys
        // sit here, not Sessions'. Zoom is `zo`, as in a helper's split: a bare `z` would hide every `zz`, `zi` and the
        // like,
        // and a view's key may not be the start of NORMAL's.
        // `x` closes the run's tab where it closes the session in NORMAL; the RUN pill tells them apart.
        "sessionsruns": runs,
        "sessionshelper": laid(helper, over: sessions),
        // gW with more than one helper on the session's PRs: their list over the helper line. j k move, ↩ watches
        // the row, gO takes it over, x takes a finished one off the line, ⎋ (or gW) closes it.
        "sessionshelpers": laid(menu + [("x", "helper.dismiss")], over: sessions),
        // gP on a session growing into a goal: Make it a goal's popover. ↩ or ⌘↩ makes it, x: not now
        // (the line goes for this session), ⎋ closes. While it waits for the agent's handoff, s starts without it.
        "sessionspromote": laid(
            [
                ("<CR>", "goal.promote.go"),
                ("<D-CR>", "goal.promote.go"),
                ("s", "goal.promote.skip"),
                ("x", "goal.promote.dismiss"),
                ("<Esc>", "goal.promote"),
            ],
            over: sessions
        ),
        // The getting-ready card while it asks or shows a failed step: y trusts and goes on, n goes on without, r runs
        // the failed step again, s shows what ran, ⎋ closes it.
        "sessionstoolchain": laid(
            [
                ("y", "toolchain.trust"), ("<CR>", "toolchain.start"), ("n", "toolchain.skip"),
                ("r", "toolchain.retry"), ("s", "toolchain.output"), ("<Esc>", "toolchain.dismiss"),
            ],
            over: sessions
        ),
        "repos": [
            ("o", "worktree.new"), ("r", "repo.scan"), ("dd", "select.remove"),
            ("<CR>", "select.open"), ("S", "setup.review"), ("M", "repo.setup"), ("T", "repo.toolchain"),
            // Worktrees, the second tab of a repo in Browse: ⇥ goes back to its issues, a adds or clones a repo, ]o and
            // [o move the rail's scope as in the issues.
            ("<Tab>", "browse.tab"), ("<S-Tab>", "browse.tab"), ("a", "repo.add"), ("<D-o>", "repo.reveal"),
            ("]o", "browse.scope.next"), ("[o", "browse.scope.prev"),
            // The worktree's dock: a shell in it, and it in Finder (not v: that is VISUAL).
            ("s", "select.shell"), ("R", "select.reveal"),
        ],
        // Insights › History: ↩ and a double-click reopen, as R does. e unfolds every event as its own line (the old
        // timeline); t r w K c narrow it by outcome, repo, where, kind and removed worktrees.
        "history": [
            ("R", "history.reopen"), ("<CR>", "history.reopen"),
            ("O", "history.again"),
            ("t", "history.outcome"), ("s", "history.sort"),
            ("e", "history.events"),
            ("r", "timeline.repo"), ("w", "timeline.where"), ("K", "timeline.kind"), ("c", "timeline.gone"),
            ("H", "history.list"), ("L", "history.ledger"), ("D", "history.dashboard"),
            ("M", "history.mindmap"), ("U", "history.standup"), ("T", "history.telemetry"), ("A", "history.audit"),
            ("C", "history.calls"),
        ],
        // Insights' ledger (L, :ledger); L again goes back to the dashboard.
        "ledger": [
            ("H", "history.list"), ("L", "history.ledger"), ("D", "history.dashboard"), ("M", "history.mindmap"), (
                "U",
                "history.standup"
            ),
            ("R", "history.reopen"), ("<CR>", "history.reopen"), ("S", "ledger.summarize"), ("E", "ledger.edit"),
            // Older and newer versions of the entry under the cursor.
            ("<lt>", "ledger.version.older"), (">", "ledger.version.newer"),
            ("T", "history.telemetry"), ("A", "history.audit"), ("C", "history.calls"),
        ],
        // Insights' dashboard (gh, D, :dashboard), where Insights opens: j k move through what shipped, ↩ reads its PR.
        "dashboard": [
            ("H", "history.list"), ("D", "history.dashboard"), ("L", "history.ledger"), ("M", "history.mindmap"), (
                "U",
                "history.standup"
            ),
            ("R", "history.reopen"), ("r", "dashboard.range"), ("T", "history.telemetry"), ("A", "history.audit"),
            ("C", "history.calls"),
        ],
        // Insights' standup reports (U, :standup); U again goes back to the dashboard.
        "standup": [
            ("H", "history.list"), ("U", "history.standup"), ("L", "history.ledger"), ("D", "history.dashboard"),
            ("M", "history.mindmap"), ("y", "standup.copy"), ("Y", "standup.copy.all"), ("t", "standup.question"),
            ("]o", "standup.org.next"), ("[o", "standup.org.prev"), ("S", "standup.run"), ("T", "history.telemetry"), (
                "A",
                "history.audit"
            ),
            ("C", "history.calls"),
        ],
        // Insights' OpenTelemetry (T, :telemetry): j k move through the spans, ↩ opens the span's session's trace; r a
        // p
        // m K narrow by range, agent, repo, model and kind, l stops and starts live updates; T again: the dashboard.
        "telemetry": [
            ("H", "history.list"), ("L", "history.ledger"), ("D", "history.dashboard"), ("M", "history.mindmap"),
            ("U", "history.standup"), ("T", "history.telemetry"), ("A", "history.audit"), ("<CR>", "telemetry.open"),
            ("C", "history.calls"), ("r", "telemetry.range"), ("a", "telemetry.agent"), ("p", "telemetry.repo"), (
                "m",
                "telemetry.model"
            ),
            ("K", "telemetry.kind"), ("l", "telemetry.live"), ("P", "telemetry.proxy.off"), (
                "x",
                "telemetry.banner.hide"
            ),
        ],
        // Insights' Audit (A, :audit): j k move through what heed and the agents did outside this Mac, ⇥ switches to
        // the grants and back, d takes back the grant under the cursor, ↩ goes to the action's session; A again: the
        // dashboard.
        "audit": [
            ("H", "history.list"), ("L", "history.ledger"), ("D", "history.dashboard"), ("M", "history.mindmap"),
            ("U", "history.standup"), ("T", "history.telemetry"), ("A", "history.audit"), ("<Tab>", "audit.grants"),
            ("C", "history.calls"), ("d", "audit.revoke"), ("<CR>", "audit.session"),
        ],
        // A session's trace (t on a session, :trace): j k turns, h l spans in the turn; t or ⎋ goes back.
        "trace": [
            ("j", "trace.turn.next"), ("k", "trace.turn.prev"), ("<Down>", "trace.turn.next"),
            ("<Up>", "trace.turn.prev"), ("h", "trace.span.prev"), ("l", "trace.span.next"),
            ("<Left>", "trace.span.prev"), ("<Right>", "trace.span.next"), ("t", "session.trace"),
            ("<Esc>", "session.trace"),
        ],
        // Insights' Mindmap (M, :mindmap): j k move among siblings, h l out and in; M again goes back to the dashboard.
        "mindmap": [
            ("H", "history.list"), ("M", "history.mindmap"), ("U", "history.standup"), ("L", "history.ledger"), (
                "D",
                "history.dashboard"
            ),
            ("h", "mindmap.out"), ("l", "mindmap.in"), ("-", "mindmap.less"), ("=", "mindmap.more"),
            ("]o", "mindmap.org.next"), ("[o", "mindmap.org.prev"), ("y", "mindmap.accept"), ("N", "mindmap.decline"), (
                "x",
                "mindmap.done"
            ),
            ("p", "mindmap.pin"), (">", "mindmap.nest"), ("<", "mindmap.lift"), ("r", "mindmap.rename"),
            ("m", "mindmap.move"), ("J", "mindmap.join"), ("S", "mindmap.name"), ("<CR>", "mindmap.open"),
            ("s", "mindmap.session"), ("]l", "mindmap.link.next"), ("[l", "mindmap.link.prev"),
            ("n", "mindmap.goal"), ("T", "history.telemetry"), ("A", "history.audit"),
            ("C", "history.calls"),
        ],
        // Goals (gG): j k move through the goals, ⇥ to what belongs to the one under the cursor, ↩ opens.
        "goals": goals,
        // A goal's page with a board (its overview, for a goal split into parts): h l j k move over the parts once one
        // is under the cursor (without one, they do what they do in the list), ↩ folds it out, s steers it, i answers
        // your next step (SplitKeys.page).
        "goalpage": laid(SplitKeys.page, over: goals),
        // A goal's board (B): h l columns, j k cards, H L move the card, a adds one (n as well: it is new there),
        // s or o starts work on it, D is done, - splits it.
        "goalboard": paneWith([
            ("a", "goal.item.add"), ("n", "goal.item.add"), ("H", "goal.item.move left"),
            ("L", "goal.item.move right"), ("h", "goal.item.column -1"), ("l", "goal.item.column 1"),
            ("s", "goal.item.work"), ("o", "goal.item.work"), ("<CR>", "goal.item.open"), ("D", "goal.item.done"),
            ("-", "goal.item.split"), ("<Tab>", ""), ("<S-Tab>", ""),
        ]),
        // A goal's GOAL.md (E): y n on the first change waiting, c rewords it, u takes back heed's last, w sharpens.
        "goaldoc": goalsWith([
            ("y", "goal.proposal.accept"), ("n", "goal.proposal.reject"), ("c", "goal.proposal.edit"),
            ("u", "goal.undo"), ("w", "goal.sharpen"),
        ]),
        // A goal's Reviewers (R): A accepts a risk, s starts a session to fix, c asks why, N spawns a reviewer, r has
        // them all look again, y says the goal's bars are right.
        "goalreviewers": paneWith([
            ("A", "review.accept"), ("s", "review.fix"), ("c", "review.why"), ("N", "reviewer.spawn"),
            ("r", "review.recheck"), ("y", "goal.bars.accept"),
        ]),
        // A goal's Personas (P): s spawns the persona as a session, c as a chat, N as a reviewer; e edits its file,
        // r works the list out again, p shares (publishes) the persona to the library.
        "goalpersonas": paneWith([
            ("s", "persona.session"), ("c", "persona.chat"), ("N", "persona.reviewer"), ("e", "persona.edit"),
            ("r", "persona.derive"), ("p", "persona.share"),
        ]),
        // A goal's Evaluations (X): s starts a session to fix the friction, A accepts it (as a risk in Reviewers), r
        // walks again, h l pick the lens.
        "goalevals": paneWith([
            ("s", "eval.fix"), ("A", "eval.accept"), ("r", "eval.rewalk"), ("h", "eval.lens -1"), ("l", "eval.lens 1"),
        ]),
        // A goal's swarm (S): e edits the task, a adds one, J K move it, x drops it, r asks the lead to re-plan, A
        // approves the plan, y n answer a change waiting (as in GOAL.md), 1…9 pick that option of the question under
        // the cursor (else the first open one) and i types an answer, d the version's whole diff, u restores it.
        "goalplan": paneWith([
            ("e", "swarm.task.edit"), ("a", "swarm.task.add"), ("J", "swarm.task.move 1"), ("K", "swarm.task.move -1"),
            ("x", "swarm.task.drop"), ("r", "swarm.replan"), ("A", "swarm.approve"), ("y", "swarm.accept"),
            ("n", "swarm.reject"), ("i", "swarm.answer"), ("d", "swarm.diff"), ("u", "swarm.restore"),
            // Once it runs: p pauses or resumes the task, t hands it to another agent, s goes to its worker's tab.
            ("p", "swarm.task.pause"), ("t", "swarm.task.swap"), ("s", "swarm.task.open"),
            // Landing: m shows the plan in merge order (again: by phase), b moves the task's stacked PR to its new
            // base once the PR it stacks on merged (heed does it on its own; b is for after gh refused).
            ("m", "swarm.order"), ("b", "swarm.land"),
            // Steering: c hands the question under the cursor to the controller, w shows the log by who decided, q
            // jumps between a question and its answer. 1…9 and i on an answered question answer it again: an
            // overrule.
            ("c", "swarm.controller"), ("w", "swarm.log.who"), ("q", "swarm.log.jump"),
            // Once it is done: F starts a follow-up swarm on the goal.
            ("F", "swarm.followup"),
        ] + (1 ... 9).map { ("\($0)", "swarm.answer.option \($0)") }),
        // A swarm's agents (W): j k move between workers, s or ↩ goes to its tab, p pauses its task, t swaps its agent;
        // on the right Needs you: 1…9 pick an option of the question under the cursor (its worker's, else the first
        // waiting), i types an answer, c asks the controller. Once the swarm is done, its summary on top (F starts a
        // follow-up) and the agents under it, as before.
        "goalagents": paneWith([
            ("s", "swarm.task.open"), ("<CR>", "swarm.task.open"), ("p", "swarm.task.pause"),
            ("t", "swarm.task.swap"), ("i", "swarm.answer"), ("c", "swarm.controller"), ("F", "swarm.followup"),
        ] + (1 ... 9).map { ("\($0)", "swarm.answer.option \($0)") }),
        // The swarm's map (T): h l between columns (the goal, then each phase), j k between the cards of one; s or ↩
        // goes to the card's worker, p pauses its task, t swaps its agent, e edits it in the plan.
        "goalmap": paneWith([
            ("h", "swarm.map.move h"), ("l", "swarm.map.move l"), ("j", "swarm.map.move j"),
            ("k", "swarm.map.move k"), ("<Left>", "swarm.map.move h"), ("<Right>", "swarm.map.move l"),
            ("<Down>", "swarm.map.move j"), ("<Up>", "swarm.map.move k"), ("s", "swarm.task.open"),
            ("<CR>", "swarm.task.open"), ("p", "swarm.task.pause"), ("t", "swarm.task.swap"),
            ("e", "swarm.task.edit"), ("F", "swarm.followup"), ("<Tab>", ""), ("<S-Tab>", ""),
        ]),
        // Goals › Unassigned (U): y n m i answer heed's asks (y on a suggested goal makes it), u undoes, g? shows or
        // hides how heed decides (? stays help, as everywhere).
        "unassigned": paneWith([
            ("y", "goal.ask.yes"), ("n", "goal.ask.no"), ("m", "goal.ask.move"), ("i", "goal.ask.ignore"),
            ("u", "goal.attach.undo"), ("g?", "goal.unassigned.how"), ("<Tab>", ""), ("<S-Tab>", ""),
        ]),
        // Insights' Calls, the call log (C, :log): inside it, its filters (c takes the caller under the cursor, p goes
        // through every caller in turn), and the other Insights views' capitals; C again goes back to the dashboard.
        "log": [
            ("t", "log.kind"), ("x", "log.failed"), ("s", "log.slow"), ("w", "log.writes"), ("c", "log.caller"),
            ("p", "log.callers"), ("a", "log.agent"), ("y", "log.copy"),
            ("H", "history.list"), ("L", "history.ledger"), ("D", "history.dashboard"), ("M", "history.mindmap"),
            ("U", "history.standup"), ("T", "history.telemetry"), ("A", "history.audit"), ("C", "history.calls"),
        ],
        "browse": browse,
        "browsebulk": laid(browseBulk, over: browse),
        // Browse's How we work tab: j k move over the notes and what is noticed, space switches a note on or off, e
        // edits
        // (↩ too; on a noticed one it adds it now), a writes a note, A adds a noticed one now, dd removes, + and -
        // change
        // after how many sessions heed adds one, t turns adding by itself on or off. ⇥ goes to the next tab.
        "notes": [
            ("<Space>", "notes.toggle"), ("e", "notes.edit"), ("<CR>", "notes.edit"), ("a", "notes.add"),
            ("A", "notes.addnow"), ("dd", "notes.remove"), ("+", "notes.more"), ("-", "notes.fewer"),
            ("t", "notes.auto"), ("<Tab>", "browse.tab"), ("<S-Tab>", "browse.tab"),
            ("]o", "browse.scope.next"), ("[o", "browse.scope.prev"),
        ],
        // A note's sheet, while keys are not typing its sentence: i types it (↩ or ⎋ done), e every agent, c only
        // Claude,
        // + lists the org's other repos and 1 to 9 read it in each, x removes the note, ↩ or ⎋ saves and closes.
        "notesedit": [
            ("i", "notes.sheet.edit"), ("e", "notes.sheet.every"), ("c", "notes.sheet.claude"),
            ("+", "notes.sheet.repos"), ("1", "notes.sheet.repo 1"), ("2", "notes.sheet.repo 2"),
            ("3", "notes.sheet.repo 3"), ("4", "notes.sheet.repo 4"), ("5", "notes.sheet.repo 5"),
            ("6", "notes.sheet.repo 6"), ("7", "notes.sheet.repo 7"), ("8", "notes.sheet.repo 8"),
            ("9", "notes.sheet.repo 9"), ("x", "notes.sheet.remove"), ("<CR>", "notes.sheet.done"),
            ("<Esc>", "notes.sheet.done"),
        ],
        // A helper's split, open under a session's panes (gW) or under Now's tiles: i tells it something, p pauses it,
        // zx
        // stops it, zo zooms it, ⎋ closes the split; y Y n answer what it asks; once done, ⌘↩ pushes and replies, P
        // pushes
        // only, X twice throws it away, gd shows its diff.
        "watchhelper": laid(helper, over: watch),
        // Sessions with one of Needs you's asks chosen (a goal's, a swarm's; j k go to it and on to the sessions): y n
        // m i answer it as in Goals > Unassigned, ↩ goes to its goal. The keys that act on a session do nothing here.
        "asks": asks,
        // Needs you with a swarm's question chosen: 1…9 pick an option, i types an answer, c asks the controller, A
        // makes your next answer the answer to similar questions too; y takes the controller's suggestion (n types
        // another). Everything else is the asks'.
        "swarmask": laid([
            ("i", "swarm.answer"), ("c", "swarm.controller"), ("A", "swarm.similar"),
        ] + (1 ... 9).map { ("\($0)", "swarm.answer.option \($0)") }, over: asks),
        "prs": [
            ("r", "github.sync"), ("<Space>", "select.toggle"),
        ],
        "watch": watch,
        // Autopilot's Can do (gw, C): h j k l between the cards, y turns the picked one on here, Y everywhere, ↩ shows
        // what it did (Done), S its Settings.
        "autopilot": [
            ("h", "autopilot.move h"), ("j", "autopilot.move j"), ("k", "autopilot.move k"), ("l", "autopilot.move l"),
            ("<Left>", "autopilot.move h"), ("<Down>", "autopilot.move j"), ("<Up>", "autopilot.move k"),
            ("<Right>", "autopilot.move l"), ("y", "autopilot.on"), ("Y", "autopilot.everywhere"),
            ("x", "autopilot.off"), ("<CR>", "autopilot.open"), ("S", "autopilot.settings"),
        ] + AutopilotTabs.keys,
        // A repo's Autopilot tab (gw with a repo picked): j k between the capabilities, y a x set the one under the
        // cursor to Auto, Ask or Off, Y turns it on in every repo, ↩ shows what it did here, S its Settings.
        "autopilotrepo": [
            ("j", "autopilot.move j"), ("k", "autopilot.move k"), ("<Down>", "autopilot.move j"),
            ("<Up>", "autopilot.move k"), ("y", "autopilot.on"), ("a", "autopilot.ask"), ("x", "autopilot.off"),
            ("Y", "autopilot.everywhere"), ("<CR>", "autopilot.open"), ("S", "autopilot.settings"),
        ] + AutopilotTabs.keys,
        // Autopilot's Where (W): h j k l between cells, y a x turn the one under the cursor on, ask first or off, ↩
        // opens the repo's tab, M sets up merging there, S the capability's Settings. The Default row sets what every
        // repo inherits.
        "where": [
            ("h", "autopilot.move h"), ("j", "autopilot.move j"), ("k", "autopilot.move k"), ("l", "autopilot.move l"),
            ("<Left>", "autopilot.move h"), ("<Down>", "autopilot.move j"), ("<Up>", "autopilot.move k"),
            ("<Right>", "autopilot.move l"), ("y", "autopilot.on"), ("a", "autopilot.ask"), ("x", "autopilot.off"),
            ("<CR>", "autopilot.open"), ("M", "repo.setup"), ("S", "autopilot.settings"),
        ] + AutopilotTabs.keys,
        // Autopilot's Done (D): j k move, ↩ opens the PR or session, t narrows to a capability, r to a repo, { } days.
        "done": [
            ("<CR>", "autopilot.open"), ("t", "autopilot.what"), ("r", "autopilot.repo"),
        ] + AutopilotTabs.keys,
        /// The diff overlay. ↩ writes a note on the line, as a double-click does.
        "diff": [
            ("n", "diff.hunk.next"), ("N", "diff.hunk.prev"), ("]f", "diff.file.next"), ("[f", "diff.file.prev"),
            ("<Tab>", "diff.scope.next"), ("<S-Tab>", "diff.scope.prev"), ("c", "diff.commit"), ("t", "diff.split"),
            ("]s", "diff.source.next"), ("[s", "diff.source.prev"), ("p", "diff.source.menu"), ("s", "diff.send"),
            ("a", "diff.ask"), ("A", "diff.ask.now"), ("y", "diff.copy"), ("e", "diff.edit"), ("<CR>", "diff.ask"),
            // Review threads of a pull request: next and previous open one, pick it for the agent, skip it.
            ("]t", "diff.thread.next"), ("[t", "diff.thread.prev"), ("<Space>", "diff.thread.pick"),
            ("x", "diff.thread.skip"), ("C", "pilot.copilot"), ("<Esc>", "overlay.close"),
        ],
        /// The issue reader.
        "issue": [("s", "items.start"), ("a", "items.add"), ("<Esc>", "overlay.close")],
        /// The PR reader.
        "pr": [
            ("C", "pilot.copilot"), ("S", "feedback.session"), ("<Esc>", "overlay.close"), ("r", "github.sync"),
        ],
        /// What agents ask permission for (gy): y n answer the selected one and move on (the next is selected), Y N
        /// all of them, r every read-only one, a always in this repo, t no with a reason, gS its session.
        "approvals": [
            ("j", "approvals.next"), ("k", "approvals.prev"), ("<Down>", "approvals.next"), ("<Up>", "approvals.prev"),
            ("y", "approvals.allow"), ("n", "approvals.deny"), ("Y", "approvals.allow.all"),
            ("N", "approvals.deny.all"), ("r", "approvals.allow.read"), ("a", "approvals.always"),
            ("t", "approvals.deny.reason"), ("gS", "approvals.session"), ("gy", "approvals.open"),
            ("<Esc>", "overlay.close"),
        ],
    ].merging(WizardKeys.scoped) { own, _ in own }.merging(PersonaKeys.scoped) { own, _ in own }
        .merging(RecallKeys.scoped) { own, _ in own }
        .merging(PanelKeys.scoped) { own, _ in own }.merging(HelperKeys.scoped) { own, _ in own }
        .merging(SettingsKeys.scoped) { own, _ in own }.merging(StatusKeys.scoped) { own, _ in own }
        .merging(RailKeys.scoped) { own, _ in own }.merging(GlanceKeys.scoped) { own, _ in own }
        .merging(SessionsMenuKeys.scoped) { own, _ in own }

    /// Autopilot's Now (N): the PRs heed works on, stalled first; h l move between the helpers' live tiles above
    /// them (↩ opens one in a split, j k go back to the PRs). A asks Copilot (C is Can do, as in every Autopilot
    /// view), R runs the PR's merge queue, ↩ reads the PR. zT trusts the bot heed suggests for the PR's repo's
    /// trusted_reviewers, zD stops suggesting it.
    static let watch: [(String, String)] = [
        ("r", "github.sync"), ("<Space>", "select.toggle"), ("R", "merge.run"), ("A", "pilot.copilot"),
        ("zT", "pilot.reviewers.trust"), ("zD", "pilot.reviewers.dismiss"),
        ("<CR>", "autopilot.open"), ("h", "helper.tile.prev"), ("l", "helper.tile.next"),
        ("<Left>", "helper.tile.prev"), ("<Right>", "helper.tile.next"),
    ] + AutopilotTabs.keys

    static let sessions: [(String, String)] = [
        // The note heed just added for you (the right rail's card): zn opens the repo's How we work, ze edits it, zu
        // takes it back, zN keeps it and hides the card.
        ("zn", "notes.open"), ("ze", "notes.card.edit"), ("zu", "notes.card.undo"), ("zN", "notes.card.dismiss"),
        // The call-out Undoes a decision: zk keeps the decision (the agent puts it back), zc is a change on purpose
        // (the decision gives way), zq a false alarm, zC the decision in full. zr was taken, and no key is the default.
        ("zk", "undoes.restore"), ("zc", "undoes.replace"), ("zq", "undoes.notrelated"), ("zC", "undoes.open"),
        ("dd", "session.delete"), ("Iw", "session.import"), ("Ip", "session.import.path"),
        ("Ia", "session.import.agent"),
        ("<CR>", "session.agent"), ("T", "sessions.sort"),
        // The banner over a session whose agent is not running: pick its conversation up, start over, or leave it.
        ("gu", "agent.resume"), ("gf", "agent.fresh"), ("gq", "agent.resume.dismiss"), ("gY", "agent.resume.copy"),
        // A session heed cannot hear: restart its agent in a pane with this run's token.
        ("gk", "session.reconnect"), ("zG", "sessions.group"), ("za", "sessions.fold"), (
            "zR",
            "sessions.rows"
        ),
        ("R", "session.rename"), ("K", "session.kind"), ("X", "sessions.close.ready"), ("t", "session.trace"),
    ]

    /// The Runs card (RUN): send the output to the agent, run again, stop, copy, zoom, the tabs, close, back.
    static let runs: [(String, String)] = [
        ("a", "taskrun.send"), ("r", "taskrun.again"), ("s", "taskrun.stop"), ("y", "taskrun.copy"),
        ("zo", "taskrun.zoom"), ("gt", "taskrun.next"), ("gT", "taskrun.prev"), ("x", "taskrun.close"),
        ("X", "taskrun.close.finished"), ("<C-x>", "taskrun.close.all"), ("<Esc>", "taskrun.leave"),
    ]

    /// A helper's split: steering, pausing, stopping, zooming and closing it; its permission asks; its close-out.
    static let helper: [(String, String)] = [
        ("i", "helper.steer"), ("p", "helper.pause"), ("zx", "helper.stop"), ("zo", "helper.zoom"),
        ("<Esc>", "helper.close"), ("y", "helper.allow"), ("Y", "helper.allow.always"), ("n", "helper.deny"),
        ("<D-CR>", "helper.push"), ("P", "helper.push.only"), ("X", "helper.throwaway"), ("gd", "helper.diff"),
    ]

    /// A small menu's keys: the session's helpers.
    static let menu: [(String, String)] = [
        ("j", "helper.menu.next"), ("k", "helper.menu.prev"), ("<Down>", "helper.menu.next"),
        ("<Up>", "helper.menu.prev"), ("<CR>", "helper.menu.pick"), ("<Esc>", "helper.menu.close"),
    ]

    /// Browse: the rail is ⌘K and `]o` `[o` (scopes) and `]q` `[q` (queries); the list is the usual j k, space, ↩ and
    /// /. U has heed read the items, F I C R send an agent at the one under the cursor (Fix, Implement, Chat, Review),
    /// t tells one in your own words; w narrows the list to the items with an agent on them, W to those a session was
    /// started from, O to those in a goal; N renames the saved query you are on.
    static let browse: [(String, String)] = [
        ("<Space>", "select.toggle"), ("<CR>", "browse.open"), ("<D-k>", "browse.scope"), ("gj", "browse.scope"), (
            "]o",
            "browse.scope.next"
        ),
        ("[o", "browse.scope.prev"), ("za", "browse.scope.toggle"), ("]q", "browse.query.next"), (
            "[q",
            "browse.query.prev"
        ),
        ("S", "browse.query.save"), ("e", "browse.older"), ("r", "browse.refresh"), ("T", "browse.sort"),
        ("/", "browse.filter.add"), ("x", "browse.filter.remove"), ("N", "browse.query.rename"),
        ("D", "browse.query.delete"), ("]Q", "browse.query.down"), ("[Q", "browse.query.up"),
        ("<D-f>", "session.filter"), ("U", "browse.read"), ("F", "browse.fix"), ("I", "browse.implement"),
        ("C", "browse.chat"), ("R", "browse.review"), ("t", "browse.tell"), ("w", "browse.agents"),
        ("W", "browse.from.sessions"), ("O", "browse.from.goals"),
        // An agent run in the reader: esc closes it (and removes its worktree), s keeps it as a session, i steers it
        // (↩ too); a drafted review is posted with P, changed with E or thrown away with X; the clone card clones
        // with ↩, only clones with c, changes the folder with d and is dismissed with esc.
        ("<Esc>", "browse.run.close"), ("s", "browse.run.keep"), ("i", "browse.run.steer"),
        ("P", "browse.run.review.post"), ("E", "browse.run.review.edit"), ("X", "browse.run.review.discard"),
        ("c", "browse.clone.only"), ("d", "browse.clone.folder"),
        // The repo's header: ⇥ the other tab (Worktrees), + adds or clones a repo, M sets up merging and green, ⌘O
        // shows
        // the folder in Finder (gR opens the repo on GitHub).
        ("<Tab>", "browse.tab"), ("<S-Tab>", "browse.tab"), ("+", "repo.add"), ("M", "repo.setup"),
        // For you: gF goes there (again: the next entry), Z is done with everything new.
        ("Z", "browse.seen.all"),
        ("<D-o>", "repo.reveal"),
        // Pick: space toggles, v a range (⎋ keeps it), a every item in the view, ⎋ clears.
        ("a", "browse.select.all"),
        // Copy: y the link (every picked one's, a line each), Y org/repo#number. gB opens it on GitHub, gR its repo.
        ("y", "browse.copy.link"), ("Y", "browse.copy.ref"),
    ]

    /// Browse with two items picked or more: the reader is the bulk panel. s is one session for all the picks, S one
    /// session per repo, G a goal from all; 1 labels, A assigns to you, c comments and x closes on GitHub (each after a
    /// confirm step). The agent verbs F I C R are for one item and say so. a is "all", so assigning is A.
    static let browseBulk: [(String, String)] = [
        ("s", "browse.bulk.session"), ("S", "browse.bulk.each"), ("G", "browse.bulk.goal"),
        ("1", "browse.bulk.label"), ("A", "browse.bulk.assign"), ("c", "browse.bulk.comment"),
        ("x", "browse.bulk.close"),
    ]

    static let asks: [(String, String)] = [
        ("y", "goal.ask.yes"), ("n", "goal.ask.no"), ("m", "goal.ask.move"), ("i", "goal.ask.ignore"),
        ("<CR>", "open.reader"), ("<Esc>", "asks.leave"),
        // What acts on the session under the cursor, which is not the one on screen.
        ("x", "asks.none"), ("zz", "asks.none"), ("gP", "asks.none"), ("gL", "asks.none"),
    ]

    /// Views whose own bindings work in VISUAL too, ahead of VISUAL's: in the diff, `a`, `A` and `y` act on the
    /// selected lines.
    /// The keys of Goals' list and overview: what acts on the goal, and what every view of Goals shares.
    static let goals: [(String, String)] = goalActions + goalShared + [("F", "swarm.followup")]

    /// Lowercase actions on the goal itself. They apply only where the goal is what you are on: the list, the overview
    /// and GOAL.md (where `y` is the first GOAL.md change's yes instead; on the list and overview it is the proposed
    /// source's). Every other pane binds the key to its own row's meaning or leaves it unbound, so a key never falls
    /// through to the goal (`a` in Reviewers does not archive it).
    public static let goalActions: [(String, String)] = [
        ("n", "goal.new"), ("e", "goal.edit"), ("a", "goal.archive"), ("x", "goal.detach"), ("w", "goal.sharpen"),
        ("u", "goal.attach.undo"), ("r", "review.recheck"), ("y", "goal.source.accept"),
    ]

    /// What every view of Goals shares: ↩ and ⇥, the GitHub mirror (M turns it on or off; Y and K answer a colleague's
    /// change: yes / keep heed's), and the capitals that switch the goal's pane.
    static let goalShared: [(String, String)] = [
        ("<CR>", "goal.open"), ("<Tab>", "goal.focus"), ("<S-Tab>", "goal.focus"),
        ("M", "goal.mirror"), ("Y", "goal.mirror.yes"), ("K", "goal.mirror.no"),
        // T: the goal's TL;DR, the same key as in the new-goal wizard.
        ("T", "goal.tldr"),
    ] + goalPanes

    /// Every view of Goals, by key scope: the list and overview, and each pane of a goal.
    public static let goalScopes = [
        "goals", "goalboard", "goaldoc", "goalreviewers", "goalpersonas", "goalevals", "goalplan", "goalagents",
        "goalmap", "unassigned", "goalpage",
    ]

    /// The capitals that switch a goal's pane. They work the same in every view of Goals, and no pane may bind one of
    /// them to an action of its own: `S` opens the swarm from Personas as from anywhere else.
    public static let goalPanes: [(String, String)] = [
        ("E", "goal.doc"), ("B", "goal.board"), ("R", "goal.reviewers"), ("P", "goal.personas"),
        ("X", "goal.evaluations"), ("U", "goal.unassigned"), ("S", "goal.swarm"), ("W", "goal.agents"),
        ("V", "goal.map"),
    ]

    /// Goals' list keys with `overrides` laid over (an empty command drops the key): GOAL.md, where the goal is the
    /// thing under the cursor.
    static func goalsWith(_ overrides: [(String, String)]) -> [(String, String)] {
        laid(overrides, over: goals)
    }

    /// A goal's pane: what every view of Goals shares, with the pane's own keys laid over. No goal action comes along.
    static func paneWith(_ overrides: [(String, String)]) -> [(String, String)] {
        laid(overrides, over: goalShared)
    }

    static func laid(_ overrides: [(String, String)], over base: [(String, String)]) -> [(String, String)] {
        let replaced = Set(overrides.map(\.0))
        return base.filter { !replaced.contains($0.0) } + overrides.filter { !$0.1.isEmpty }
    }

    public static let visualScopes: Set<String> = ["diff"]

    public static func table(for mode: Mode) -> [(String, String)] {
        switch mode {
        case .normal: normal
        case .visual: visual
        case .insert: insert
        case .command: command
        case .hint: hint
        }
    }
}

public enum Keymaps {
    public struct Problem: Equatable, Sendable, CustomStringConvertible {
        public let mode: Mode
        public let keys: String
        public let message: String
        public var description: String { "keys.\(mode.rawValue) \"\(keys)\": \(message)" }
    }

    /// Defaults with `overrides` (from config) laid over them. Bad entries are skipped and reported, never fatal: a
    /// typo
    /// in config must not leave you without keys.
    public static func build(
        overrides: [Mode: [(String, String)]] = [:],
        scopedOverrides: [String: [(String, String)]] = [:],
        insertEscape: String = DefaultKeys.insertEscape
    ) -> (keymaps: [Mode: Keymap], scoped: [String: Keymap], problems: [Problem]) {
        var keymaps: [Mode: Keymap] = [:]
        var problems: [Problem] = []
        for mode in Mode.allCases {
            var keymap = Keymap()
            var table = DefaultKeys.table(for: mode)
            if mode == .insert {
                table = table.map { $0.0 == DefaultKeys.insertEscape ? (insertEscape, "mode.normal") : $0 }
            }
            for (notation, given) in table + (overrides[mode] ?? []) {
                let command = Commands.current(given)
                do {
                    let keys = try KeyNotation.parse(notation)
                    if command.isEmpty {
                        keymap.unbind(keys)
                        continue
                    }
                    let name = CommandInvocation(parsing: command).name
                    guard Commands.spec(name) != nil else {
                        problems.append(Problem(mode: mode, keys: notation, message: "unknown command '\(name)'"))
                        continue
                    }
                    if mode == .insert || mode == .command || mode == .hint, keys.count > 1 {
                        problems.append(Problem(
                            mode: mode, keys: notation,
                            message: "\(mode.rawValue) mode only binds single keys"
                        ))
                        continue
                    }
                    try keymap.bind(keys, to: command)
                } catch let error as KeyNotation.ParseError {
                    problems.append(Problem(mode: mode, keys: notation, message: error.reason))
                } catch {
                    problems.append(Problem(mode: mode, keys: notation, message: "\(error)"))
                }
            }
            keymaps[mode] = keymap
        }
        var scoped: [String: Keymap] = [:]
        for scope in Set(DefaultKeys.scoped.keys).union(scopedOverrides.keys) {
            var keymap = Keymap()
            for (notation, given) in (DefaultKeys.scoped[scope] ?? []) + (scopedOverrides[scope] ?? []) {
                let command = Commands.current(given)
                do {
                    let keys = try KeyNotation.parse(notation)
                    if command.isEmpty {
                        keymap.unbind(keys)
                        continue
                    }
                    guard Commands.spec(CommandInvocation(parsing: command).name) != nil else {
                        problems.append(Problem(
                            mode: .normal,
                            keys: notation,
                            message: "unknown command in [keys.\(scope)]"
                        ))
                        continue
                    }
                    if let clash = clash(keys, with: keymaps[.normal] ?? Keymap()) {
                        problems.append(Problem(mode: .normal, keys: notation, message: "[keys.\(scope)]: \(clash)"))
                        continue
                    }
                    try keymap.bind(keys, to: command)
                } catch {
                    problems.append(Problem(mode: .normal, keys: notation, message: "[keys.\(scope)]: \(error)"))
                }
            }
            scoped[scope] = keymap
        }
        return (keymaps, scoped, problems)
    }

    /// Why a view binding cannot sit next to NORMAL's: part of it is a NORMAL command (`iw` would make `i` wait), or
    /// it is the start of a NORMAL binding (a view `g` would swallow `gg`). Replacing a NORMAL key outright in one view
    /// is fine; that is what view bindings are for.
    static func clash(_ keys: [KeyStroke], with normal: Keymap) -> String? {
        for length in 1 ..< max(keys.count, 1) {
            let start = Array(keys.prefix(length))
            if case let .command(command) = normal.lookup(start) {
                return "starts with \(KeyNotation.format(start)), which is \(command); pick keys that do not"
            }
        }
        if case .prefix = normal.lookup(keys),
           let longer = normal.bindings.first(where: { $0.keys.count > keys.count && $0.keys.starts(with: keys) })
        {
            return "would hide \(KeyNotation.format(longer.keys)) (\(longer.command)); pick keys that do not"
        }
        return nil
    }
}
