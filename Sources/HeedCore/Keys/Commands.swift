/// Every command the app can run. A key binding names one of these, `:` completes over them, and the `?` overlay is
/// drawn from them: one list, so a command never exists in one of those places and not the others.
public struct CommandSpec: Sendable, Equatable {
    public enum Group: String, Sendable, CaseIterable {
        case move = "Move & sessions"
        case panes = "Panes & tabs"
        case views = "Views & overlays"
        case modes = "Modes"
        case selection = "Selection"
    }

    public let name: String
    public let summary: String
    public let group: Group
    /// Argument placeholder shown in completion, e.g. `<n>` for `pin.jump`.
    public let arguments: String?

    public init(_ name: String, _ summary: String, _ group: Group, arguments: String? = nil) {
        self.name = name
        self.summary = summary
        self.group = group
        self.arguments = arguments
    }
}

public enum Commands {
    public static let all: [CommandSpec] = [
        // Move & sessions
        .init("row.next", "next session / row", .move),
        .init("row.prev", "previous session / row", .move),
        .init("row.first", "first session / row", .move),
        .init("row.last", "last session / row", .move),
        .init("row.halfpage.down", "half a page down (ten rows)", .move),
        .init("row.halfpage.up", "half a page up (ten rows)", .move),
        .init("group.next", "first row of the next group (sidebar group, repo)", .move),
        .init("group.prev", "first row of this group, or of the one before", .move),
        .init(
            "session.filter",
            "filter the current view (typed in the status bar; in a narrow window Sessions opens the session popover to type in)",
            .move
        ),
        .init("filter.clear", "clear the current view's filter", .move),
        .init("session.attention", "next session needing you; none: the first ask that is not a session", .move),
        .init(
            "asks.focus",
            "Needs you's asks that are not sessions (a goal's): the first, then the next, or the one with the text in it",
            .move, arguments: "[text]"
        ),
        .init("asks.leave", "back from an ask to the session under the cursor", .move),
        .init("asks.none", "nothing: a key that acts on a session, while an ask is chosen", .move),
        .init("session.park", "park session", .move),
        .init("session.close", "close session, keep worktree", .move),
        .init("session.delete", "delete session and its worktrees (asks first)", .move),
        .init(
            "session.import", "import a worktree Heed does not manage yet as a session", .move,
            arguments: "[path]"
        ),
        .init("session.import.path", "import the worktree at a path (any repo, anywhere)", .move),
        .init("session.import.agent", "import an agent session (Claude Code, codex; any folder) and resume it", .move),
        .init("session.pin", "pin / unpin session", .move),
        .init(
            "session.rename",
            "give the session your title, which heed keeps (no title: the command line opens with it)",
            .move, arguments: "[title]"
        ),
        .init("session.autoname", "let heed name the session again, from what it is doing", .move),
        .init(
            "session.kind", "what the work is: feat, fix, refactor, docs, chore or plan (no argument: the next)", .move,
            arguments: "[kind]"
        ),
        .init("session.back", "back to previous session", .move),
        .init(
            "session.mru.next",
            "the session you used before this one; hold ⌃ and tap again to walk further back through the ones you used",
            .move
        ),
        .init("session.mru.prev", "walk the other way through the sessions you used (forward from the oldest)", .move),
        .init("session.agent", "INSERT into the session's agent pane (the focused pane when it has none)", .move),
        .init("session.open", "go to the session matching these words", .move, arguments: "<words>"),
        .init("pin.jump", "jump to pinned session", .move, arguments: "<1-9>"),
        .init("session.go", "go to the session with this id (the two letters on its row)", .move, arguments: "<id>"),
        .init("work.start", "start work", .move),
        .init("work.start.panel", "start work in the floating panel, as the global shortcut does", .move),
        .init("resume", "pick up where you left off: the sessions to resume, as on launch", .move),
        .init(
            "summary", "while you were away: what still waits on you, and what merged, ran, finished and closed",
            .move
        ),
        .init("work.again", "start work from this session's prompt", .move),
        .init(
            "chat.new", "start a chat: an agent in a scratch folder or one you pick, no repo or worktree", .move,
            arguments: "[prompt]"
        ),
        .init(
            "chat.promote", "turn this chat into work: pick a repo, heed makes a worktree and hands the agent the chat",
            .move
        ),
        .init(
            "agent.switch", "hand the session to another agent: stop its agent, start that one on a handoff prompt",
            .move,
            arguments: "[agent] [model] [effort]"
        ),
        .init(
            "agent.resume",
            "resume the agent's conversation in a session: its own resume, or the latest conversation in the directory "
                + "when heed kept no id; greyed out while an agent runs in it",
            .move
        ),
        .init(
            "agent.resume.copy",
            "copy the exact command heed would run to resume this session's agent, with its injected hooks, to the "
                + "clipboard",
            .move
        ),
        .init(
            "agent.fresh",
            "start the agent again from the session's original prompt; greyed out while an agent runs in it",
            .move
        ),
        .init(
            "agent.resume.dismiss",
            "hide the banner over this session (\"agent is not running\", or the offer to hand over) until heed restarts",
            .move
        ),
        .init(
            "session.reconnect",
            "restart the agent of a session heed can't hear (its pane has no token it can check): the pane's process "
                + "ends and the agent resumes in a new terminal",
            .move
        ),
        .init(
            "view.insights",
            "Insights: the dashboard first, then History, the ledger, the Mindmap and standups",
            .move
        ),
        .init("view.history", "Insights, as view.insights does (the name it had before)", .move),
        .init(
            "view.autopilot",
            "Autopilot: Browse's tab for the repo (Where at every checkout), what heed does on its own there",
            .move
        ),
        .init("goal.jump", "go to the session's goal; in Goals, to the goal of the session under the cursor", .move),
        // Panes & tabs
        .init("pane.left", "focus pane left", .panes),
        .init("pane.right", "focus pane right", .panes),
        .init("pane.up", "focus pane above", .panes),
        .init("pane.down", "focus pane below", .panes),
        .init("pane.split.right", "split right", .panes),
        .init("pane.split.below", "split below", .panes),
        .init("pane.zoom", "zoom pane", .panes),
        .init("pane.close", "close pane", .panes),
        .init("pane.plan", "show or hide the session's plan beside the terminal", .panes),
        .init("pane.wider", "widen the focused pane", .panes),
        .init("pane.narrower", "narrow the focused pane", .panes),
        .init("pane.taller", "make the focused pane taller", .panes),
        .init("pane.shorter", "make the focused pane shorter", .panes),
        .init("pane.equalize", "make every pane in the tab the same size", .panes),
        .init("tab.close", "close the tab, every pane in it", .panes),
        .init("tab.next", "next tab", .panes),
        .init("tab.prev", "previous tab", .panes),
        .init("tab.new", "new tab with shell", .panes),
        .init("tab.move.left", "move the tab left", .panes),
        .init("tab.move.right", "move the tab right", .panes),
        .init("tab.go", "go to tab n", .panes, arguments: "<n>"),
        .init(
            "task.run",
            "run a task in the Runs card under the agent: pinned, mise, make, package.json, and more (no name: pick one)",
            .panes,
            arguments: "[name]"
        ),
        .init("task.rerun", "run the session's last task again in the Runs card (the title bar's Run control)", .panes),
        .init(
            "task.show",
            "show the Runs card at the last run: the running one, else the one that finished last",
            .panes
        ),
        .init("task.stop", "stop the session's running task", .panes),
        .init("task.refresh", "read the session's tasks again (mise, make, package.json)", .panes),
        .init(
            "task.run.tab", "run a task in a terminal tab of its own, instead of the Runs card (no name: pick one)",
            .panes, arguments: "[name]"
        ),
        // The Runs card (RUN): the keys that act on it while it has them.
        .init("taskrun.send", "Runs: send the open run's output to the agent, typed without sending it", .panes),
        .init("taskrun.again", "Runs: run the open task again, in the same tab", .panes),
        .init("taskrun.stop", "Runs: stop the open run (⌃c in its terminal)", .panes),
        .init("taskrun.copy", "Runs: copy the open run's output", .panes),
        .init("taskrun.zoom", "Runs: the card fills the column, or goes back under the agent", .panes),
        .init("taskrun.next", "Runs: the next run's tab", .panes),
        .init("taskrun.prev", "Runs: the previous run's tab", .panes),
        .init("taskrun.close", "Runs: close the open tab (stops its run)", .panes),
        .init("taskrun.close.finished", "Runs: close every tab whose run has ended", .panes),
        .init("taskrun.close.all", "Runs: close every tab, stopping what runs", .panes),
        .init("taskrun.leave", "Runs: back to the agent's pane", .panes),
        // Views & overlays
        .init(
            "view",
            "switch view",
            .views,
            arguments: "<sessions|browse|prs|watch|repos|insights|history|timeline|ledger|dashboard|mindmap|standup|goals|log>"
        ),
        .init("view.sessions", "sessions", .views),
        .init(
            "view.browse",
            "browse: the issues and PRs of an org or a repo, searched on GitHub, the thread beside them",
            .views
        ),
        .init("view.prs", "pull requests", .views),
        .init("view.watch", "Autopilot, as view.autopilot does (the view was Watch before)", .views),
        .init(
            "autopilot.cando", "What heed can do: a card per thing it can do on its own, with what each does", .views
        ),
        .init(
            "autopilot.where", "Autopilot's tab at every checkout: each repo, and which capabilities are on there",
            .views
        ),
        .init(
            "autopilot.now", "Running now: the PRs heed is working on, in Browse's list with the run beside it", .views
        ),
        .init("autopilot.stalled", "Stalled: the PRs heed stopped on, and why", .views),
        .init("autopilot.done", "Autopilot's Done: what heed did on its own, by day", .views),
        .init(
            "autopilot.move", "Autopilot: move between cards (Can do) or cells (Where)", .selection,
            arguments: "<h|j|k|l>"
        ),
        .init(
            "autopilot.on", "Autopilot: turn the capability on here (the repo in Where; its default on Can do)",
            .selection, arguments: "[capability] [repo]"
        ),
        .init("autopilot.ask", "Autopilot: have the capability ask you first here", .selection),
        .init("autopilot.off", "Autopilot: turn the capability off here", .selection),
        .init("autopilot.everywhere", "Autopilot: turn the capability on in every repo", .selection),
        .init(
            "autopilot.open",
            "Autopilot: what the card did (Can do), the repo's worktrees (Where), read the PR (Now and Done)",
            .selection
        ),
        .init("autopilot.settings", "Autopilot: open the Settings page of the capability", .selection),
        .init(
            "autopilot.what", "Done: every capability, or the next one (or one by name)", .selection,
            arguments: "[capability]"
        ),
        .init("autopilot.repo", "Done: every repo, or the next one (or one by name)", .selection, arguments: "[repo]"),
        .init(
            "view.log",
            "the call log: every command and GitHub call heed made, how long it took, how it ended",
            .views
        ),
        .init("view.timeline", "Insights' History with every event as its own line (what the timeline was)", .views),
        .init("view.dashboard", "Insights' dashboard: what the work amounted to over a range", .views),
        .init("view.ledger", "Insights' ledger: a summary of each piece of work, kept after its worktree", .views),
        .init("view.standup", "Insights' standup reports: your questions answered, one report per org", .views),
        .init("view.mindmap", "Insights' Mindmap: the work grouped into campaigns, one Mindmap per org", .views),
        .init("view.goals", "goals: long-running work, what belongs to each goal, and its GOAL.md", .views),
        .init("goal.overview", "Goals: back to the goal's page from GOAL.md and the other panes", .views),
        .init("goal.doc", "Goals: the goal's GOAL.md and its versions (again: the goal's page)", .views),
        .init("goal.lead", "Goals: the running goal's Lead page: the chat with the lead, and the rail", .views),
        .init(
            "goal.board", "Goals: the running goal's Board: who does what, and its parts by state (again: the Lead)",
            .views
        ),
        .init(
            "goal.unassigned",
            "Goals › Unassigned: how heed put new work on goals, its asks, and goals it suggests (again: the overview)",
            .views
        ),
        .init(
            "goal.personas",
            "Goals: who the goal needs, why now, how much of their work they have looked at (again: the overview)",
            .views
        ),
        .init(
            "goal.evaluations",
            "Goals: stranger walks of the goal, their friction logs and scores, by lens (again: the overview)",
            .views
        ),
        .init(
            "goal.swarm",
            "Goals: the running goal's Plan: its parts by phase, the lead's questions, versions and steering (again: "
                + "the Lead)",
            .views
        ),
        .init(
            "overlay.item",
            "open the PR or issue under the cursor; in Sessions, the session's PR in the diff, at its first open thread (toggle)",
            .views
        ),
        .init("overlay.diff", "diff overlay: commits, staged, unstaged", .views),
        .init("overlay.help", "keys & states", .views),
        .init("overlay.close", "close overlay", .views),
        .init("approvals.open", "what agents ask permission for, from every session, oldest first (toggle)", .views),
        .init("approvals.next", "approvals: the next request", .selection),
        .init("approvals.prev", "approvals: the request before", .selection),
        .init("approvals.allow", "approvals: allow the selected request; the next one is selected", .selection),
        .init(
            "approvals.deny", "approvals: deny the selected request, telling the agent why when given", .selection,
            arguments: "[reason]"
        ),
        .init("approvals.deny.reason", "approvals: deny the selected request with a reason you type", .selection),
        .init(
            "approvals.always", "approvals: allow, and save the agent's own allow rule in this repo (Claude Code)",
            .selection
        ),
        .init("approvals.allow.all", "approvals: allow every request heed can answer", .selection),
        .init("approvals.deny.all", "approvals: deny every request heed can answer", .selection),
        .init("approvals.allow.read", "approvals: allow every read-only request inside its worktree", .selection),
        .init("approvals.session", "approvals: go to the selected request's session", .selection),
        .init("pr.session", "jump from a PR to its session", .views),
        .init("pr.track", "track a PR by URL", .views, arguments: "<url>"),
        .init("pr.untrack", "stop tracking a PR in this session (no rule adds it back)", .views, arguments: "[url]"),
        .init("jump.back", "back", .views),
        .init(
            "open.browser",
            "open in the browser: the item under the cursor; in Sessions its PR or issue (a picker when there are several, its repo when there are none); in Browse the item, or every picked one (asks above five)",
            .views
        ),
        .init("open.repo", "open the repo under the cursor on GitHub", .views),
        .init("links.pick", "pick one of the session's PRs and issues to open in the browser", .views),
        .init("issue.add", "link an issue to the session (its URL, or the copied one)", .views, arguments: "[url]"),
        .init("issue.remove", "take an issue off the session", .views, arguments: "[url]"),
        .init("open.reader", "read the item, issue or PR", .views),
        .init("cleanup.rules", "the cleanup settings (Settings › Worktrees › Cleanup)", .views),
        .init(
            "cleanup.run",
            "clean up worktrees now: remove the ones idle past your cleanup settings (lists them and asks first)",
            .views
        ),
        .init("inspector.toggle", "collapse / expand the inspector", .views),
        .init(
            "inspector.tackle", "hand the session's loose end with this text to its agent (none: all of them)", .views,
            arguments: "[text]"
        ),
        .init(
            "inspector.resolve",
            "mark a loose end done, on the Mindmap node it lives on",
            .views,
            arguments: "<node> <text>"
        ),
        .init("inspector.copy", "copy a path to the pasteboard", .views, arguments: "<path>"),
        .init("sidebar.toggle", "collapse / expand the sessions sidebar", .views),
        .init(
            "zen.toggle",
            "Zen: dock the window to the right screen edge at Side size, pinned; again: the old frame (a window already docked goes back to a roomy centred frame; each press says what it did)",
            .views
        ),
        .init(
            "zen.quiet",
            "Zen at any size: the flat page, three columns and a status line on one flat field; again (not ⎋) leaves",
            .views
        ),
        .init(
            "zen.appearance",
            "Zen's field: auto (follows the window), dark, light; each press moves to the next and saves [zen] appearance",
            .views
        ),
        .init("window.pin", "float the window above other apps, or not", .views),
        .init("terminal.larger", "terminal text one step larger (12, 15, 18 pt)", .views),
        .init("terminal.smaller", "terminal text one step smaller", .views),
        .init("terminal.reset", "terminal text back to its default size", .views),
        .init(
            "rail.toggle", "collapse / expand the left rail of this view to its glyphs (a rail's id names another)",
            .views, arguments: "[rail]"
        ),
        .init("sidebar.titles", "show session titles / worktree names in the sidebar rows", .views),
        .init(
            "sessions.group", "group the sessions by status, repo, goal or not at all (no argument: the next)",
            .views, arguments: "[status|repo|goal|none]"
        ),
        .init(
            "sessions.sort",
            "sort the sessions: attention, you recent first, idle longest, newest, name, size (no argument: next)",
            .views, arguments: "[attention|touched|idle|newest|name|size]"
        ),
        .init(
            "sessions.rows",
            "quiet (two lines) or dense (one line) rows in the sidebar",
            .views,
            arguments: "[quiet|dense]"
        ),
        .init("sessions.fold", "fold or open the sidebar's group under the cursor", .views),
        .init(
            "goals.group", "group the goals by status, repo or not at all (no argument: the next)", .views,
            arguments: "[status|repo|none]"
        ),
        .init(
            "goals.sort", "sort the goals: recent, progress or name (no argument: the next)", .views,
            arguments: "[recent|progress|name]"
        ),
        .init(
            "goals.show", "show all goals, those that need you, or those running (no argument: the next)", .views,
            arguments: "[all|needs|running]"
        ),
        .init(
            "goals.rows",
            "quiet (two lines) or dense (one line) rows in the goals list",
            .views,
            arguments: "[quiet|dense]"
        ),
        .init("goals.fold", "fold or open the goals list's group under the cursor", .views),
        .init(
            "sessions.close.ready",
            "close every session in Can close (its PRs merged or closed, nothing left open), after asking", .views
        ),
        .init("config.edit", "open config.toml in $EDITOR", .views),
        .init(
            "tutor", "the tutor: pick a lesson, or start one by name (tour, sessions, prs…)", .views,
            arguments: "[lesson]"
        ),
        .init(
            "tutor.hide", "hide the title bar's tutor reminder for this lesson (all: every reminder)", .views,
            arguments: "[all]"
        ),
        .init("host.open", "hosts: the ones heed drives over ssh, and ones from ~/.ssh/config to add", .views),
        .init("host.filter", "narrow the view to one host (@devbox)", .views, arguments: "[host]"),
        .init("host.roots", "choose where heed looks for repos on a host", .views, arguments: "[host]"),
        .init("agents.stop", "stop every agent and shell in every pane (with [sessions] persist = \"zmx\")", .views),
        .init("tutor.back", "the tutor's previous step, the world as it was then", .views),
        .init("tutor.skip", "skip the tutor's step", .views),
        .init("tutor.exit", "leave the tutor; your sessions come back as they were", .views),
        .init("update.check", "look for a new version of heed now (also :update)", .views),
        .init("tools.detect", "find git and gh again (login shell PATH, usual places, [tools])", .views),
        .init("app.quit", "quit Heed", .views),
        .init(
            "settings.open",
            "open Settings, on a page (general, notifications, updates, agents, model-calls, decisions, worktrees, "
                + "goals, history, github, pilot, orgs, hosts, tools, keys; the old colors, cleanup, "
                + "inference still work); orgs and pilot take a tab (green, merged, reviews, instructions), agents an "
                + "agent and a tab (sessions, model-calls)",
            .views,
            arguments: "[page] [tab]"
        ),
        .init(
            "settings.advanced",
            "Settings: show or hide the advanced settings (a set or refused one always shows)", .views
        ),
        .init(
            "settings.modified",
            "Settings: show only what differs from heed's defaults, or every setting again", .views
        ),
        .init(
            "settings.find",
            "Settings: search every setting by name, description, page or config key (grace_seconds), every word "
                + "matching",
            .views, arguments: "<words>"
        ),
        .init(
            "whatsnew.show",
            "what's new in heed: the features and new settings since the version you last opened",
            .views
        ),
        .init(
            "nudges.hide", "hide the title bar's settings-worth-a-look pill until the next launch (always: for good)",
            .views, arguments: "[always]"
        ),
        .init(
            "settings.configure",
            "Settings: Configure…, a profile, then the settings still worth deciding, then the changes to apply",
            .views
        ),
        .init(
            "inference.setup", "set up heed's model calls and decisions (Settings › Model calls)", .views
        ),
        .init(
            "inference.hide", "hide the title bar's model call setup reminder until the next launch (always: for good)",
            .views, arguments: "[always]"
        ),
        .init(
            "hunch.download", "download (or resume) Hunch's model, english by default; says its size and license first",
            .views, arguments: "[checkpoint]"
        ),
        .init(
            "hunch.cancel",
            "stop Hunch's model download; hunch.download resumes it",
            .views,
            arguments: "[checkpoint]"
        ),
        .init(
            "hunch.delete",
            "delete Hunch's downloaded model and the head trained on it",
            .views,
            arguments: "[checkpoint]"
        ),
        .init("hunch.retrain", "train Hunch on your corrections now, in the background", .views),
        .init("hunch.reset", "put Hunch back on its checkpoint's own head (the training set stays)", .views),
        .init(
            "hunch.screen",
            "have Hunch read the agent pane under the cursor now: working, waiting for input, stuck or done",
            .views
        ),
        .init("app.activate", "bring Heed's window to the front, as the global shortcut does", .views),
        .init("welcome", "show the getting-started checks again", .views),
        // Modes
        .init("mode.normal", "back to NORMAL", .modes),
        .init("mode.insert", "INSERT into the focused pane", .modes),
        .init("mode.visual", "VISUAL: select, then act", .modes),
        .init("mode.command", "COMMAND line", .modes),
        .init("mode.hint", "HINT: labels and keys on screen, jump to anything", .modes),
        .init("hint.insert", "jump and enter INSERT (in HINT, an uppercase label does it)", .modes),
        .init("command.submit", "run the command line", .modes),
        .init("command.complete", "complete, or the next match", .modes),
        .init("command.complete.prev", "the previous match", .modes),
        // Selection
        .init("select.toggle", "toggle row", .selection),
        .init("history.reopen", "reopen: resume, recreating the worktree if needed", .selection),
        .init("history.again", "start a new session from this prompt", .selection),
        .init(
            "history.outcome", "History: the next outcome filter, or one by name (all, merged, …)", .selection,
            arguments: "[outcome]"
        ),
        .init(
            "history.sort", "History: sort each day by the next column (ended, outcome, open for), or by one by name; "
                + "the column already sorted turns round", .selection, arguments: "[column|reverse]"
        ),
        .init(
            "history.list",
            "Insights' History: the work that ended, by day, each with its story (again: the dashboard)",
            .views
        ),
        .init(
            "history.events", "History: every event as its own line, or folded into its piece of work again",
            .selection
        ),
        .init(
            "history.timeline", "History with every event as its own line (again: folded), as history.events",
            .views
        ),
        .init(
            "timeline.kind", "History: every kind, or one (sessions, worktrees, prs, questions, chats)", .selection,
            arguments: "[kind]"
        ),
        .init("timeline.repo", "History: every repo, or the next one", .selection, arguments: "[name]"),
        .init("timeline.where", "History: everywhere, this Mac, or a host", .selection, arguments: "[local|host]"),
        .init("timeline.gone", "History: show or hide removed worktrees", .selection),
        .init(
            "history.ledger",
            "Insights' ledger: a summary of each piece of work (again: back to the dashboard)",
            .views
        ),
        .init(
            "history.dashboard",
            "Insights' dashboard: what shipped, agent time, your bests, goals; where Insights opens",
            .views
        ),
        .init(
            "history.standup", "Insights' standup: your questions answered per org (again: back to the dashboard)",
            .views
        ),
        .init(
            "history.telemetry",
            "Insights' OpenTelemetry: the agents' own spans, latency, waits and cost (again: back to the dashboard)",
            .views
        ),
        .init(
            "history.audit",
            "Insights' Audit: what heed and your agents did outside this Mac, and why (again: back to the dashboard)",
            .views
        ),
        .init(
            "history.calls",
            "Insights' Calls: every command, GitHub call and model run heed made, how long each took (again: back to the dashboard)",
            .views
        ),
        .init(
            "audit.grants",
            "Audit: the grants heed gave for good (Always rules, trust), or the actions again",
            .selection
        ),
        .init("audit.revoke", "Audit: take back the grant under the cursor (asks first)", .selection),
        .init("audit.session", "Audit: the session the action under the cursor came from", .selection),
        .init("audit.export", "Audit: write its record to a JSON lines file you pick", .selection),
        .init(
            "telemetry.range",
            "OpenTelemetry: the next range (15 m, 1 h, 6 h, 24 h, 7 d), or one named (30m)",
            .selection,
            arguments: "[range]"
        ),
        .init(
            "telemetry.agent",
            "OpenTelemetry: only the next agent, then all again (or the one named)",
            .selection,
            arguments: "[agent]"
        ),
        .init(
            "telemetry.repo",
            "OpenTelemetry: only the next repo, then all again (or the one named)",
            .selection,
            arguments: "[repo]"
        ),
        .init(
            "telemetry.model",
            "OpenTelemetry: only the next model, then all again (or the one named)",
            .selection,
            arguments: "[model]"
        ),
        .init(
            "telemetry.kind",
            "OpenTelemetry: which spans the table lists: turns, tools, waits and model; all; one kind",
            .selection, arguments: "[kind]"
        ),
        .init("telemetry.live", "OpenTelemetry: stop or start redrawing as spans arrive", .selection),
        .init("telemetry.open", "OpenTelemetry: the span's session's trace, on its turn", .selection),
        .init(
            "telemetry.proxy.off",
            "OpenTelemetry: stop forwarding agents you set up yourself through heed ([telemetry] proxy = false)",
            .selection
        ),
        .init(
            "telemetry.banner.hide",
            "OpenTelemetry: put the forwarding banner away until heed starts again",
            .selection
        ),
        .init(
            "session.trace",
            "a session's trace from its agent's OpenTelemetry: its last turns, span by span (again: back)",
            .views, arguments: "[session]"
        ),
        .init("trace.turn.next", "trace: the next turn", .move),
        .init("trace.turn.prev", "trace: the previous turn", .move),
        .init("trace.span.next", "trace: the next span in the turn", .move),
        .init("trace.span.prev", "trace: the previous span in the turn", .move),
        .init("standup.run", "standup: write a report for this org now", .selection),
        .init(
            "standup.copy",
            "standup: copy the answer to the question shown (all with none), as markdown",
            .selection,
            arguments: "[plain]"
        ),
        .init("standup.copy.all", "standup: copy the whole report, as markdown", .selection, arguments: "[plain]"),
        .init("standup.question", "standup: show one question's answers, the next, or all again", .selection),
        .init("standup.org.next", "standup: the next org's reports (personal last)", .selection),
        .init("standup.org.prev", "standup: the previous org's reports", .selection),
        .init(
            "history.mindmap",
            "Insights' Mindmap: the work grouped into campaigns, per org (again: back to the dashboard)",
            .views
        ),
        .init(
            "dashboard.range", "dashboard: the next range (7 days, 4 weeks, 12 weeks), or one in days or weeks (2w)",
            .selection, arguments: "[days]"
        ),
        .init(
            "goal.new", "new goal: a title and what it is (on a session: from its prompt, and the session on it)",
            .selection, arguments: "[title]"
        ),
        .init(
            "goal.attach", "put the session or chat on a goal (no goal: the command line opens to pick one)",
            .selection, arguments: "<goal>"
        ),
        .init(
            "goal.promote",
            "make the session a goal: what it becomes, its merged PRs done, then its plan step (again or ⎋: close)",
            .selection
        ),
        .init(
            "goal.promote.go", "Make it a goal: the goal made with the session on it as part 1, its plan step opens",
            .selection
        ),
        .init(
            "goal.promote.skip",
            "Make it a goal: stop waiting for the agent's handoff and make the goal from the session's prompt",
            .selection
        ),
        .init(
            "goal.promote.dismiss",
            "not now: close Make it a goal's popover and set this session aside as a goal",
            .selection
        ),
        .init("goal.detach", "take the session or chat off its goal", .selection),
        .init("goal.archive", "archive the goal (again: bring it back)", .selection),
        .init(
            "goal.delete",
            "delete an archived goal for good: what was on it stays as unassigned work (archive it first)", .selection
        ),
        .init("goal.open", "Goals: what belongs to the goal; on a session or chat, go to it", .selection),
        .init("goal.focus", "Goals: between the goals and what belongs to the goal", .selection),
        .init("goal.edit", "edit the goal's GOAL.md in place; each save is a new version", .selection),
        .init(
            "goal.restore", "make one of the goal's GOAL.md versions current again (as a new version)", .selection,
            arguments: "<version>"
        ),
        .init("goal.plan", "Goals: ask the planner for the goal's items now", .selection),
        .init("goal.proposal.accept", "GOAL.md: yes to the first change waiting (or the one clicked)", .selection),
        .init("goal.proposal.reject", "GOAL.md: no to the first change waiting (or the one clicked)", .selection),
        .init(
            "goal.proposal.edit",
            "GOAL.md: reword the first change waiting, then accept it (no text: the command line)",
            .selection, arguments: "[text]"
        ),
        .init("goal.undo", "GOAL.md: take back the last change heed made on its own", .selection),
        .init("goal.sharpen", "GOAL.md: ask a model to sharpen the goal; what it suggests waits for you", .selection),
        .init(
            "goal.guide",
            "Goals: hide the goal's next-steps card (it comes back if a step it ticked off goes back), or show it again",
            .selection
        ),
        .init("goal.ask.yes", "yes: on the goal heed proposed (on a suggested goal: make it)", .selection),
        .init("goal.ask.no", "no: not on that goal, and heed learns it (on a suggested goal: drop it)", .selection),
        .init(
            "goal.ask.move", "on another goal instead, and heed learns it was not the one it proposed", .selection,
            arguments: "<goal>"
        ),
        .init("goal.ask.ignore", "leave things like this on no goal, and heed learns to (an ignore rule)", .selection),
        .init(
            "goal.unassigned.how",
            "Unassigned: show or hide how heed puts work on goals (shown on its own only while nothing waits for you)",
            .selection
        ),
        .init(
            "goal.attach.undo",
            "take heed's last attachment off again, and heed learns it (a never rule)",
            .selection
        ),
        .init("goal.attach.find", "look for the session's goal now: rules, signals, the model when unsure", .selection),
        .init(
            "goal.bar",
            "pin a quality bar for the goal: a lens and 0–10 (or +0.5, -0.5 to step it), off to drop the lens, auto for the profile's",
            .selection, arguments: "<lens> <bar|off|auto|+step|-step>"
        ),
        .init(
            "goal.bars.accept",
            "Reviewers: these quality bars are right for the goal (recorded as yours; the first steps tick off on it)",
            .selection
        ),
        .init(
            "goal.mirror",
            "mirror the goal to GitHub (its tracker checked first; heed keeps it up to date); again: stop",
            .selection
        ),
        .init(
            "goal.tracker", "the repo the goal mirrors to on GitHub, checked read-only first (none: no tracker)",
            .selection, arguments: "[org/name|none]"
        ),
        .init("goal.mirror.sync", "sync the goal's GitHub issues now and read them back", .selection),
        .init("goal.mirror.open", "open the goal's meta issue on GitHub (on a card: its sub-issue)", .selection),
        .init("goal.mirror.yes", "a colleague's change on GitHub: yes, the item follows it", .selection),
        .init("goal.mirror.no", "a colleague's change on GitHub: no, heed puts the sub-issue back", .selection),
        .init(
            "goal.source.add",
            "a GitHub query the goal's items come from, one item per PR or issue (prs org/repo, issues org/repo, "
                + "label <name>, reviews, milestone <title> org/repo, or a search); none: the source dialog",
            .selection, arguments: "[query]"
        ),
        .init(
            "goal.source.remove",
            "take a source off the goal (its items stay, marked)",
            .selection,
            arguments: "[id]"
        ),
        .init(
            "goal.source.edit", "change a source's query and rule (its items stay; none: the source dialog)",
            .selection, arguments: "<id> [query]"
        ),
        .init(
            "goal.source.rule", "what done means for a source's items: merged, closed, reviewed (by you) or green",
            .selection, arguments: "<id> <rule>"
        ),
        .init("goal.source.accept", "yes to the source heed proposes for the goal", .selection),
        .init("goal.source.dismiss", "no to the source heed proposes (not proposed again)", .selection),
        .init("goal.source.sync", "sync the goal's sources with GitHub now", .selection),
        .init("goal.reopen", "not done yet: undo heed marking the goal done (held until something new)", .selection),
        .init(
            "swarm.new",
            "new goal run: a new goal through the wizard (a goal with lanes is a goal run; Go starts it); same as n in Goals",
            .selection, arguments: "[title]"
        ),
        .init(
            "swarm.start",
            "start the work: its wizard, where Split puts its parts on agents and Go starts them",
            .selection
        ),
        .init(
            "swarm.stop", "stop the goal's run: nothing more starts, its plan and steering stay readable", .selection
        ),
        .init(
            "swarm.pause",
            "pause the goal's run (again: resume): nothing more starts, workers at work finish their turn",
            .selection
        ),
        .init(
            "swarm.approve", "approve the run's plan (or the change waiting for you): its tasks become items",
            .selection
        ),
        .init("swarm.accept", "yes to the plan change waiting for you: it becomes the approved plan", .selection),
        .init(
            "swarm.task.pause",
            "pause the goal task under the cursor (again: resume): its worker stops, its worktree stays",
            .selection
        ),
        .init(
            "swarm.task.swap",
            "hand the goal task under the cursor to another agent; a working worker hands over its worktree",
            .selection, arguments: "<agent[:model]>"
        ),
        .init(
            "swarm.task.host",
            "where the goal task under the cursor runs: a host, local for this Mac, or - for where the run runs",
            .selection, arguments: "<host|local|->"
        ),
        .init(
            "swarm.host", "where the new run runs, in its form: a host, or local for this Mac", .selection,
            arguments: "<host|local>"
        ),
        .init(
            "swarm.task.open",
            "a goal task's worker: its tab (the task under the cursor, or the one named)",
            .selection,
            arguments: "[part]"
        ),
        .init(
            "swarm.land",
            "move the task under the cursor's stacked PR to where the PR it stacks on merged (again after gh refused)",
            .selection
        ),
        .init(
            "swarm.order", "the run's plan in merge order (what each task waits for merges first), or by phase again",
            .selection
        ),
        .init(
            "swarm.reject",
            "no to the plan change waiting for you; the lead hears why",
            .selection,
            arguments: "[why]"
        ),
        .init("swarm.task.edit", "edit the plan's task under the cursor: a new plan version", .selection),
        .init(
            "lead.say", "Goals: type to the lead (⎋ leaves the field, ↩ sends); with words, they start the message",
            .selection, arguments: "[text]"
        ),
        .init("lead.jump", "Goals: the Lead page, at the first question or proposal that waits for you", .selection),
        .init(
            "lead.pace",
            "Goals: ask the lead to change the pace; it answers with the time and the spend",
            .selection
        ),
        .init("lead.restart", "Goals: start the goal's lead again, from its saved chat", .selection),
        .init("goal.summary", "Goals: a finished goal's summary (again: back to its message)", .selection),
        .init("rail.filter", "Goals: filter the running goal's parts and PRs by text (⎋ clears)", .selection),
        .init(
            "rail.agent", "Goals: show or hide one agent's parts and PRs on the rail", .selection,
            arguments: "<agent>"
        ),
        .init("rail.fold", "Goals: fold or open one section of the rail", .selection, arguments: "<section>"),
        .init("board.pick", "Goals: highlight a part on the Board and its list", .selection, arguments: "<part>"),
        .init(
            "lead.updates", "Goals: the lead's status updates as cards or as prose (no word: the other one)",
            .selection, arguments: "[card|prose]"
        ),
        .init("item.expand", "Goals: open or fold a plan item on the Plan page", .selection, arguments: "<item>"),
        .init(
            "item.edit", "Goals: change a plan item's description; the parts that have not started are split again",
            .selection, arguments: "<item>"
        ),
        .init(
            "worker.open",
            "Goals: a part at work: what its agent does, its files, its PR",
            .selection,
            arguments: "<part>"
        ),
        .init("swarm.task.retry", "retry a stalled part: its agent starts again", .selection, arguments: "[part]"),
        .init(
            "swarm.task.add", "add a task after the one under the cursor, in its phase: a new plan version", .selection,
            arguments: "[title]"
        ),
        .init(
            "swarm.task.move", "move the plan's task down (1) or up (-1); past its phase, into the next", .selection,
            arguments: "<1|-1>"
        ),
        .init("swarm.task.drop", "drop the plan's task under the cursor; nothing waits for it any more", .selection),
        .init(
            "swarm.replan", "ask the run's lead to re-plan, with your feedback", .selection, arguments: "[feedback]"
        ),
        .init(
            "swarm.answer",
            "answer the goal question under the cursor (Needs you, the plan's log), else the first open one; on one "
                + "someone else answered, an overrule", .selection, arguments: "[answer]"
        ),
        .init(
            "swarm.answer.option",
            "answer the goal question under the cursor (else the first open one) with its option n (1 is the first)",
            .selection, arguments: "<n>"
        ),
        .init(
            "swarm.controller",
            "hand the goal question under the cursor to heed's controller: it answers what is within its authority "
                + "and suggests an answer for what is yours", .selection
        ),
        .init(
            "swarm.similar",
            "make your next answer to the goal question under the cursor the answer to similar questions too",
            .selection
        ),
        .init(
            "swarm.overrule", "answer again the goal question under the cursor that someone else answered",
            .selection, arguments: "[answer]"
        ),
        .init(
            "swarm.log.who", "the steering log by who decided: everyone, you, the controller, the lead, agents, heed",
            .selection, arguments: "[actor]"
        ),
        .init(
            "swarm.log.jump",
            "from a steering row to the question it is about, from a question to its answer; elsewhere to the log",
            .selection
        ),
        .init(
            "swarm.send", "a message to a goal run agent (a task's number, lead, or @all), typed in once it is idle",
            .selection, arguments: "<to> <text>"
        ),
        .init(
            "swarm.diff",
            "the plan version under the cursor's whole diff against the one before (again: short)",
            .selection
        ),
        .init(
            "swarm.restore", "make a plan version current again, as a new version", .selection, arguments: "[version]"
        ),
        .init(
            "swarm.followup",
            "start a follow-up run on the goal: the last one's team and limits, its follow-ups for the lead (the form "
                + "first)",
            .selection
        ),
        .init(
            "swarm.summary",
            "the run's end-of-build summary: written again from its record, and the lead asked to write its part",
            .selection
        ),
        .init(
            "swarm.stuck",
            "when the goal's run counts a worker as stuck: estimate (×), errors, quiet, peer and you (minutes)",
            .selection, arguments: "<estimate|errors|quiet|peer|you> <value>"
        ),
        .init(
            "swarm.merge",
            "get it merged for the goal's run's PRs: off, auto, heed, or repo (each PR's repo says; the default). "
                + "In merge order either way",
            .selection, arguments: "<off|auto|heed|repo>"
        ),
        .init(
            "swarm.rule.delete", "delete one of the goal's repeat rules: the controller stops answering with it",
            .selection, arguments: "[rule number]"
        ),
        .init(
            "review.recheck",
            "re-check: the reviewer under the cursor looks again now (elsewhere in Goals: every reviewer the goal needs)",
            .selection, arguments: "[reviewer]"
        ),
        .init(
            "reviewer.spawn", "spawn a reviewer on the goal, as the spawn panel says (or of the kind given)",
            .selection, arguments: "[kind]"
        ),
        .init(
            "reviewer.remove", "take a reviewer off the goal (its history stays)", .selection, arguments: "<reviewer>"
        ),
        .init("persona.session", "start a session as the persona under the cursor: Start work, filled in", .selection),
        .init(
            "persona.chat",
            "start a chat with the persona under the cursor, seeded with it, the goal and why",
            .selection
        ),
        .init(
            "persona.reviewer", "spawn the persona under the cursor as a reviewer: read-only, it looks now", .selection
        ),
        .init("persona.edit", "edit the persona's file in place (again, ⎋ or ⌘S: save it)", .selection),
        .init("persona.derive", "work out again who the goal needs, now (one of the goal's model calls)", .selection),
        .init("persona.share", "copy the persona's file to the shared library, for other goals", .selection),
        .init(
            "persona.use", "put a persona from the shared library on the goal (a copy)", .selection,
            arguments: "<persona>"
        ),
        .init(
            "eval.fix", "start a session to fix the friction under the cursor: Start work, filled in", .selection
        ),
        .init("eval.accept", "accept the friction under the cursor (again: open it)", .selection),
        .init(
            "eval.rewalk",
            "walk again now, in a fresh clone: the lens picked (after a fix, to see whether it helped)",
            .selection, arguments: "[lens]"
        ),
        .init(
            "eval.lens", "Evaluations: pick a lens, the next (1), the one before (-1) or one by name", .selection,
            arguments: "<1|-1|lens>"
        ),
        .init("ledger.summarize", "write the ledger summary of this work now", .selection),
        .init("ledger.version.older", "ledger: show the version of this entry before the one shown", .selection),
        .init("ledger.version.newer", "ledger: show the version of this entry after the one shown", .selection),
        .init("mindmap.in", "Mindmap: into what the node under the cursor holds", .selection),
        .init("mindmap.out", "Mindmap: out to the node that holds this one", .selection),
        .init("mindmap.less", "Mindmap: draw one level less to the right", .selection),
        .init("mindmap.more", "Mindmap: draw one level more to the right", .selection),
        .init("mindmap.org.next", "Mindmap: the next org's Mindmap (personal last)", .selection),
        .init("mindmap.org.prev", "Mindmap: the previous org's Mindmap", .selection),
        .init(
            "mindmap.accept",
            "Mindmap: keep the suggested placement as it is, or the decisions an agent proposed",
            .selection
        ),
        .init("mindmap.decline", "Mindmap: drop the decisions an agent proposed on the node", .selection),
        .init("mindmap.done", "Mindmap: mark the node's first open follow-up done", .selection),
        .init("mindmap.pin", "Mindmap: pin the node's first decision so it shows above it (again: unpin)", .selection),
        .init("mindmap.nest", "Mindmap: put the node in a new group with its next sibling", .selection),
        .init("mindmap.lift", "Mindmap: lift the node out of what holds it", .selection),
        .init(
            "mindmap.rename", "Mindmap: rename the node (no title: the command line opens with it)", .selection,
            arguments: "[title]"
        ),
        .init(
            "mindmap.move", "Mindmap: move the node into a campaign or group by its title (top: to the top)",
            .selection, arguments: "[title|top]"
        ),
        .init(
            "mindmap.join", "Mindmap: move everything in the node into another by its title, and drop it",
            .selection, arguments: "[title]"
        ),
        .init("mindmap.name", "Mindmap: name campaigns for the work waiting in Unsorted now", .selection),
        .init("mindmap.open", "Mindmap: a piece of work's ledger entry", .selection),
        .init(
            "mindmap.goal",
            "Mindmap: make a goal of this campaign, its work on it and its GOAL.md drafted",
            .selection
        ),
        .init("mindmap.link.next", "Mindmap: to the next node this one links to (led to, same files)", .selection),
        .init("mindmap.link.prev", "Mindmap: to the previous node this one links to", .selection),
        .init(
            "mindmap.session", "Mindmap: start a session on this node, told what was decided and what is open here",
            .selection, arguments: "[prompt]"
        ),
        .init(
            "ledger.edit", "edit the ledger entry's summary (no text: the command line opens with it)", .selection,
            arguments: "[text]"
        ),
        .init(
            "log.kind", "call log: all, or one kind (shell, github, llm, decide)", .selection,
            arguments: "[all|kind]"
        ),
        .init("log.failed", "call log: only calls that failed, or all", .selection),
        .init("log.slow", "call log: only slow calls (5 s or more), or all", .selection),
        .init("log.writes", "call log: only GitHub writes, or all", .selection),
        .init("log.caller", "call log: only the caller of the call under the cursor, or every caller", .selection),
        .init("log.agent", "call log: only the agent of the call under the cursor, or every agent", .selection),
        .init(
            "log.callers", "call log: every caller, or the next one, or one by name (p picks, again: every caller)",
            .selection, arguments: "[all|caller]"
        ),
        .init(
            "log.see",
            "Calls on one caller's calls, the newest failed one under the cursor (from a failure: see the call)",
            .views, arguments: "[caller]"
        ),
        .init("log.copy", "copy the command of the call under the cursor", .selection),
        .init("github.sync", "sync GitHub now", .selection),
        .init(
            "refresh.pulls",
            "re-read every PR and issue the sessions track, now (the rail's Refresh all)",
            .selection
        ),
        .init("items.start", "start one session from the picked items", .selection),
        .init("items.add", "add the picked items to the current session", .selection),
        .init("browse.open", "Browse: load the item under the cursor into the reader now", .selection),
        .init("browse.reader.down", "Browse: scroll the reader down (a count scrolls that many times)", .selection),
        .init("browse.reader.up", "Browse: scroll the reader up (a count scrolls that many times)", .selection),
        .init("browse.scope", "Browse: jump to an org or a repo (type to find it)", .selection),
        .init("browse.scope.next", "Browse: the next scope in the rail", .selection),
        .init("browse.scope.prev", "Browse: the previous scope in the rail", .selection),
        .init(
            "browse.foryou",
            "Browse: For you, the work that comes to you (waiting, new, review, assigned, mentioned, mine); no argument: the next",
            .selection,
            arguments: "[waiting|new|review|assigned|mentioned|mine]"
        ),
        .init(
            "browse.seen.all",
            "Browse, in For you: done with everything new, nothing new until it changes",
            .selection
        ),
        .init("browse.scope.toggle", "Browse: open or close the repos under the current org in the rail", .selection),
        .init(
            "browse.repos.order",
            "Browse: order the rail's repos by open items, by name or by most recent activity; no argument: the next order",
            .selection,
            arguments: "[count|name|recent]"
        ),
        .init("browse.repos.refresh", "Browse: ask GitHub for the rail's repo counts again", .selection),
        .init("browse.query.next", "Browse: the next saved query", .selection),
        .init("browse.query.prev", "Browse: the previous saved query", .selection),
        .init("browse.query.save", "Browse: keep the query you are on in the rail", .selection),
        .init("browse.older", "Browse: show items older than the cap, or go back to it", .selection),
        .init("browse.refresh", "Browse: refresh the list", .selection),
        .init("browse.sort", "Browse: next sort (updated, created, comments, oldest)", .selection),
        .init(
            "browse.filter.add",
            "Browse: add a filter: pick a field, type words, or paste a GitHub query",
            .selection
        ),
        .init("browse.filter.remove", "Browse: take the last filter off the query", .selection),
        .init(
            "browse.query.rename",
            "Browse: rename the saved query you are on, or change its glyph and tint",
            .selection
        ),
        .init("browse.query.delete", "Browse: remove the saved query you are on from the rail", .selection),
        .init("browse.query.up", "Browse: move the saved query you are on one place up the rail", .selection),
        .init("browse.query.down", "Browse: move the saved query you are on one place down the rail", .selection),
        .init(
            "browse.view.new",
            "Browse: make a view of the org you are in (a language, archived or not) and pin it",
            .selection
        ),
        .init(
            "browse.read",
            "Browse: heed reads the items under the cursor or picked (class, size, how agent-ready, a TL;DR), again if stale",
            .selection
        ),
        .init("browse.fix", "Browse: work on the item with an agent: reproduce, fix, test, open a PR", .selection),
        .init("browse.implement", "Browse: work on the item with an agent: build it with tests, open a PR", .selection),
        .init("browse.chat", "Browse: chat about the item with an agent, no edits", .selection),
        .init(
            "browse.review",
            "Browse: review the pull request with an agent; nothing is posted without you",
            .selection
        ),
        .init(
            "browse.agents",
            "Browse: only the items with an agent on them, and back (shown while there are any)",
            .selection
        ),
        .init(
            "browse.from.sessions",
            "Browse: only the items a session was started from, and back (shown while there are any)",
            .selection
        ),
        .init(
            "browse.from.goals",
            "Browse: only the items that are in a goal, and back (shown while there are any)",
            .selection
        ),
        .init("browse.tell", "Browse: tell an agent what to do with the item, in your own words", .selection),
        .init(
            "browse.run.close",
            "Browse: close the agent run under the cursor and remove its temporary worktree (a branch it pushed stays); with items picked, clear the picks; on a pushed reader, go back to the list",
            .selection
        ),
        .init(
            "browse.run.keep",
            "Browse: keep the agent run as a session: its worktree moves under heed's usual naming and a session opens in it",
            .selection
        ),
        .init("browse.run.steer", "Browse: steer the agent run, or ask it a follow-up", .selection),
        .init(
            "browse.run.review.post",
            "Browse: post the review the agent drafted to the pull request (public: only on this key)",
            .selection
        ),
        .init(
            "browse.run.review.edit", "Browse: ask the agent to change the review it drafted before you post it",
            .selection
        ),
        .init("browse.run.review.discard", "Browse: throw the drafted review away; nothing is posted", .selection),
        .init("browse.select.all", "Browse: pick every item in the view (again: none)", .selection),
        .init(
            "browse.copy.link",
            "Browse: copy the link of the item under the cursor, or of every picked one, one per line",
            .selection
        ),
        .init(
            "browse.copy.ref",
            "Browse: copy org/repo#number of the item under the cursor, or of every picked one, one per line",
            .selection
        ),
        .init("browse.query.count", "Browse: ask GitHub for the saved query's count again", .selection),
        .init(
            "browse.org.open",
            "Browse: open the org of the rail row (or the scope you are in) on GitHub",
            .selection
        ),
        .init(
            "browse.scope.own",
            "Browse: only the repos of the org you have checked out (the rail row's org, or the one you are in)",
            .selection
        ),
        .init(
            "browse.bulk.session",
            "Browse, with items picked: one session for all of them, in every repo they are in, its prompt listing each issue with a Closes line",
            .selection
        ),
        .init(
            "browse.bulk.goal",
            "Browse, with items picked: a goal from all of them, planned with you first",
            .selection
        ),
        .init(
            "browse.bulk.each",
            "Browse, with items picked: one session per repo (asks first above \(BrowseBulk.eachCap))",
            .selection
        ),
        .init(
            "browse.bulk.label", "Browse, with items picked: add labels to all on GitHub, after a confirm step",
            .selection
        ),
        .init(
            "browse.bulk.assign",
            "Browse, with items picked: assign all to you on GitHub, after a confirm step",
            .selection
        ),
        .init(
            "browse.bulk.comment",
            "Browse, with items picked: comment on all on GitHub, after a confirm step",
            .selection
        ),
        .init(
            "browse.bulk.close",
            "Browse, with items picked: close all on GitHub as completed or not planned, after a confirm step",
            .selection
        ),
        .init("browse.clone.go", "Browse: clone the repo, then start the agent run", .selection),
        .init("browse.clone.only", "Browse: clone the repo and stop there", .selection),
        .init("browse.clone.folder", "Browse: choose the folder the repo is cloned into", .selection),
        .init(
            "helper.watch", "Watch it: the helper on the session's PR in a split under its panes; with more than "
                + "one, the list of them", .selection
        ),
        .init("helper.menu.next", "the next row of the open menu (Other, or the session's helpers)", .selection),
        .init("helper.menu.prev", "the previous row of the open menu", .selection),
        .init(
            "helper.menu.pick", "do the menu's row: propose that step, run that action, or watch that helper",
            .selection
        ),
        .init("helper.menu.close", "close the menu", .selection),
        .init(
            "helper.dismiss",
            "take a finished helper off the session's line (all of them, outside the list)",
            .selection
        ),
        .init(
            "helper.takeover", "Take it over: stop the helper and hand its branch to your session as a note",
            .selection
        ),
        .init("helper.steer", "tell the helper something (it stops its turn and reads it)", .selection),
        .init("helper.pause", "pause the helper (its turn is cancelled), or let it carry on", .selection),
        .init("helper.stop", "stop the helper; its close-out keeps what it did", .selection),
        .init("helper.zoom", "the helper's split takes the whole column, or not", .selection),
        .init("helper.close", "close the helper's split (it keeps working)", .selection),
        .init("helper.allow", "allow what the helper asks to run, once", .selection),
        .init(
            "helper.allow.always",
            "allow what the helper asks to run, from now on (the agent remembers)",
            .selection
        ),
        .init("helper.deny", "deny what the helper asks to run", .selection),
        .init(
            "helper.push",
            "push the helper's work to the PR's branch and post its replies (a review: post it)",
            .selection
        ),
        .init("helper.push.only", "push the helper's work to the PR's branch, without its replies", .selection),
        .init(
            "helper.throwaway",
            "throw away what the helper did: its worktree and branch go (twice, to be sure)",
            .selection
        ),
        .init("helper.diff", "the helper's whole diff, in its close-out", .selection),
        .init("helper.tile.next", "Now: the next helper's tile", .selection),
        .init("helper.tile.prev", "Now: the previous helper's tile", .selection),
        .init("feedback.mode", "pilot.green, by its former name", .selection),
        .init("feedback.watch", "pilot.watch, by its former name", .selection),
        .init("pilot.why", "what heed will do for the PR, and what holds it back", .selection),
        .init("pilot.watch", "watch or stop watching the PR (or the picked PRs)", .selection),
        .init(
            "pilot.green", "cycle get it green for the PR: off, ask, auto (or set the one named)", .selection,
            arguments: "[off|ask|auto]"
        ),
        .init(
            "pilot.green.now",
            "make the PR green now: queue what is new on it (failed checks, review threads) and send it, whatever get it green is set to",
            .selection
        ),
        .init(
            "pilot.green.settings",
            "the quick settings for get it green on the PR's repo (level, rounds)",
            .selection
        ),
        .init("pilot.merge.settings", "the quick settings for get it merged on the PR's repo (level)", .selection),
        .init("pilot.run", "show the session's running get it green / get it merged run", .selection),
        .init("pilot.run.stop", "stop the session's running get it green / get it merged run", .selection),
        .init("pilot.retry", "one more round of get it green for a stalled PR (or the picked PRs)", .selection),
        .init(
            "pilot.copilot", "ask GitHub's Copilot coding agent to resolve the PR's conflicts and address its comments",
            .selection
        ),
        .init("pilot.reviewers", "ask the PR's configured reviewers ([pilot] reviewers) to review it", .selection),
        .init(
            "pilot.reviewers.trust",
            "trust a bot that reviews the PR's repo: add it to the repo's trusted_reviewers (no name: the first heed suggests)",
            .selection,
            arguments: "[login]"
        ),
        .init(
            "pilot.reviewers.dismiss",
            "stop suggesting a bot that reviews the PR's repo for trusted_reviewers (no name: the first heed suggests)",
            .selection,
            arguments: "[login]"
        ),
        .init("pilot.merge", "get it merged for the PR (or the picked PRs): off or auto", .selection),
        .init(
            "pilot.merge.now",
            "merge the PR now; past unmet required reviews or checks with --admin when you are an admin (merge_now, force_merge)",
            .selection,
            arguments: "[confirmed]"
        ),
        .init("pilot.merge.setup", "set up get it merged for the PR's repo", .selection),
        .init(
            "merge.run",
            "run a repo's merge queue now (no name: the PR's repo; all: every queue)",
            .selection,
            arguments: "[repo|all]"
        ),
        .init(
            "merge.queue",
            "show a repo's merge queue and its runs (no name: the PR's repo)",
            .selection,
            arguments: "[repo]"
        ),
        .init(
            "pilot.pause", "pause the PR (or the picked PRs), or resume: 30m, 1h, 4h, 1d, forever, off", .selection,
            arguments: "[duration]"
        ),
        .init("feedback.session", "start a new session from this PR", .selection),
        .init("diff.hunk.next", "next hunk", .selection),
        .init("diff.hunk.prev", "previous hunk", .selection),
        .init("diff.file.next", "next file", .selection),
        .init("diff.file.prev", "previous file", .selection),
        .init("diff.scope.next", "next scope: all, committed, staged, unstaged", .selection),
        .init("diff.scope.prev", "previous scope", .selection),
        .init(
            "diff.scope", "show one scope: all, committed, staged or unstaged (a click on the scope bar)", .selection,
            arguments: "all|committed|staged|unstaged"
        ),
        .init(
            "diff.source", "show the worktree, a pull request (acme/docs#12) or all the session's open PRs (pulls)",
            .selection, arguments: "worktree|pulls|owner/repo#N"
        ),
        .init("diff.source.next", "next source: the worktree, each open PR, all of them", .selection),
        .init("diff.source.prev", "previous source", .selection),
        .init("diff.source.menu", "open the scope menu: the worktree and the session's PRs", .selection),
        .init("diff.send", "send the notes in the batch to the agent, as one message", .selection),
        .init(
            "diff.threads",
            "open the diff on a PR at its first open review thread (the PR card's comment glyph)",
            .selection
        ),
        .init("diff.thread.next", "next open review thread of the pull request", .selection),
        .init("diff.thread.prev", "previous open review thread", .selection),
        .init(
            "diff.thread.pick",
            "send a review thread to the agent with the batch, or take it back out (its id)",
            .selection,
            arguments: "[id]"
        ),
        .init(
            "diff.thread.skip",
            "skip a review thread: left out for the agent, still open on GitHub (its id)",
            .selection,
            arguments: "[id]"
        ),
        .init("diff.note.edit", "edit a queued note (its id)", .selection, arguments: "id"),
        .init("diff.note.remove", "remove a queued note (its id)", .selection, arguments: "id"),
        .init(
            "diff.commit",
            "show one commit (cycles; a sha shows that one, all the whole branch)",
            .selection,
            arguments: "[sha|all]"
        ),
        .init("diff.split", "unified / split", .selection),
        .init("diff.back", "back to the list of files (a narrow window; ⎋ does the same)", .selection),
        .init(
            "diff.ask",
            "write a note on this line (or the selected lines): add it to the batch or send it",
            .selection
        ),
        .init("diff.ask.now", "ask the agent about this hunk (or the selected lines) now", .selection),
        .init("diff.copy", "copy path:line (path:first-last for selected lines)", .selection),
        .init("diff.edit", "open the file in the editor", .selection),
        .init(
            "repo.add",
            "add or clone a repo: the dialog, or the repo at a path added (kept in repo_paths outside the roots)",
            .selection,
            arguments: "[path]"
        ),
        .init("repo.reveal", "show the repo's folder in Finder", .selection),
        .init(
            "browse.tab",
            "Browse: between a repo's Issues & PRs, its Worktrees and How we work (or one by name)",
            .selection,
            arguments: "[issues|worktrees|notes]"
        ),
        .init("notes.open", "open How we work for the repo (the session's, or the one Browse is on)", .selection),
        .init("notes.add", "How we work: write a note for the repo's agents", .selection),
        .init("notes.edit", "How we work: edit the note under the cursor (↩ on a noticed one adds it now)", .selection),
        .init("notes.toggle", "How we work: switch the note under the cursor on or off", .selection),
        .init("notes.addnow", "How we work: add what heed noticed now, without waiting for the count", .selection),
        .init("notes.remove", "How we work: remove the note under the cursor (asks first)", .selection),
        .init("notes.more", "How we work: add notes after one more session", .selection),
        .init("notes.fewer", "How we work: add notes after one session fewer", .selection),
        .init("notes.auto", "How we work: heed adds notes by itself, on or off", .selection),
        .init(
            "notes.card.ok",
            "the note heed just added for you (right rail): OK, accept and hide the card (the note stays on, nothing is sent)",
            .selection
        ),
        .init("notes.card.edit", "the note heed just added for you (right rail): edit it", .selection),
        .init("notes.card.undo", "the note heed just added for you (right rail): remove it", .selection),
        .init(
            "notes.card.dismiss",
            "the note heed just added for you (right rail): hide the card for this session until it changes (the note stays on)",
            .selection
        ),
        .init(
            "undoes.ok",
            "the call-out Undoes a decision (right rail): OK, accept and hide it (the change stands, the decision is kept, nothing is sent)",
            .selection
        ),
        .init(
            "undoes.restore",
            "the call-out Undoes a decision (right rail): tell the agent which decision to put back",
            .selection
        ),
        .init(
            "undoes.replace",
            "the call-out Undoes a decision (right rail): changed on purpose, the old decision gives way",
            .selection
        ),
        .init("undoes.notrelated", "the call-out Undoes a decision (right rail): a false alarm", .selection),
        .init("undoes.open", "the call-out Undoes a decision (right rail): show the decision in full", .selection),
        .init(
            "undoes.dismiss",
            "the call-out Undoes a decision (right rail): hide it for this session until it changes (the decision is kept)",
            .selection
        ),
        .init("notes.sheet.done", "a note's sheet: save and close", .selection),
        .init("notes.sheet.edit", "a note's sheet: type the sentence (INSERT)", .selection),
        .init("notes.sheet.every", "a note's sheet: every agent reads it", .selection),
        .init("notes.sheet.claude", "a note's sheet: only Claude reads it", .selection),
        .init("notes.sheet.repos", "a note's sheet: list the org's other repos to read it in", .selection),
        .init(
            "notes.sheet.repo",
            "a note's sheet: read it in the listed repo with this number (or not)",
            .selection,
            arguments: "<n>"
        ),
        .init("notes.sheet.remove", "a note's sheet: remove the note (asks first)", .selection),
        .init("repo.scan", "refresh: rescan the repo roots", .selection),
        .init("worktree.new", "start work in the repo under the cursor", .selection),
        .init(
            "setup.review",
            "the setup heed detected for the repo's new worktrees: approve, edit or never",
            .selection
        ),
        .init(
            "repo.toolchain",
            "the repo's Toolchain page: what heed found and how it gets a worktree ready",
            .selection
        ),
        .init("toolchain.trust", "getting-ready card: trust the repo's setup and go on", .selection),
        .init(
            "toolchain.skip",
            "getting-ready card: skip what is left and start the agent now, told what did not run",
            .selection
        ),
        .init("toolchain.start", "getting-ready card: start the agent now (when it asks: trust and go on)", .selection),
        .init("toolchain.retry", "getting-ready card: run the step that failed again", .selection),
        .init(
            "toolchain.runanyway",
            "getting-ready card: run the setup that was skipped because the work is from an external contributor, after asking",
            .selection
        ),
        .init("toolchain.output", "getting-ready card: show or hide each step's command and output", .selection),
        .init("toolchain.dismiss", "getting-ready card: close it, the agent is running already", .selection),
        .init("toolchain.folder", "getting-ready card: clone into another folder instead", .selection),
        .init(
            "toolchain.cancel",
            "getting-ready card: cancel the session, removing the clone folder heed made for it",
            .selection
        ),
        .init("setup.approve", "approve the detected setup for the repo's new worktrees", .selection),
        .init("setup.never", "no setup for the repo's new worktrees, and no more proposals", .selection),
        .init("setup.edit", "edit the repo's setup commands (Settings, Orgs & repos)", .selection),
        .init(
            "repo.setup",
            "set up get it merged and get it green for the repo: sample its history, propose, validate, write config",
            .selection,
            arguments: "[repo]"
        ),
        .init("select.remove", "remove the selected worktrees, or the one under the cursor (asks first)", .selection),
        .init("select.pin", "pin selected", .selection),
        .init("select.copy", "copy paths", .selection),
        .init("select.open", "open the worktree's session, importing it when it has none", .selection),
        .init("select.shell", "open a shell, in a new tab, in the worktree under the cursor", .selection),
        .init("select.reveal", "show the worktree under the cursor in Finder", .selection),
    ] + WizardKeys.commands + RecallKeys.commands + PersonaKeys.commands + PanelKeys.commands + HandoverKeys
        .commands + HelperKeys
        .commands + SettingsKeys.commands + StatusKeys.commands + RailKeys.commands + GlanceKeys
        .commands + SessionsMenuKeys.commands

    public static let byName: [String: CommandSpec] = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })

    public static func spec(_ name: String) -> CommandSpec? { byName[name] }

    /// Commands that were renamed, old name to new: config.toml bindings and `:` still take the old name.
    public static let renamed: [String: String] = ["cleanup.sweep": "cleanup.run"]

    /// A binding's command line with a renamed command's new name (`cleanup.sweep` runs `cleanup.run`).
    public static func current(_ line: String) -> String {
        let invocation = CommandInvocation(parsing: line)
        guard let name = renamed[invocation.name] else { return line }
        return ([name] + invocation.arguments).joined(separator: " ")
    }

    /// Commands that only make sense as keys on the command line itself: `:` runs them but does not offer them.
    public static let keyOnly: Set<String> = ["command.submit", "command.complete", "command.complete.prev"]

    /// Names that start with `prefix`, for `:` completion.
    public static func complete(_ prefix: String) -> [CommandSpec] {
        all.filter { $0.name.hasPrefix(prefix) && !keyOnly.contains($0.name) }
    }
}
