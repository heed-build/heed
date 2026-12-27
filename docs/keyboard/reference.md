---
description: Every command and its default keys. Generated from the code.
---

# Key reference

Every command Heed has, with its default keys. Keys in parentheses apply in that mode or view only. Any
command can also be run by name on the command line (`:`), and any key changed in `config.toml`; see
[Customizing keys](customizing.md).

This page is generated from the code (`mise run shots`).

## Move & sessions

| Command | Keys | Does |
|---|---|---|
| `row.next` | `j`, `<Down>`, `j` (VISUAL) | next session / row |
| `row.prev` | `k`, `<Up>`, `k` (VISUAL) | previous session / row |
| `row.first` | `gg`, `gg` (VISUAL) | first session / row |
| `row.last` | `G`, `G` (VISUAL) | last session / row |
| `row.halfpage.down` | `<C-d>` | half a page down (ten rows) |
| `row.halfpage.up` | `<C-u>` | half a page up (ten rows) |
| `group.next` | `}` | first row of the next group (sidebar group, repo) |
| `group.prev` | `{` | first row of this group, or of the one before |
| `session.filter` | `/`, `<D-f>` (browse), `<D-f>` (browsebulk) | filter the current view (typed in the status bar; in a narrow window Sessions opens the session popover to type in) |
| `filter.clear` |  | clear the current view's filter |
| `session.attention` | `ga` | next session needing you; none: the first ask that is not a session |
| `asks.focus` `[text]` | `gN` | Needs you's asks that are not sessions (a goal's): the first, then the next, or the one with the text in it |
| `asks.leave` | `<Esc>` (asks), `<Esc>` (swarmask) | back from an ask to the session under the cursor |
| `asks.none` | `x` (asks), `zz` (asks), `gP` (asks), `gL` (asks), `x` (swarmask), `zz` (swarmask), `gP` (swarmask), `gL` (swarmask) | nothing: a key that acts on a session, while an ask is chosen |
| `session.park` | `zz`, `zz` (VISUAL) | park session |
| `session.close` | `x`, `x` (VISUAL) | close session, keep worktree |
| `session.delete` | `dd` (sessions), `dd` (sessionshelper), `dd` (sessionshelpers), `dd` (sessionspanel), `dd` (sessionspanelchat), `dd` (sessionspanelpr), `dd` (sessionspromote), `dd` (sessionsside), `dd` (sessionstoolchain) | delete session and its worktrees (asks first) |
| `session.import` `[path]` | `Iw` (sessions), `Iw` (sessionshelper), `Iw` (sessionshelpers), `Iw` (sessionspanel), `Iw` (sessionspanelchat), `Iw` (sessionspanelpr), `Iw` (sessionspromote), `Iw` (sessionsside), `Iw` (sessionstoolchain) | import a worktree Heed does not manage yet as a session |
| `session.import.path` | `Ip` (sessions), `Ip` (sessionshelper), `Ip` (sessionshelpers), `Ip` (sessionspanel), `Ip` (sessionspanelchat), `Ip` (sessionspanelpr), `Ip` (sessionspromote), `Ip` (sessionsside), `Ip` (sessionstoolchain) | import the worktree at a path (any repo, anywhere) |
| `session.import.agent` | `Ia` (sessions), `Ia` (sessionshelper), `Ia` (sessionshelpers), `Ia` (sessionspanel), `Ia` (sessionspanelchat), `Ia` (sessionspanelpr), `Ia` (sessionspromote), `Ia` (sessionsside), `Ia` (sessionstoolchain) | import an agent session (Claude Code, codex; any folder) and resume it |
| `session.pin` | `m` | pin / unpin session |
| `session.rename` `[title]` | `R` (sessions), `R` (sessionshelper), `R` (sessionshelpers), `R` (sessionspanel), `R` (sessionspanelchat), `R` (sessionspanelpr), `R` (sessionspromote), `R` (sessionsside), `R` (sessionstoolchain) | give the session your title, which heed keeps (no title: the command line opens with it) |
| `session.autoname` |  | let heed name the session again, from what it is doing |
| `session.kind` `[kind]` | `K` (sessions), `K` (sessionshelper), `K` (sessionshelpers), `K` (sessionspanel), `K` (sessionspanelchat), `K` (sessionspanelpr), `K` (sessionspromote), `K` (sessionsside), `K` (sessionstoolchain) | what the work is: feat, fix, refactor, docs, chore or plan (no argument: the next) |
| `session.back` | `''` | back to previous session |
| `session.mru.next` | `<C-Tab>`, `<C-Tab>` (INSERT) | the session you used before this one; hold ⌃ and tap again to walk further back through the ones you used |
| `session.mru.prev` | `<C-S-Tab>`, `<C-S-Tab>` (INSERT) | walk the other way through the sessions you used (forward from the oldest) |
| `session.agent` | `<CR>` (sessions), `<CR>` (sessionshelper), `<CR>` (sessionspanelchat) | INSERT into the session's agent pane (the focused pane when it has none) |
| `session.open` `<words>` |  | go to the session matching these words |
| `pin.jump` `<1-9>` | `'1`, `'2`, `'3`, `'4`, `'5`, `'6`, `'7`, `'8`, `'9` | jump to pinned session |
| `session.go` `<id>` |  | go to the session with this id (the two letters on its row) |
| `work.start` | `o` | start work |
| `work.start.panel` |  | start work in the floating panel, as the global shortcut does |
| `resume` |  | pick up where you left off: the sessions to resume, as on launch |
| `summary` | `gZ` | while you were away: what still waits on you, and what merged, ran, finished and closed |
| `work.again` | `O` | start work from this session's prompt |
| `chat.new` `[prompt]` | `gc` | start a chat: an agent in a scratch folder or one you pick, no repo or worktree |
| `chat.promote` |  | turn this chat into work: pick a repo, heed makes a worktree and hands the agent the chat |
| `agent.switch` `[agent] [model] [effort]` | `gA` | hand the session to another agent: stop its agent, start that one on a handoff prompt |
| `agent.resume` | `gu` (sessions), `gu` (sessionshelper), `gu` (sessionshelpers), `gu` (sessionspanel), `gu` (sessionspanelchat), `gu` (sessionspanelpr), `gu` (sessionspromote), `gu` (sessionsside), `gu` (sessionstoolchain) | resume the agent's conversation in a session: its own resume, or the latest conversation in the directory when heed kept no id; greyed out while an agent runs in it |
| `agent.resume.copy` | `gY` (sessions), `gY` (sessionshelper), `gY` (sessionshelpers), `gY` (sessionspanel), `gY` (sessionspanelchat), `gY` (sessionspanelpr), `gY` (sessionspromote), `gY` (sessionsside), `gY` (sessionstoolchain) | copy the exact command heed would run to resume this session's agent, with its injected hooks, to the clipboard |
| `agent.fresh` | `gf` (sessions), `gf` (sessionshelper), `gf` (sessionshelpers), `gf` (sessionspanel), `gf` (sessionspanelchat), `gf` (sessionspanelpr), `gf` (sessionspromote), `gf` (sessionsside), `gf` (sessionstoolchain) | start the agent again from the session's original prompt; greyed out while an agent runs in it |
| `agent.resume.dismiss` | `gq` (sessions), `gq` (sessionshelper), `gq` (sessionshelpers), `gq` (sessionspanel), `gq` (sessionspanelchat), `gq` (sessionspanelpr), `gq` (sessionspromote), `gq` (sessionsside), `gq` (sessionstoolchain) | hide the banner over this session ("agent is not running", or the offer to hand over) until heed restarts |
| `session.reconnect` | `gk` (sessions), `gk` (sessionshelper), `gk` (sessionshelpers), `gk` (sessionspanel), `gk` (sessionspanelchat), `gk` (sessionspanelpr), `gk` (sessionspromote), `gk` (sessionsside), `gk` (sessionstoolchain) | restart the agent of a session heed can't hear (its pane has no token it can check): the pane's process ends and the agent resumes in a new terminal |
| `view.insights` | `gh` | Insights: the dashboard first, then History, the ledger, the Mindmap and standups |
| `view.history` |  | Insights, as view.insights does (the name it had before) |
| `view.autopilot` | `gw` | Autopilot: Browse's tab for the repo (Where at every checkout), what heed does on its own there |
| `goal.jump` | `'g` | go to the session's goal; in Goals, to the goal of the session under the cursor |
| `trace.turn.next` | `j` (trace), `<Down>` (trace) | trace: the next turn |
| `trace.turn.prev` | `k` (trace), `<Up>` (trace) | trace: the previous turn |
| `trace.span.next` | `l` (trace), `<Right>` (trace) | trace: the next span in the turn |
| `trace.span.prev` | `h` (trace), `<Left>` (trace) | trace: the previous span in the turn |
| `wizard.row` `<delta>` | `j` (wizarddone), `k` (wizarddone), `<Down>` (wizarddone), `<Up>` (wizarddone), `j` (wizardinvite), `k` (wizardinvite), `<Down>` (wizardinvite), `<Up>` (wizardinvite), `j` (wizardplan), `k` (wizardplan), `<Down>` (wizardplan), `<Up>` (wizardplan) | wizard: the plan item or done-when line below (1) or above (-1) |
| `go.row` `<delta|row>` | `j` (wizardgo), `k` (wizardgo), `<Down>` (wizardgo), `<Up>` (wizardgo) | Getting it done: the row below (1) or above (-1): how granular, max budget, autonomy, Track on GitHub |
| `page.move` `<h|j|k|l>` | `h` (goalpage), `l` (goalpage), `j` (goalpage), `k` (goalpage) | the goal's page: h l the part before or after in time, j k the agent below or above (without a part: the goals) |
| `recall.page.next` | `]s` (recall) | Recall: the next page of the sidebar |
| `recall.page.prev` | `[s` (recall) | Recall: the previous page of the sidebar |
| `recall.org.next` | `]o` (recall) | Recall: the next org (its memory, and only its own, unless Only is off) |
| `recall.org.prev` | `[o` (recall) | Recall: the previous org |
| `personas.move` `<1|-1>` | `j` (personaadd), `k` (personaadd), `<Down>` (personaadd), `<Up>` (personaadd), `j` (personas), `k` (personas) | Personas: the persona below (1) or above (-1) |
| `panel.row` `<1|-1>` | `j` (sessionspanel), `k` (sessionspanel), `<Down>` (sessionspanel), `<Up>` (sessionspanel), `j` (sessionspanelpr), `k` (sessionspanelpr), `<Down>` (sessionspanelpr), `<Up>` (sessionspanelpr) | the panel's popover: the persona below (1) or above (-1) |
| `personas.signal` `<1|-1>` | `j` (personasessions), `k` (personasessions) | Personas in sessions: the milestone below (1) or above (-1) |
| `session.handover` `[agent] [note…]` | `gE` | hand the session's work to a different agent: a new session in the same worktree, started on a brief of what is done; the old one stays, marked handed over (no argument: pick the agent and write a note) |
| `session.handover.preview` `[agent]` |  | read the handover brief as it would be sent, before sending it (read-only, copyable) |
| `session.handover.copy` `[agent]` |  | copy the handover brief to the clipboard, to paste into any other tool |
| `side.move` `<1|-1>` | `j` (sessionsside), `k` (sessionsside), `<Down>` (sessionsside), `<Up>` (sessionsside) | the helper's pane: the loose end below (1) or above (-1) |
| `settings.row` `<1|-1>` | `j` (settings), `k` (settings) | Settings: the ring moves to the row below (1) or above (-1) |
| `settings.row.edge` `<first|last>` | `gg` (settings), `G` (settings) | Settings: the ring moves to the first (first) or last (last) row |
| `notices.row` `<1|-1>` | `j` (statuslog), `k` (statuslog), `<Down>` (statuslog), `<Up>` (statuslog) | the message log: the entry below (1) or above (-1) |
| `worktree.row` `<1|-1>` | `j` (statusworktree), `k` (statusworktree), `<Down>` (statusworktree), `<Up>` (statusworktree) | the worktree menu: the entry below (1) or above (-1) |
| `rail.port.down` | `j` (railports), `<Down>` (railports) | the Ports popover: the port below |
| `rail.port.up` | `k` (railports), `<Up>` (railports) | the Ports popover: the port above |
| `timeline.older` | `h` (railtimeline), `<Left>` (railtimeline) | the timeline: the version before the one shown |
| `timeline.newer` | `l` (railtimeline), `<Right>` (railtimeline) | the timeline: the version after the one shown |
| `timeline.down` | `j` (railtimeline), `<Down>` (railtimeline) | the timeline: the event below on the spine |
| `timeline.up` | `k` (railtimeline), `<Up>` (railtimeline) | the timeline: the event above on the spine |
| `popout.down` | `j` (railpopout), `<Down>` (railpopout) | the Pull requests and Issues popout: the row below |
| `popout.up` | `k` (railpopout), `<Up>` (railpopout) | the Pull requests and Issues popout: the row above |
| `rail.flyout.down` | `j` (railstrip), `<Down>` (railstrip) | the narrow rail's strip: the glyph below, opening its flyout |
| `rail.flyout.up` | `k` (railstrip), `<Up>` (railstrip) | the narrow rail's strip: the glyph above, opening its flyout |
| `rail.drawer.next` | `l` (raildrawer), `<Right>` (raildrawer) | the narrow rail's open drawer: the next item on the card (a PR, a loose end, an ask) |
| `rail.drawer.prev` | `h` (raildrawer), `<Left>` (raildrawer) | the narrow rail's open drawer: the item before it on the card |
| `glance.down` | `j` (glancepulls), `<Down>` (glancepulls), `j` (glancerepos), `<Down>` (glancerepos) | a row's popover: the row below |
| `glance.up` | `k` (glancepulls), `<Up>` (glancepulls), `k` (glancerepos), `<Up>` (glancerepos) | a row's popover: the row above |

## Panes & tabs

| Command | Keys | Does |
|---|---|---|
| `pane.left` | `h`, `<C-w>h` | focus pane left |
| `pane.right` | `l`, `<C-w>l` | focus pane right |
| `pane.up` | `<C-w>k` | focus pane above |
| `pane.down` | `<C-w>j` | focus pane below |
| `pane.split.right` | `<C-w>v` | split right |
| `pane.split.below` | `<C-w>s` | split below |
| `pane.zoom` | `<C-w>z` | zoom pane |
| `pane.close` | `<C-w>q` | close pane |
| `pane.plan` | `<C-w>p` | show or hide the session's plan beside the terminal |
| `pane.wider` | `<C-w>>` | widen the focused pane |
| `pane.narrower` | `<C-w><lt>` | narrow the focused pane |
| `pane.taller` | `<C-w>+` | make the focused pane taller |
| `pane.shorter` | `<C-w>-` | make the focused pane shorter |
| `pane.equalize` | `<C-w>=` | make every pane in the tab the same size |
| `tab.close` | `<C-w>c` | close the tab, every pane in it |
| `tab.next` | `gt` | next tab |
| `tab.prev` | `gT` | previous tab |
| `tab.new` | `gn` | new tab with shell |
| `tab.move.left` | `g<lt>` | move the tab left |
| `tab.move.right` | `g>` | move the tab right |
| `tab.go` `<n>` |  | go to tab n |
| `task.run` `[name]` | `!` | run a task in the Runs card under the agent: pinned, mise, make, package.json, and more (no name: pick one) |
| `task.rerun` | `g!` | run the session's last task again in the Runs card (the title bar's Run control) |
| `task.show` |  | show the Runs card at the last run: the running one, else the one that finished last |
| `task.stop` |  | stop the session's running task |
| `task.refresh` |  | read the session's tasks again (mise, make, package.json) |
| `task.run.tab` `[name]` |  | run a task in a terminal tab of its own, instead of the Runs card (no name: pick one) |
| `taskrun.send` | `a` (sessionsruns) | Runs: send the open run's output to the agent, typed without sending it |
| `taskrun.again` | `r` (sessionsruns) | Runs: run the open task again, in the same tab |
| `taskrun.stop` | `s` (sessionsruns) | Runs: stop the open run (⌃c in its terminal) |
| `taskrun.copy` | `y` (sessionsruns) | Runs: copy the open run's output |
| `taskrun.zoom` | `zo` (sessionsruns) | Runs: the card fills the column, or goes back under the agent |
| `taskrun.next` | `gt` (sessionsruns) | Runs: the next run's tab |
| `taskrun.prev` | `gT` (sessionsruns) | Runs: the previous run's tab |
| `taskrun.close` | `x` (sessionsruns) | Runs: close the open tab (stops its run) |
| `taskrun.close.finished` | `X` (sessionsruns) | Runs: close every tab whose run has ended |
| `taskrun.close.all` | `<C-x>` (sessionsruns) | Runs: close every tab, stopping what runs |
| `taskrun.leave` | `<Esc>` (sessionsruns) | Runs: back to the agent's pane |

## Views & overlays

| Command | Keys | Does |
|---|---|---|
| `view` `<sessions|browse|prs|watch|repos|insights|history|timeline|ledger|dashboard|mindmap|standup|goals|log>` |  | switch view |
| `view.sessions` | `gs` | sessions |
| `view.browse` | `gb` | browse: the issues and PRs of an org or a repo, searched on GitHub, the thread beside them |
| `view.prs` |  | pull requests |
| `view.watch` |  | Autopilot, as view.autopilot does (the view was Watch before) |
| `autopilot.cando` | `C` (autopilot), `C` (autopilotrepo), `C` (done), `C` (watch), `C` (watchhelper), `C` (where) | What heed can do: a card per thing it can do on its own, with what each does |
| `autopilot.where` | `W` (autopilot), `W` (autopilotrepo), `W` (done), `W` (watch), `W` (watchhelper), `W` (where) | Autopilot's tab at every checkout: each repo, and which capabilities are on there |
| `autopilot.now` | `N` (autopilot), `N` (autopilotrepo), `N` (done), `N` (watch), `N` (watchhelper), `N` (where) | Running now: the PRs heed is working on, in Browse's list with the run beside it |
| `autopilot.stalled` | `T` (autopilot), `T` (autopilotrepo), `T` (done), `T` (watch), `T` (watchhelper), `T` (where) | Stalled: the PRs heed stopped on, and why |
| `autopilot.done` | `D` (autopilot), `D` (autopilotrepo), `D` (done), `D` (watch), `D` (watchhelper), `D` (where) | Autopilot's Done: what heed did on its own, by day |
| `view.log` |  | the call log: every command and GitHub call heed made, how long it took, how it ended |
| `view.timeline` |  | Insights' History with every event as its own line (what the timeline was) |
| `view.dashboard` |  | Insights' dashboard: what the work amounted to over a range |
| `view.ledger` |  | Insights' ledger: a summary of each piece of work, kept after its worktree |
| `view.standup` |  | Insights' standup reports: your questions answered, one report per org |
| `view.mindmap` |  | Insights' Mindmap: the work grouped into campaigns, one Mindmap per org |
| `view.goals` | `gG` | goals: long-running work, what belongs to each goal, and its GOAL.md |
| `goal.overview` |  | Goals: back to the goal's page from GOAL.md and the other panes |
| `goal.doc` | `E` (goaldoc), `E` (goalevals), `E` (goallead), `E` (goalpage), `E` (goalpersonas), `E` (goalplan), `E` (goals), `E` (unassigned) | Goals: the goal's GOAL.md and its versions (again: the goal's page) |
| `goal.lead` | `L` (goaldoc), `L` (goalevals), `L` (goallead), `L` (goalpage), `L` (goalpersonas), `L` (goalplan), `L` (goals), `L` (unassigned) | Goals: the running goal's Lead page: the chat with the lead, and the rail |
| `goal.board` | `B` (goaldoc), `B` (goalevals), `B` (goallead), `B` (goalpage), `B` (goalpersonas), `B` (goalplan), `B` (goals), `B` (unassigned) | Goals: the running goal's Board: who does what, and its parts by state (again: the Lead) |
| `goal.unassigned` | `U` (goaldoc), `U` (goalevals), `U` (goallead), `U` (goalpage), `U` (goalpersonas), `U` (goalplan), `U` (goals), `U` (unassigned) | Goals › Unassigned: how heed put new work on goals, its asks, and goals it suggests (again: the overview) |
| `goal.personas` | `P` (goaldoc), `P` (goalevals), `P` (goallead), `P` (goalpage), `P` (goalpersonas), `P` (goalplan), `P` (goals), `P` (unassigned) | Goals: who the goal needs, why now, how much of their work they have looked at (again: the overview) |
| `goal.evaluations` | `X` (goaldoc), `X` (goalevals), `X` (goallead), `X` (goalpage), `X` (goalpersonas), `X` (goalplan), `X` (goals), `X` (unassigned) | Goals: stranger walks of the goal, their friction logs and scores, by lens (again: the overview) |
| `goal.swarm` | `S` (goaldoc), `S` (goalevals), `S` (goallead), `S` (goalpage), `S` (goalpersonas), `S` (goalplan), `S` (goals), `S` (unassigned) | Goals: the running goal's Plan: its parts by phase, the lead's questions, versions and steering (again: the Lead) |
| `overlay.item` | `go` | open the PR or issue under the cursor; in Sessions, the session's PR in the diff, at its first open thread (toggle) |
| `overlay.diff` | `gd` | diff overlay: commits, staged, unstaged |
| `overlay.help` | `?`, `<D-/>`, `?` (VISUAL), `<D-/>` (VISUAL), `<D-/>` (INSERT), `<D-/>` (COMMAND) | keys & states |
| `overlay.close` | `<Esc>`, `<Esc>` (approvals), `<Esc>` (diff), `<Esc>` (glancepulls), `<Esc>` (glancerepos), `<Esc>` (issue), `<Esc>` (pr), `<Esc>` (raildrawer), `<Esc>` (railpill), `<Esc>` (railpopout), `<Esc>` (railports), `<Esc>` (railstrip), `<Esc>` (railtimeline), `<Esc>` (sessionsmenu) | close overlay |
| `approvals.open` | `gy`, `gy` (approvals) | what agents ask permission for, from every session, oldest first (toggle) |
| `pr.session` | `gS` | jump from a PR to its session |
| `pr.track` `<url>` | `gU` | track a PR by URL |
| `pr.untrack` `[url]` |  | stop tracking a PR in this session (no rule adds it back) |
| `jump.back` | `<C-o>` | back |
| `open.browser` | `gB` | open in the browser: the item under the cursor; in Sessions its PR or issue (a picker when there are several, its repo when there are none); in Browse the item, or every picked one (asks above five) |
| `open.repo` | `gR` | open the repo under the cursor on GitHub |
| `links.pick` | `gl` | pick one of the session's PRs and issues to open in the browser |
| `issue.add` `[url]` | `gI` | link an issue to the session (its URL, or the copied one) |
| `issue.remove` `[url]` |  | take an issue off the session |
| `open.reader` | `<CR>`, `<CR>` (asks), `<CR>` (swarmask) | read the item, issue or PR |
| `cleanup.rules` |  | the cleanup settings (Settings › Worktrees › Cleanup) |
| `cleanup.run` | `gC` | clean up worktrees now: remove the ones idle past your cleanup settings (lists them and asks first) |
| `inspector.toggle` | `zi` | collapse / expand the inspector |
| `inspector.tackle` `[text]` |  | hand the session's loose end with this text to its agent (none: all of them) |
| `inspector.resolve` `<node> <text>` |  | mark a loose end done, on the Mindmap node it lives on |
| `inspector.copy` `<path>` |  | copy a path to the pasteboard |
| `sidebar.toggle` | `zs` | collapse / expand the sessions sidebar |
| `zen.toggle` | `zZ` | Zen: dock the window to the right screen edge at Side size, pinned; again: the old frame (a window already docked goes back to a roomy centred frame; each press says what it did) |
| `zen.quiet` | `zQ` | Zen at any size: the flat page, three columns and a status line on one flat field; again (not ⎋) leaves |
| `zen.appearance` |  | Zen's field: auto (follows the window), dark, light; each press moves to the next and saves [zen] appearance |
| `window.pin` | `zH` | float the window above other apps, or not |
| `terminal.larger` | `<D-=>`, `<D-+>`, `<D-=>` (INSERT), `<D-+>` (INSERT) | terminal text one step larger (12, 15, 18 pt) |
| `terminal.smaller` | `<D-->`, `<D-->` (INSERT) | terminal text one step smaller |
| `terminal.reset` | `<D-0>`, `<D-0>` (INSERT) | terminal text back to its default size |
| `rail.toggle` `[rail]` | `zl` | collapse / expand the left rail of this view to its glyphs (a rail's id names another) |
| `sidebar.titles` | `zt` | show session titles / worktree names in the sidebar rows |
| `sessions.group` `[status|repo|goal|none]` | `zG` (sessions), `zG` (sessionshelper), `zG` (sessionshelpers), `zG` (sessionspanel), `zG` (sessionspanelchat), `zG` (sessionspanelpr), `zG` (sessionspromote), `zG` (sessionsside), `zG` (sessionstoolchain) | group the sessions by status, repo, goal or not at all (no argument: the next) |
| `sessions.sort` `[attention|touched|idle|newest|name|size]` | `T` (sessions), `T` (sessionshelper), `T` (sessionshelpers), `T` (sessionspanel), `T` (sessionspanelchat), `T` (sessionspanelpr), `T` (sessionspromote), `T` (sessionsside), `T` (sessionstoolchain) | sort the sessions: attention, you recent first, idle longest, newest, name, size (no argument: next) |
| `sessions.rows` `[quiet|dense]` | `zR` (sessions), `zR` (sessionshelper), `zR` (sessionshelpers), `zR` (sessionspanel), `zR` (sessionspanelchat), `zR` (sessionspanelpr), `zR` (sessionspromote), `zR` (sessionsside), `zR` (sessionstoolchain) | quiet (two lines) or dense (one line) rows in the sidebar |
| `sessions.fold` | `za` (sessions), `za` (sessionshelper), `za` (sessionshelpers), `za` (sessionspanel), `za` (sessionspanelchat), `za` (sessionspanelpr), `za` (sessionspromote), `za` (sessionsside), `za` (sessionstoolchain) | fold or open the sidebar's group under the cursor |
| `goals.group` `[status|repo|none]` | `zG` (goaldoc), `zG` (goalpage), `zG` (goals) | group the goals by status, repo or not at all (no argument: the next) |
| `goals.sort` `[recent|progress|name]` | `zO` (goaldoc), `zO` (goalpage), `zO` (goals) | sort the goals: recent, progress or name (no argument: the next) |
| `goals.show` `[all|needs|running]` | `zF` (goaldoc), `zF` (goalpage), `zF` (goals) | show all goals, those that need you, or those running (no argument: the next) |
| `goals.rows` `[quiet|dense]` | `zR` (goaldoc), `zR` (goalpage), `zR` (goals) | quiet (two lines) or dense (one line) rows in the goals list |
| `goals.fold` | `za` (goaldoc), `za` (goalpage), `za` (goals) | fold or open the goals list's group under the cursor |
| `sessions.close.ready` | `X` (sessions), `X` (sessionshelpers), `X` (sessionspanel), `X` (sessionspanelchat), `X` (sessionspanelpr), `X` (sessionspromote), `X` (sessionsside), `X` (sessionstoolchain) | close every session in Can close (its PRs merged or closed, nothing left open), after asking |
| `config.edit` |  | open config.toml in $EDITOR |
| `tutor` `[lesson]` | `<D-T>`, `<D-T>` (INSERT) | the tutor: pick a lesson, or start one by name (tour, sessions, prs…) |
| `tutor.hide` `[all]` |  | hide the title bar's tutor reminder for this lesson (all: every reminder) |
| `host.open` | `gH` | hosts: the ones heed drives over ssh, and ones from ~/.ssh/config to add |
| `host.filter` `[host]` | `@` | narrow the view to one host (@devbox) |
| `host.roots` `[host]` |  | choose where heed looks for repos on a host |
| `agents.stop` |  | stop every agent and shell in every pane (with [sessions] persist = "zmx") |
| `tutor.back` |  | the tutor's previous step, the world as it was then |
| `tutor.skip` |  | skip the tutor's step |
| `tutor.exit` | `<D-.>`, `<D-.>` (INSERT) | leave the tutor; your sessions come back as they were |
| `update.check` |  | look for a new version of heed now (also :update) |
| `tools.detect` |  | find git and gh again (login shell PATH, usual places, [tools]) |
| `app.quit` |  | quit Heed |
| `settings.open` `[page] [tab]` | `<D-,>` | open Settings, on a page (general, notifications, updates, agents, model-calls, decisions, worktrees, goals, history, github, pilot, orgs, hosts, tools, keys; the old colors, cleanup, inference still work); orgs and pilot take a tab (green, merged, reviews, instructions), agents an agent and a tab (sessions, model-calls) |
| `settings.advanced` |  | Settings: show or hide the advanced settings (a set or refused one always shows) |
| `settings.modified` |  | Settings: show only what differs from heed's defaults, or every setting again |
| `settings.find` `<words>` |  | Settings: search every setting by name, description, page or config key (grace_seconds), every word matching |
| `whatsnew.show` |  | what's new in heed: the features and new settings since the version you last opened |
| `nudges.hide` `[always]` |  | hide the title bar's settings-worth-a-look pill until the next launch (always: for good) |
| `settings.configure` |  | Settings: Configure…, a profile, then the settings still worth deciding, then the changes to apply |
| `inference.setup` |  | set up heed's model calls and decisions (Settings › Model calls) |
| `inference.hide` `[always]` |  | hide the title bar's model call setup reminder until the next launch (always: for good) |
| `hunch.download` `[checkpoint]` |  | download (or resume) Hunch's model, english by default; says its size and license first |
| `hunch.cancel` `[checkpoint]` |  | stop Hunch's model download; hunch.download resumes it |
| `hunch.delete` `[checkpoint]` |  | delete Hunch's downloaded model and the head trained on it |
| `hunch.retrain` |  | train Hunch on your corrections now, in the background |
| `hunch.reset` |  | put Hunch back on its checkpoint's own head (the training set stays) |
| `hunch.screen` |  | have Hunch read the agent pane under the cursor now: working, waiting for input, stuck or done |
| `app.activate` |  | bring Heed's window to the front, as the global shortcut does |
| `welcome` |  | show the getting-started checks again |
| `history.list` | `H` (audit), `H` (dashboard), `H` (history), `H` (ledger), `H` (log), `H` (mindmap), `H` (standup), `H` (telemetry) | Insights' History: the work that ended, by day, each with its story (again: the dashboard) |
| `history.timeline` |  | History with every event as its own line (again: folded), as history.events |
| `history.ledger` | `L` (audit), `L` (dashboard), `L` (history), `L` (ledger), `L` (log), `L` (mindmap), `L` (standup), `L` (telemetry) | Insights' ledger: a summary of each piece of work (again: back to the dashboard) |
| `history.dashboard` | `D` (audit), `D` (dashboard), `D` (history), `D` (ledger), `D` (log), `D` (mindmap), `D` (standup), `D` (telemetry) | Insights' dashboard: what shipped, agent time, your bests, goals; where Insights opens |
| `history.standup` | `U` (audit), `U` (dashboard), `U` (history), `U` (ledger), `U` (log), `U` (mindmap), `U` (standup), `U` (telemetry) | Insights' standup: your questions answered per org (again: back to the dashboard) |
| `history.telemetry` | `T` (audit), `T` (dashboard), `T` (history), `T` (ledger), `T` (log), `T` (mindmap), `T` (standup), `T` (telemetry) | Insights' OpenTelemetry: the agents' own spans, latency, waits and cost (again: back to the dashboard) |
| `history.audit` | `A` (audit), `A` (dashboard), `A` (history), `A` (ledger), `A` (log), `A` (mindmap), `A` (standup), `A` (telemetry) | Insights' Audit: what heed and your agents did outside this Mac, and why (again: back to the dashboard) |
| `history.calls` | `C` (audit), `C` (dashboard), `C` (history), `C` (ledger), `C` (log), `C` (mindmap), `C` (standup), `C` (telemetry) | Insights' Calls: every command, GitHub call and model run heed made, how long each took (again: back to the dashboard) |
| `session.trace` `[session]` | `t` (sessions), `t` (sessionshelper), `t` (sessionshelpers), `t` (sessionspanel), `t` (sessionspanelchat), `t` (sessionspanelpr), `t` (sessionspromote), `t` (sessionsside), `t` (sessionstoolchain), `t` (trace), `<Esc>` (trace) | a session's trace from its agent's OpenTelemetry: its last turns, span by span (again: back) |
| `history.mindmap` | `M` (audit), `M` (dashboard), `M` (history), `M` (ledger), `M` (log), `M` (mindmap), `M` (standup), `M` (telemetry) | Insights' Mindmap: the work grouped into campaigns, per org (again: back to the dashboard) |
| `log.see` `[caller]` |  | Calls on one caller's calls, the newest failed one under the cursor (from a failure: see the call) |
| `goal.wizard` `[goal]` |  | Goals: walk the goal through the new-goal wizard (plan, done when, getting it done); where it was left, it resumes |
| `goal.tldr` | `T` (goaldoc), `T` (goalevals), `T` (goallead), `T` (goalpage), `T` (goalpersonas), `T` (goalplan), `T` (goals), `T` (tldr), `<Esc>` (tldr), `q` (tldr), `T` (unassigned), `T` (wizarddone), `T` (wizardgo), `T` (wizardplan), `T` (wizardraw) | the goal's TL;DR: each step's summary, what is settled, what is still open (toggle) |
| `view.recall` | `gr` | Recall: ask your history, and browse what heed remembered, one org at a time |
| `recall.page` `<ask|browse|components|decisions|gotchas|neverTackled|revisit|changed|howYouWork>` |  | Recall: go to a page of the sidebar |
| `recall.component` `<name>` |  | Recall: open a component's page |
| `recall.notes` | `w` (recall) | Recall: How you work: open the repo's How we work tab |
| `personas.open` |  | Settings › Personas: the people heed asks for a view, in one library |
| `personas.sessions` | `s` (personas), `s` (personasessions), `<Esc>` (personasessions) | Settings › Personas: the library, or when personas look at sessions |
| `helpers.loose` | `ge` | the loose-ends helper: a pane beside the terminal that reads what is left (follow-ups, open review threads, red CI, saved work, loose ends nobody tackled) and works through each with you; again: close it |
| `settings.search` | `/` (settings), `<D-f>` (settings) | Settings: type in the search field (FILTER); what it holds stays |
| `settings.keys` | `F` (settings) | Settings: show the keys, or hide them again |
| `settings.close` | `<Esc>` (settings) | Settings: clear the search, or else close Settings and go back to the view you were in |
| `notices.log` | `gm`, `gm` (statuslog), `<Esc>` (statuslog) | the message log: everything the status card said this session, with its source and age (again: close it) |
| `notices.details` | `gD` | the message log, open on the newest failure: what happened, why, the command, its output, what to do |
| `worktree.menu` | `gp`, `gp` (statusworktree), `<Esc>` (statusworktree) | the status card's worktree menu: reveal, copy the path, a shell, the editor, update, push |
| `worktree.sync` | `gz`, `gz` (statusworktree) | the status card's sync button: the worktree menu, on update or push (ahead, behind, changed files) |
| `rail.pill` `[why|affects|how|repos]` | `zy`, `<Tab>` (railpill), `l` (railpill), `zy` (railpill) | the Summary's pills: open Why, Affects, How or the repos beside it; with none open, the first; again, the next |
| `rail.ports` | `gx`, `gx` (railports) | the rail's Ports popover: each port's process, pid, status and age (again: close it) |
| `rail.timeline` | `gV`, `gV` (railtimeline) | the timeline: the session's spine of events and each version of its summary (again: close it) |
| `rail.pulls` | `gQ` | the Pull requests popout: every PR the session tracks, grouped (again: close it) |
| `rail.issues` | `gi` | the Issues popout: every issue the session links, grouped (again: close it) |
| `rail.flyout` `[summary|pulls|issues|ports|looseEnds]` | `zA`, `zA` (raildrawer), `zA` (railstrip) | the right rail when it is narrow: with the strip, move onto its glyphs (a kind opens that card's flyout; again: close it); with the drawer, open it at the next-up card (again: close it) |
| `rail.drawer.full` | `f` (raildrawer) | the narrow rail's open drawer: grow the card to a sheet over the terminal, or back to the card |
| `glance.pulls` | `zP`, `zP` (glancepulls) | the session's open PRs from its row: a row each with its checks and comments |
| `glance.repos` | `zB`, `zB` (glancerepos) | the session's other repos from its row: the prompt it was given and each repo's state (again: close it) |
| `rowcard.show` | `zI` | the focused session row's card: what it is doing, summary, prompt, repos and PRs |
| `sessions.menu` `<group|sort|filter|view>` |  | open the Group, Sort, Filter or View choices in the bar at the foot of the Sessions rail (again: close them) |
| `sessions.reverse` | `r` (sessionsmenu) | turn the sessions' sort order round |
| `sessions.repos.open` | `zb` (sessions), `zb` (sessionshelper), `zb` (sessionshelpers), `zb` (sessionspanel), `zb` (sessionspanelchat), `zb` (sessionspanelpr), `zb` (sessionspromote), `zb` (sessionsside), `zb` (sessionstoolchain) | open Browse on All checkouts, Issues & PRs: the repos button at the foot of the Sessions rail |
| `sessions.worktrees.open` | `zW` (sessions), `zW` (sessionshelper), `zW` (sessionshelpers), `zW` (sessionspanel), `zW` (sessionspanelchat), `zW` (sessionspanelpr), `zW` (sessionspromote), `zW` (sessionsside), `zW` (sessionstoolchain) | open Browse on All checkouts, Worktrees: every worktree, grouped by repo (the worktrees button at the foot of the Sessions rail) |

## Modes

| Command | Keys | Does |
|---|---|---|
| `mode.normal` | `<Esc>` (VISUAL), `<C-\\>` (INSERT), `<S-Esc>` (INSERT), `<Esc>` (COMMAND) | back to NORMAL |
| `mode.insert` | `i` | INSERT into the focused pane |
| `mode.visual` | `v`, `V` | VISUAL: select, then act |
| `mode.command` | `:` | COMMAND line |
| `mode.hint` | `F`, `f` | HINT: labels and keys on screen, jump to anything |
| `hint.insert` |  | jump and enter INSERT (in HINT, an uppercase label does it) |
| `command.submit` | `<CR>` (COMMAND) | run the command line |
| `command.complete` | `<Tab>` (COMMAND), `<Down>` (COMMAND) | complete, or the next match |
| `command.complete.prev` | `<S-Tab>` (COMMAND), `<Up>` (COMMAND) | the previous match |

## Selection

| Command | Keys | Does |
|---|---|---|
| `autopilot.move` `<h|j|k|l>` | `h` (autopilot), `j` (autopilot), `k` (autopilot), `l` (autopilot), `<Left>` (autopilot), `<Down>` (autopilot), `<Up>` (autopilot), `<Right>` (autopilot), `j` (autopilotrepo), `k` (autopilotrepo), `<Down>` (autopilotrepo), `<Up>` (autopilotrepo), `h` (where), `j` (where), `k` (where), `l` (where), `<Left>` (where), `<Down>` (where), `<Up>` (where), `<Right>` (where) | Autopilot: move between cards (Can do) or cells (Where) |
| `autopilot.on` `[capability] [repo]` | `y` (autopilot), `y` (autopilotrepo), `y` (where) | Autopilot: turn the capability on here (the repo in Where; its default on Can do) |
| `autopilot.ask` | `a` (autopilotrepo), `a` (where) | Autopilot: have the capability ask you first here |
| `autopilot.off` | `x` (autopilot), `x` (autopilotrepo), `x` (where) | Autopilot: turn the capability off here |
| `autopilot.everywhere` | `Y` (autopilot), `Y` (autopilotrepo) | Autopilot: turn the capability on in every repo |
| `autopilot.open` | `<CR>` (autopilot), `<CR>` (autopilotrepo), `<CR>` (done), `<CR>` (watch), `<CR>` (watchhelper), `<CR>` (where) | Autopilot: what the card did (Can do), the repo's worktrees (Where), read the PR (Now and Done) |
| `autopilot.settings` | `S` (autopilot), `S` (autopilotrepo), `S` (where) | Autopilot: open the Settings page of the capability |
| `autopilot.what` `[capability]` | `t` (done) | Done: every capability, or the next one (or one by name) |
| `autopilot.repo` `[repo]` | `r` (done) | Done: every repo, or the next one (or one by name) |
| `approvals.next` | `j` (approvals), `<Down>` (approvals) | approvals: the next request |
| `approvals.prev` | `k` (approvals), `<Up>` (approvals) | approvals: the request before |
| `approvals.allow` | `y` (approvals) | approvals: allow the selected request; the next one is selected |
| `approvals.deny` `[reason]` | `n` (approvals) | approvals: deny the selected request, telling the agent why when given |
| `approvals.deny.reason` | `t` (approvals) | approvals: deny the selected request with a reason you type |
| `approvals.always` | `a` (approvals) | approvals: allow, and save the agent's own allow rule in this repo (Claude Code) |
| `approvals.allow.all` | `Y` (approvals) | approvals: allow every request heed can answer |
| `approvals.deny.all` | `N` (approvals) | approvals: deny every request heed can answer |
| `approvals.allow.read` | `r` (approvals) | approvals: allow every read-only request inside its worktree |
| `approvals.session` | `gS` (approvals) | approvals: go to the selected request's session |
| `select.toggle` | `<Space>` (VISUAL), `<Space>` (browse), `<Space>` (browsebulk), `<Space>` (prs), `<Space>` (watch), `<Space>` (watchhelper) | toggle row |
| `history.reopen` | `R` (dashboard), `R` (history), `<CR>` (history), `R` (ledger), `<CR>` (ledger) | reopen: resume, recreating the worktree if needed |
| `history.again` | `O` (history) | start a new session from this prompt |
| `history.outcome` `[outcome]` | `t` (history) | History: the next outcome filter, or one by name (all, merged, …) |
| `history.sort` `[column|reverse]` | `s` (history) | History: sort each day by the next column (ended, outcome, open for), or by one by name; the column already sorted turns round |
| `history.events` | `e` (history) | History: every event as its own line, or folded into its piece of work again |
| `timeline.kind` `[kind]` | `K` (history) | History: every kind, or one (sessions, worktrees, prs, questions, chats) |
| `timeline.repo` `[name]` | `r` (history) | History: every repo, or the next one |
| `timeline.where` `[local|host]` | `w` (history) | History: everywhere, this Mac, or a host |
| `timeline.gone` | `c` (history) | History: show or hide removed worktrees |
| `audit.grants` | `<Tab>` (audit) | Audit: the grants heed gave for good (Always rules, trust), or the actions again |
| `audit.revoke` | `d` (audit) | Audit: take back the grant under the cursor (asks first) |
| `audit.session` | `<CR>` (audit) | Audit: the session the action under the cursor came from |
| `audit.export` |  | Audit: write its record to a JSON lines file you pick |
| `telemetry.range` `[range]` | `r` (telemetry) | OpenTelemetry: the next range (15 m, 1 h, 6 h, 24 h, 7 d), or one named (30m) |
| `telemetry.agent` `[agent]` | `a` (telemetry) | OpenTelemetry: only the next agent, then all again (or the one named) |
| `telemetry.repo` `[repo]` | `p` (telemetry) | OpenTelemetry: only the next repo, then all again (or the one named) |
| `telemetry.model` `[model]` | `m` (telemetry) | OpenTelemetry: only the next model, then all again (or the one named) |
| `telemetry.kind` `[kind]` | `K` (telemetry) | OpenTelemetry: which spans the table lists: turns, tools, waits and model; all; one kind |
| `telemetry.live` | `l` (telemetry) | OpenTelemetry: stop or start redrawing as spans arrive |
| `telemetry.open` | `<CR>` (telemetry) | OpenTelemetry: the span's session's trace, on its turn |
| `telemetry.proxy.off` | `P` (telemetry) | OpenTelemetry: stop forwarding agents you set up yourself through heed ([telemetry] proxy = false) |
| `telemetry.banner.hide` | `x` (telemetry) | OpenTelemetry: put the forwarding banner away until heed starts again |
| `standup.run` | `S` (standup) | standup: write a report for this org now |
| `standup.copy` `[plain]` | `y` (standup) | standup: copy the answer to the question shown (all with none), as markdown |
| `standup.copy.all` `[plain]` | `Y` (standup) | standup: copy the whole report, as markdown |
| `standup.question` | `t` (standup) | standup: show one question's answers, the next, or all again |
| `standup.org.next` | `]o` (standup) | standup: the next org's reports (personal last) |
| `standup.org.prev` | `[o` (standup) | standup: the previous org's reports |
| `dashboard.range` `[days]` | `r` (dashboard) | dashboard: the next range (7 days, 4 weeks, 12 weeks), or one in days or weeks (2w) |
| `goal.new` `[title]` | `n` (goallead), `n` (goalpage), `n` (goals) | new goal: a title and what it is (on a session: from its prompt, and the session on it) |
| `goal.attach` `<goal>` |  | put the session or chat on a goal (no goal: the command line opens to pick one) |
| `goal.promote` | `gP`, `<Esc>` (sessionspromote) | make the session a goal: what it becomes, its merged PRs done, then its plan step (again or ⎋: close) |
| `goal.promote.go` | `<CR>` (sessionspromote), `<D-CR>` (sessionspromote) | Make it a goal: the goal made with the session on it as part 1, its plan step opens |
| `goal.promote.skip` | `s` (sessionspromote) | Make it a goal: stop waiting for the agent's handoff and make the goal from the session's prompt |
| `goal.promote.dismiss` | `x` (sessionspromote) | not now: close Make it a goal's popover and set this session aside as a goal |
| `goal.detach` | `x` (goaldoc), `x` (goalpage), `x` (goals) | take the session or chat off its goal |
| `goal.archive` | `a` (goaldoc), `a` (goalpage), `a` (goals) | archive the goal (again: bring it back) |
| `goal.delete` | `D` (goaldoc), `D` (goalpage), `D` (goals) | delete an archived goal for good: what was on it stays as unassigned work (archive it first) |
| `goal.open` | `<CR>` (goaldoc), `<CR>` (goalevals), `<CR>` (goallead), `<CR>` (goalpersonas), `<CR>` (goalplan), `<CR>` (goals), `<CR>` (unassigned) | Goals: what belongs to the goal; on a session or chat, go to it |
| `goal.focus` | `<Tab>` (goaldoc), `<S-Tab>` (goaldoc), `<Tab>` (goalevals), `<S-Tab>` (goalevals), `<Tab>` (goallead), `<S-Tab>` (goallead), `<Tab>` (goalpage), `<S-Tab>` (goalpage), `<Tab>` (goalpersonas), `<S-Tab>` (goalpersonas), `<Tab>` (goalplan), `<S-Tab>` (goalplan), `<Tab>` (goals), `<S-Tab>` (goals) | Goals: between the goals and what belongs to the goal |
| `goal.edit` | `e` (goaldoc), `e` (goalpage), `e` (goals) | edit the goal's GOAL.md in place; each save is a new version |
| `goal.restore` `<version>` |  | make one of the goal's GOAL.md versions current again (as a new version) |
| `goal.plan` |  | Goals: ask the planner for the goal's items now |
| `goal.proposal.accept` | `y` (goaldoc) | GOAL.md: yes to the first change waiting (or the one clicked) |
| `goal.proposal.reject` | `n` (goaldoc) | GOAL.md: no to the first change waiting (or the one clicked) |
| `goal.proposal.edit` `[text]` | `c` (goaldoc) | GOAL.md: reword the first change waiting, then accept it (no text: the command line) |
| `goal.undo` | `u` (goaldoc) | GOAL.md: take back the last change heed made on its own |
| `goal.sharpen` | `w` (goaldoc), `w` (goalpage), `w` (goals) | GOAL.md: ask a model to sharpen the goal; what it suggests waits for you |
| `goal.guide` |  | Goals: hide the goal's next-steps card (it comes back if a step it ticked off goes back), or show it again |
| `goal.ask.yes` | `y` (asks), `y` (swarmask), `y` (unassigned) | yes: on the goal heed proposed (on a suggested goal: make it) |
| `goal.ask.no` | `n` (asks), `n` (swarmask), `n` (unassigned) | no: not on that goal, and heed learns it (on a suggested goal: drop it) |
| `goal.ask.move` `<goal>` | `m` (asks), `m` (swarmask), `m` (unassigned) | on another goal instead, and heed learns it was not the one it proposed |
| `goal.ask.ignore` | `i` (asks), `i` (unassigned) | leave things like this on no goal, and heed learns to (an ignore rule) |
| `goal.unassigned.how` | `g?` (unassigned) | Unassigned: show or hide how heed puts work on goals (shown on its own only while nothing waits for you) |
| `goal.attach.undo` | `u` (goalpage), `u` (goals), `u` (unassigned) | take heed's last attachment off again, and heed learns it (a never rule) |
| `goal.attach.find` |  | look for the session's goal now: rules, signals, the model when unsure |
| `goal.bar` `<lens> <bar|off|auto|+step|-step>` |  | pin a quality bar for the goal: a lens and 0–10 (or +0.5, -0.5 to step it), off to drop the lens, auto for the profile's |
| `goal.bars.accept` |  | Reviewers: these quality bars are right for the goal (recorded as yours; the first steps tick off on it) |
| `goal.mirror` | `M` (goaldoc), `M` (goalevals), `M` (goallead), `M` (goalpage), `M` (goalpersonas), `M` (goalplan), `M` (goals), `M` (unassigned) | mirror the goal to GitHub (its tracker checked first; heed keeps it up to date); again: stop |
| `goal.tracker` `[org/name|none]` |  | the repo the goal mirrors to on GitHub, checked read-only first (none: no tracker) |
| `goal.mirror.sync` |  | sync the goal's GitHub issues now and read them back |
| `goal.mirror.open` |  | open the goal's meta issue on GitHub (on a card: its sub-issue) |
| `goal.mirror.yes` | `Y` (goaldoc), `Y` (goalevals), `Y` (goallead), `Y` (goalpage), `Y` (goalpersonas), `Y` (goalplan), `Y` (goals), `Y` (unassigned) | a colleague's change on GitHub: yes, the item follows it |
| `goal.mirror.no` | `K` (goaldoc), `K` (goalevals), `K` (goallead), `K` (goalpage), `K` (goalpersonas), `K` (goals), `K` (unassigned) | a colleague's change on GitHub: no, heed puts the sub-issue back |
| `goal.source.add` `[query]` |  | a GitHub query the goal's items come from, one item per PR or issue (prs org/repo, issues org/repo, label <name>, reviews, milestone <title> org/repo, or a search); none: the source dialog |
| `goal.source.remove` `[id]` |  | take a source off the goal (its items stay, marked) |
| `goal.source.edit` `<id> [query]` |  | change a source's query and rule (its items stay; none: the source dialog) |
| `goal.source.rule` `<id> <rule>` |  | what done means for a source's items: merged, closed, reviewed (by you) or green |
| `goal.source.accept` | `y` (goalpage), `y` (goals) | yes to the source heed proposes for the goal |
| `goal.source.dismiss` |  | no to the source heed proposes (not proposed again) |
| `goal.source.sync` |  | sync the goal's sources with GitHub now |
| `goal.reopen` |  | not done yet: undo heed marking the goal done (held until something new) |
| `swarm.new` `[title]` |  | new goal run: a new goal through the wizard (a goal with lanes is a goal run; Go starts it); same as n in Goals |
| `swarm.start` |  | start the work: its wizard, where Split puts its parts on agents and Go starts them |
| `swarm.stop` |  | stop the goal's run: nothing more starts, its plan and steering stay readable |
| `swarm.pause` | `p` (goallead) | pause the goal's run (again: resume): nothing more starts, workers at work finish their turn |
| `swarm.approve` | `A` (goalplan) | approve the run's plan (or the change waiting for you): its tasks become items |
| `swarm.accept` | `y` (goalplan) | yes to the plan change waiting for you: it becomes the approved plan |
| `swarm.task.pause` | `p` (goalplan) | pause the goal task under the cursor (again: resume): its worker stops, its worktree stays |
| `swarm.task.swap` `<agent[:model]>` | `t` (goalplan) | hand the goal task under the cursor to another agent; a working worker hands over its worktree |
| `swarm.task.host` `<host|local|->` |  | where the goal task under the cursor runs: a host, local for this Mac, or - for where the run runs |
| `swarm.host` `<host|local>` |  | where the new run runs, in its form: a host, or local for this Mac |
| `swarm.task.open` `[part]` | `s` (goalplan) | a goal task's worker: its tab (the task under the cursor, or the one named) |
| `swarm.land` | `b` (goalplan) | move the task under the cursor's stacked PR to where the PR it stacks on merged (again after gh refused) |
| `swarm.order` | `m` (goalplan) | the run's plan in merge order (what each task waits for merges first), or by phase again |
| `swarm.reject` `[why]` | `n` (goalplan) | no to the plan change waiting for you; the lead hears why |
| `swarm.task.edit` | `e` (goalplan) | edit the plan's task under the cursor: a new plan version |
| `lead.say` `[text]` | `i` (goallead) | Goals: type to the lead (⎋ leaves the field, ↩ sends); with words, they start the message |
| `lead.jump` |  | Goals: the Lead page, at the first question or proposal that waits for you |
| `lead.pace` | `s` (goallead) | Goals: ask the lead to change the pace; it answers with the time and the spend |
| `lead.restart` |  | Goals: start the goal's lead again, from its saved chat |
| `goal.summary` |  | Goals: a finished goal's summary (again: back to its message) |
| `rail.filter` |  | Goals: filter the running goal's parts and PRs by text (⎋ clears) |
| `rail.agent` `<agent>` |  | Goals: show or hide one agent's parts and PRs on the rail |
| `rail.fold` `<section>` |  | Goals: fold or open one section of the rail |
| `board.pick` `<part>` |  | Goals: highlight a part on the Board and its list |
| `lead.updates` `[card|prose]` |  | Goals: the lead's status updates as cards or as prose (no word: the other one) |
| `item.expand` `<item>` |  | Goals: open or fold a plan item on the Plan page |
| `item.edit` `<item>` |  | Goals: change a plan item's description; the parts that have not started are split again |
| `worker.open` `<part>` |  | Goals: a part at work: what its agent does, its files, its PR |
| `swarm.task.retry` `[part]` |  | retry a stalled part: its agent starts again |
| `swarm.task.add` `[title]` | `a` (goallead), `a` (goalplan) | add a task after the one under the cursor, in its phase: a new plan version |
| `swarm.task.move` `<1|-1>` | `J` (goalplan), `K` (goalplan) | move the plan's task down (1) or up (-1); past its phase, into the next |
| `swarm.task.drop` | `x` (goalplan) | drop the plan's task under the cursor; nothing waits for it any more |
| `swarm.replan` `[feedback]` | `r` (goalplan) | ask the run's lead to re-plan, with your feedback |
| `swarm.answer` `[answer]` | `i` (goalplan), `i` (swarmask) | answer the goal question under the cursor (Needs you, the plan's log), else the first open one; on one someone else answered, an overrule |
| `swarm.answer.option` `<n>` | `1` (goallead), `2` (goallead), `3` (goallead), `4` (goallead), `5` (goallead), `6` (goallead), `7` (goallead), `8` (goallead), `9` (goallead), `1` (goalplan), `2` (goalplan), `3` (goalplan), `4` (goalplan), `5` (goalplan), `6` (goalplan), `7` (goalplan), `8` (goalplan), `9` (goalplan), `1` (swarmask), `2` (swarmask), `3` (swarmask), `4` (swarmask), `5` (swarmask), `6` (swarmask), `7` (swarmask), `8` (swarmask), `9` (swarmask) | answer the goal question under the cursor (else the first open one) with its option n (1 is the first) |
| `swarm.controller` | `c` (goalplan), `c` (swarmask) | hand the goal question under the cursor to heed's controller: it answers what is within its authority and suggests an answer for what is yours |
| `swarm.similar` | `A` (swarmask) | make your next answer to the goal question under the cursor the answer to similar questions too |
| `swarm.overrule` `[answer]` |  | answer again the goal question under the cursor that someone else answered |
| `swarm.log.who` `[actor]` | `w` (goalplan) | the steering log by who decided: everyone, you, the controller, the lead, agents, heed |
| `swarm.log.jump` | `q` (goalplan) | from a steering row to the question it is about, from a question to its answer; elsewhere to the log |
| `swarm.send` `<to> <text>` |  | a message to a goal run agent (a task's number, lead, or @all), typed in once it is idle |
| `swarm.diff` | `d` (goalplan) | the plan version under the cursor's whole diff against the one before (again: short) |
| `swarm.restore` `[version]` | `u` (goalplan) | make a plan version current again, as a new version |
| `swarm.followup` | `F` (goaldoc), `F` (goallead), `F` (goalpage), `F` (goalplan), `F` (goals) | start a follow-up run on the goal: the last one's team and limits, its follow-ups for the lead (the form first) |
| `swarm.summary` |  | the run's end-of-build summary: written again from its record, and the lead asked to write its part |
| `swarm.stuck` `<estimate|errors|quiet|peer|you> <value>` |  | when the goal's run counts a worker as stuck: estimate (×), errors, quiet, peer and you (minutes) |
| `swarm.merge` `<off|auto|heed|repo>` |  | get it merged for the goal's run's PRs: off, auto, heed, or repo (each PR's repo says; the default). In merge order either way |
| `swarm.rule.delete` `[rule number]` |  | delete one of the goal's repeat rules: the controller stops answering with it |
| `review.recheck` `[reviewer]` | `r` (goaldoc), `r` (goalpage), `r` (goals) | re-check: the reviewer under the cursor looks again now (elsewhere in Goals: every reviewer the goal needs) |
| `reviewer.spawn` `[kind]` |  | spawn a reviewer on the goal, as the spawn panel says (or of the kind given) |
| `reviewer.remove` `<reviewer>` |  | take a reviewer off the goal (its history stays) |
| `persona.session` | `s` (goalpersonas) | start a session as the persona under the cursor: Start work, filled in |
| `persona.chat` | `c` (goalpersonas) | start a chat with the persona under the cursor, seeded with it, the goal and why |
| `persona.reviewer` | `N` (goalpersonas) | spawn the persona under the cursor as a reviewer: read-only, it looks now |
| `persona.edit` | `e` (goalpersonas) | edit the persona's file in place (again, ⎋ or ⌘S: save it) |
| `persona.derive` | `r` (goalpersonas) | work out again who the goal needs, now (one of the goal's model calls) |
| `persona.share` | `p` (goalpersonas) | copy the persona's file to the shared library, for other goals |
| `persona.use` `<persona>` |  | put a persona from the shared library on the goal (a copy) |
| `eval.fix` | `s` (goalevals) | start a session to fix the friction under the cursor: Start work, filled in |
| `eval.accept` | `A` (goalevals) | accept the friction under the cursor (again: open it) |
| `eval.rewalk` `[lens]` | `r` (goalevals) | walk again now, in a fresh clone: the lens picked (after a fix, to see whether it helped) |
| `eval.lens` `<1|-1|lens>` | `h` (goalevals), `l` (goalevals) | Evaluations: pick a lens, the next (1), the one before (-1) or one by name |
| `ledger.summarize` | `S` (ledger) | write the ledger summary of this work now |
| `ledger.version.older` | `<lt>` (ledger) | ledger: show the version of this entry before the one shown |
| `ledger.version.newer` | `>` (ledger) | ledger: show the version of this entry after the one shown |
| `mindmap.in` | `l` (mindmap) | Mindmap: into what the node under the cursor holds |
| `mindmap.out` | `h` (mindmap) | Mindmap: out to the node that holds this one |
| `mindmap.less` | `-` (mindmap) | Mindmap: draw one level less to the right |
| `mindmap.more` | `=` (mindmap) | Mindmap: draw one level more to the right |
| `mindmap.org.next` | `]o` (mindmap) | Mindmap: the next org's Mindmap (personal last) |
| `mindmap.org.prev` | `[o` (mindmap) | Mindmap: the previous org's Mindmap |
| `mindmap.accept` | `y` (mindmap) | Mindmap: keep the suggested placement as it is, or the decisions an agent proposed |
| `mindmap.decline` | `N` (mindmap) | Mindmap: drop the decisions an agent proposed on the node |
| `mindmap.done` | `x` (mindmap) | Mindmap: mark the node's first open follow-up done |
| `mindmap.pin` | `p` (mindmap) | Mindmap: pin the node's first decision so it shows above it (again: unpin) |
| `mindmap.nest` | `>` (mindmap) | Mindmap: put the node in a new group with its next sibling |
| `mindmap.lift` | `<` (mindmap) | Mindmap: lift the node out of what holds it |
| `mindmap.rename` `[title]` | `r` (mindmap) | Mindmap: rename the node (no title: the command line opens with it) |
| `mindmap.move` `[title|top]` | `m` (mindmap) | Mindmap: move the node into a campaign or group by its title (top: to the top) |
| `mindmap.join` `[title]` | `J` (mindmap) | Mindmap: move everything in the node into another by its title, and drop it |
| `mindmap.name` | `S` (mindmap) | Mindmap: name campaigns for the work waiting in Unsorted now |
| `mindmap.open` | `<CR>` (mindmap) | Mindmap: a piece of work's ledger entry |
| `mindmap.goal` | `n` (mindmap) | Mindmap: make a goal of this campaign, its work on it and its GOAL.md drafted |
| `mindmap.link.next` | `]l` (mindmap) | Mindmap: to the next node this one links to (led to, same files) |
| `mindmap.link.prev` | `[l` (mindmap) | Mindmap: to the previous node this one links to |
| `mindmap.session` `[prompt]` | `s` (mindmap) | Mindmap: start a session on this node, told what was decided and what is open here |
| `ledger.edit` `[text]` | `E` (ledger) | edit the ledger entry's summary (no text: the command line opens with it) |
| `log.kind` `[all|kind]` | `t` (log) | call log: all, or one kind (shell, github, llm, decide) |
| `log.failed` | `x` (log) | call log: only calls that failed, or all |
| `log.slow` | `s` (log) | call log: only slow calls (5 s or more), or all |
| `log.writes` | `w` (log) | call log: only GitHub writes, or all |
| `log.caller` | `c` (log) | call log: only the caller of the call under the cursor, or every caller |
| `log.agent` | `a` (log) | call log: only the agent of the call under the cursor, or every agent |
| `log.callers` `[all|caller]` | `p` (log) | call log: every caller, or the next one, or one by name (p picks, again: every caller) |
| `log.copy` | `y` (log) | copy the command of the call under the cursor |
| `github.sync` | `r` (pr), `r` (prs), `r` (watch), `r` (watchhelper) | sync GitHub now |
| `refresh.pulls` | `gX`, `r` (railpopout) | re-read every PR and issue the sessions track, now (the rail's Refresh all) |
| `items.start` | `s` (issue) | start one session from the picked items |
| `items.add` | `a` (issue) | add the picked items to the current session |
| `browse.open` | `<CR>` (browse), `<CR>` (browsebulk) | Browse: load the item under the cursor into the reader now |
| `browse.reader.down` | `<C-e>` (browse), `<C-e>` (browsebulk) | Browse: scroll the reader down (a count scrolls that many times) |
| `browse.reader.up` | `<C-y>` (browse), `<C-y>` (browsebulk) | Browse: scroll the reader up (a count scrolls that many times) |
| `browse.scope` | `<D-k>` (browse), `gj` (browse), `<D-k>` (browsebulk), `gj` (browsebulk) | Browse: jump to an org or a repo (type to find it) |
| `browse.scope.next` | `]o` (browse), `]o` (browsebulk), `]o` (notes), `]o` (repos) | Browse: the next scope in the rail |
| `browse.scope.prev` | `[o` (browse), `[o` (browsebulk), `[o` (notes), `[o` (repos) | Browse: the previous scope in the rail |
| `browse.foryou` `[waiting|new|review|assigned|mentioned|mine]` | `gF` | Browse: For you, the work that comes to you (waiting, new, review, assigned, mentioned, mine); no argument: the next |
| `browse.seen.all` | `Z` (browse), `Z` (browsebulk) | Browse, in For you: done with everything new, nothing new until it changes |
| `browse.scope.toggle` | `za` (browse), `za` (browsebulk) | Browse: open or close the repos under the current org in the rail |
| `browse.repos.order` `[count|name|recent]` | `zO` (browse), `zO` (browsebulk) | Browse: order the rail's repos by open items, by name or by most recent activity; no argument: the next order |
| `browse.repos.refresh` | `zR` (browse), `zR` (browsebulk) | Browse: ask GitHub for the rail's repo counts again |
| `browse.query.next` | `]q` (browse), `]q` (browsebulk) | Browse: the next saved query |
| `browse.query.prev` | `[q` (browse), `[q` (browsebulk) | Browse: the previous saved query |
| `browse.query.save` | `S` (browse) | Browse: keep the query you are on in the rail |
| `browse.older` | `e` (browse), `e` (browsebulk) | Browse: show items older than the cap, or go back to it |
| `browse.refresh` | `r` (browse), `r` (browsebulk) | Browse: refresh the list |
| `browse.sort` | `T` (browse), `T` (browsebulk) | Browse: next sort (updated, created, comments, oldest) |
| `browse.filter.add` | `/` (browse), `/` (browsebulk) | Browse: add a filter: pick a field, type words, or paste a GitHub query |
| `browse.filter.remove` | `x` (browse) | Browse: take the last filter off the query |
| `browse.query.rename` | `N` (browse), `N` (browsebulk) | Browse: rename the saved query you are on, or change its glyph and tint |
| `browse.query.delete` | `D` (browse), `D` (browsebulk) | Browse: remove the saved query you are on from the rail |
| `browse.query.up` | `[Q` (browse), `[Q` (browsebulk) | Browse: move the saved query you are on one place up the rail |
| `browse.query.down` | `]Q` (browse), `]Q` (browsebulk) | Browse: move the saved query you are on one place down the rail |
| `browse.view.new` |  | Browse: make a view of the org you are in (a language, archived or not) and pin it |
| `browse.read` | `U` (browse), `U` (browsebulk) | Browse: heed reads the items under the cursor or picked (class, size, how agent-ready, a TL;DR), again if stale |
| `browse.fix` | `F` (browse), `F` (browsebulk) | Browse: work on the item with an agent: reproduce, fix, test, open a PR |
| `browse.implement` | `I` (browse), `I` (browsebulk) | Browse: work on the item with an agent: build it with tests, open a PR |
| `browse.chat` | `C` (browse), `C` (browsebulk) | Browse: chat about the item with an agent, no edits |
| `browse.review` | `R` (browse), `R` (browsebulk) | Browse: review the pull request with an agent; nothing is posted without you |
| `browse.agents` | `w` (browse), `w` (browsebulk) | Browse: only the items with an agent on them, and back (shown while there are any) |
| `browse.from.sessions` | `W` (browse), `W` (browsebulk) | Browse: only the items a session was started from, and back (shown while there are any) |
| `browse.from.goals` | `O` (browse), `O` (browsebulk) | Browse: only the items that are in a goal, and back (shown while there are any) |
| `browse.tell` | `t` (browse), `t` (browsebulk) | Browse: tell an agent what to do with the item, in your own words |
| `browse.run.close` | `<Esc>` (browse), `<Esc>` (browsebulk) | Browse: close the agent run under the cursor and remove its temporary worktree (a branch it pushed stays); with items picked, clear the picks; on a pushed reader, go back to the list |
| `browse.run.keep` | `s` (browse) | Browse: keep the agent run as a session: its worktree moves under heed's usual naming and a session opens in it |
| `browse.run.steer` | `i` (browse), `i` (browsebulk) | Browse: steer the agent run, or ask it a follow-up |
| `browse.run.review.post` | `P` (browse), `P` (browsebulk) | Browse: post the review the agent drafted to the pull request (public: only on this key) |
| `browse.run.review.edit` | `E` (browse), `E` (browsebulk) | Browse: ask the agent to change the review it drafted before you post it |
| `browse.run.review.discard` | `X` (browse), `X` (browsebulk) | Browse: throw the drafted review away; nothing is posted |
| `browse.select.all` | `a` (browse), `a` (browsebulk) | Browse: pick every item in the view (again: none) |
| `browse.copy.link` | `y` (browse), `y` (browsebulk) | Browse: copy the link of the item under the cursor, or of every picked one, one per line |
| `browse.copy.ref` | `Y` (browse), `Y` (browsebulk) | Browse: copy org/repo#number of the item under the cursor, or of every picked one, one per line |
| `browse.query.count` |  | Browse: ask GitHub for the saved query's count again |
| `browse.org.open` |  | Browse: open the org of the rail row (or the scope you are in) on GitHub |
| `browse.scope.own` |  | Browse: only the repos of the org you have checked out (the rail row's org, or the one you are in) |
| `browse.bulk.session` | `s` (browsebulk) | Browse, with items picked: one session for all of them, in every repo they are in, its prompt listing each issue with a Closes line |
| `browse.bulk.goal` | `G` (browsebulk) | Browse, with items picked: a goal from all of them, planned with you first |
| `browse.bulk.each` | `S` (browsebulk) | Browse, with items picked: one session per repo (asks first above 5) |
| `browse.bulk.label` | `1` (browsebulk) | Browse, with items picked: add labels to all on GitHub, after a confirm step |
| `browse.bulk.assign` | `A` (browsebulk) | Browse, with items picked: assign all to you on GitHub, after a confirm step |
| `browse.bulk.comment` | `c` (browsebulk) | Browse, with items picked: comment on all on GitHub, after a confirm step |
| `browse.bulk.close` | `x` (browsebulk) | Browse, with items picked: close all on GitHub as completed or not planned, after a confirm step |
| `browse.clone.go` |  | Browse: clone the repo, then start the agent run |
| `browse.clone.only` | `c` (browse) | Browse: clone the repo and stop there |
| `browse.clone.folder` | `d` (browse), `d` (browsebulk) | Browse: choose the folder the repo is cloned into |
| `helper.watch` | `gW` | Watch it: the helper on the session's PR in a split under its panes; with more than one, the list of them |
| `helper.menu.next` | `j` (sessionshelpers), `<Down>` (sessionshelpers) | the next row of the open menu (Other, or the session's helpers) |
| `helper.menu.prev` | `k` (sessionshelpers), `<Up>` (sessionshelpers) | the previous row of the open menu |
| `helper.menu.pick` | `<CR>` (sessionshelpers) | do the menu's row: propose that step, run that action, or watch that helper |
| `helper.menu.close` | `<Esc>` (sessionshelpers) | close the menu |
| `helper.dismiss` | `x` (sessionshelpers) | take a finished helper off the session's line (all of them, outside the list) |
| `helper.takeover` | `gO` | Take it over: stop the helper and hand its branch to your session as a note |
| `helper.steer` | `i` (sessionshelper), `i` (watchhelper) | tell the helper something (it stops its turn and reads it) |
| `helper.pause` | `p` (sessionshelper), `p` (watchhelper) | pause the helper (its turn is cancelled), or let it carry on |
| `helper.stop` | `zx` (sessionshelper), `zx` (watchhelper) | stop the helper; its close-out keeps what it did |
| `helper.zoom` | `zo` (sessionshelper), `zo` (watchhelper) | the helper's split takes the whole column, or not |
| `helper.close` | `<Esc>` (sessionshelper), `<Esc>` (watchhelper) | close the helper's split (it keeps working) |
| `helper.allow` | `y` (sessionshelper), `y` (watchhelper) | allow what the helper asks to run, once |
| `helper.allow.always` | `Y` (sessionshelper), `Y` (watchhelper) | allow what the helper asks to run, from now on (the agent remembers) |
| `helper.deny` | `n` (sessionshelper), `n` (watchhelper) | deny what the helper asks to run |
| `helper.push` | `<D-CR>` (sessionshelper), `<D-CR>` (watchhelper) | push the helper's work to the PR's branch and post its replies (a review: post it) |
| `helper.push.only` | `P` (sessionshelper), `P` (watchhelper) | push the helper's work to the PR's branch, without its replies |
| `helper.throwaway` | `X` (sessionshelper), `X` (watchhelper) | throw away what the helper did: its worktree and branch go (twice, to be sure) |
| `helper.diff` | `gd` (sessionshelper), `gd` (watchhelper) | the helper's whole diff, in its close-out |
| `helper.tile.next` | `l` (watch), `<Right>` (watch), `l` (watchhelper), `<Right>` (watchhelper) | Now: the next helper's tile |
| `helper.tile.prev` | `h` (watch), `<Left>` (watch), `h` (watchhelper), `<Left>` (watchhelper) | Now: the previous helper's tile |
| `feedback.mode` |  | pilot.green, by its former name |
| `feedback.watch` |  | pilot.watch, by its former name |
| `pilot.why` | `z?` | what heed will do for the PR, and what holds it back |
| `pilot.watch` | `zw` | watch or stop watching the PR (or the picked PRs) |
| `pilot.green` `[off|ask|auto]` | `zg` | cycle get it green for the PR: off, ask, auto (or set the one named) |
| `pilot.green.now` | `zf` | make the PR green now: queue what is new on it (failed checks, review threads) and send it, whatever get it green is set to |
| `pilot.green.settings` |  | the quick settings for get it green on the PR's repo (level, rounds) |
| `pilot.merge.settings` |  | the quick settings for get it merged on the PR's repo (level) |
| `pilot.run` | `gv` | show the session's running get it green / get it merged run |
| `pilot.run.stop` | `zx` | stop the session's running get it green / get it merged run |
| `pilot.retry` | `zr` | one more round of get it green for a stalled PR (or the picked PRs) |
| `pilot.copilot` | `C` (diff), `C` (pr), `A` (watch), `A` (watchhelper) | ask GitHub's Copilot coding agent to resolve the PR's conflicts and address its comments |
| `pilot.reviewers` | `zv` | ask the PR's configured reviewers ([pilot] reviewers) to review it |
| `pilot.reviewers.trust` `[login]` | `zT` (watch), `zT` (watchhelper) | trust a bot that reviews the PR's repo: add it to the repo's trusted_reviewers (no name: the first heed suggests) |
| `pilot.reviewers.dismiss` `[login]` | `zD` (watch), `zD` (watchhelper) | stop suggesting a bot that reviews the PR's repo for trusted_reviewers (no name: the first heed suggests) |
| `pilot.merge` | `zm` | get it merged for the PR (or the picked PRs): off or auto |
| `pilot.merge.now` `[confirmed]` | `zM` | merge the PR now; past unmet required reviews or checks with --admin when you are an admin (merge_now, force_merge) |
| `pilot.merge.setup` |  | set up get it merged for the PR's repo |
| `merge.run` `[repo|all]` | `R` (watch), `R` (watchhelper) | run a repo's merge queue now (no name: the PR's repo; all: every queue) |
| `merge.queue` `[repo]` | `gM` | show a repo's merge queue and its runs (no name: the PR's repo) |
| `pilot.pause` `[duration]` | `zp`, `zp` (VISUAL) | pause the PR (or the picked PRs), or resume: 30m, 1h, 4h, 1d, forever, off |
| `feedback.session` | `S` (pr) | start a new session from this PR |
| `diff.hunk.next` | `n` (diff) | next hunk |
| `diff.hunk.prev` | `N` (diff) | previous hunk |
| `diff.file.next` | `]f` (diff) | next file |
| `diff.file.prev` | `[f` (diff) | previous file |
| `diff.scope.next` | `<Tab>` (diff) | next scope: all, committed, staged, unstaged |
| `diff.scope.prev` | `<S-Tab>` (diff) | previous scope |
| `diff.scope` `all|committed|staged|unstaged` |  | show one scope: all, committed, staged or unstaged (a click on the scope bar) |
| `diff.source` `worktree|pulls|owner/repo#N` |  | show the worktree, a pull request (acme/docs#12) or all the session's open PRs (pulls) |
| `diff.source.next` | `]s` (diff) | next source: the worktree, each open PR, all of them |
| `diff.source.prev` | `[s` (diff) | previous source |
| `diff.source.menu` | `p` (diff) | open the scope menu: the worktree and the session's PRs |
| `diff.send` | `s` (diff) | send the notes in the batch to the agent, as one message |
| `diff.threads` |  | open the diff on a PR at its first open review thread (the PR card's comment glyph) |
| `diff.thread.next` | `]t` (diff) | next open review thread of the pull request |
| `diff.thread.prev` | `[t` (diff) | previous open review thread |
| `diff.thread.pick` `[id]` | `<Space>` (diff) | send a review thread to the agent with the batch, or take it back out (its id) |
| `diff.thread.skip` `[id]` | `x` (diff) | skip a review thread: left out for the agent, still open on GitHub (its id) |
| `diff.note.edit` `id` |  | edit a queued note (its id) |
| `diff.note.remove` `id` |  | remove a queued note (its id) |
| `diff.commit` `[sha|all]` | `c` (diff) | show one commit (cycles; a sha shows that one, all the whole branch) |
| `diff.split` | `t` (diff) | unified / split |
| `diff.back` |  | back to the list of files (a narrow window; ⎋ does the same) |
| `diff.ask` | `a` (diff), `<CR>` (diff) | write a note on this line (or the selected lines): add it to the batch or send it |
| `diff.ask.now` | `A` (diff) | ask the agent about this hunk (or the selected lines) now |
| `diff.copy` | `y` (diff) | copy path:line (path:first-last for selected lines) |
| `diff.edit` | `e` (diff) | open the file in the editor |
| `repo.add` `[path]` | `+` (browse), `+` (browsebulk), `a` (repos) | add or clone a repo: the dialog, or the repo at a path added (kept in repo_paths outside the roots) |
| `repo.reveal` | `<D-o>` (browse), `<D-o>` (browsebulk), `<D-o>` (repos) | show the repo's folder in Finder |
| `browse.tab` `[issues|worktrees|notes]` | `<Tab>` (browse), `<S-Tab>` (browse), `<Tab>` (browsebulk), `<S-Tab>` (browsebulk), `<Tab>` (notes), `<S-Tab>` (notes), `<Tab>` (repos), `<S-Tab>` (repos) | Browse: between a repo's Issues & PRs, its Worktrees and How we work (or one by name) |
| `notes.open` | `zn` (sessions), `zn` (sessionshelper), `zn` (sessionshelpers), `zn` (sessionspanel), `zn` (sessionspanelchat), `zn` (sessionspanelpr), `zn` (sessionspromote), `zn` (sessionsside), `zn` (sessionstoolchain) | open How we work for the repo (the session's, or the one Browse is on) |
| `notes.add` | `a` (notes) | How we work: write a note for the repo's agents |
| `notes.edit` | `e` (notes), `<CR>` (notes) | How we work: edit the note under the cursor (↩ on a noticed one adds it now) |
| `notes.toggle` | `<Space>` (notes) | How we work: switch the note under the cursor on or off |
| `notes.addnow` | `A` (notes) | How we work: add what heed noticed now, without waiting for the count |
| `notes.remove` | `dd` (notes) | How we work: remove the note under the cursor (asks first) |
| `notes.more` | `+` (notes) | How we work: add notes after one more session |
| `notes.fewer` | `-` (notes) | How we work: add notes after one session fewer |
| `notes.auto` | `t` (notes) | How we work: heed adds notes by itself, on or off |
| `notes.card.ok` | `zj` (sessions), `zj` (sessionshelper), `zj` (sessionshelpers), `zj` (sessionspanel), `zj` (sessionspanelchat), `zj` (sessionspanelpr), `zj` (sessionspromote), `zj` (sessionsside), `zj` (sessionstoolchain) | the note heed just added for you (right rail): OK, accept and hide the card (the note stays on, nothing is sent) |
| `notes.card.edit` | `ze` (sessions), `ze` (sessionshelper), `ze` (sessionshelpers), `ze` (sessionspanel), `ze` (sessionspanelchat), `ze` (sessionspanelpr), `ze` (sessionspromote), `ze` (sessionsside), `ze` (sessionstoolchain) | the note heed just added for you (right rail): edit it |
| `notes.card.undo` | `zu` (sessions), `zu` (sessionshelper), `zu` (sessionshelpers), `zu` (sessionspanel), `zu` (sessionspanelchat), `zu` (sessionspanelpr), `zu` (sessionspromote), `zu` (sessionsside), `zu` (sessionstoolchain) | the note heed just added for you (right rail): remove it |
| `notes.card.dismiss` | `zN` (sessions), `zN` (sessionshelper), `zN` (sessionshelpers), `zN` (sessionspanel), `zN` (sessionspanelchat), `zN` (sessionspanelpr), `zN` (sessionspromote), `zN` (sessionsside), `zN` (sessionstoolchain) | the note heed just added for you (right rail): hide the card for this session until it changes (the note stays on) |
| `undoes.ok` | `zd` (sessions), `zd` (sessionshelper), `zd` (sessionshelpers), `zd` (sessionspanel), `zd` (sessionspanelchat), `zd` (sessionspanelpr), `zd` (sessionspromote), `zd` (sessionsside), `zd` (sessionstoolchain) | the call-out Undoes a decision (right rail): OK, accept and hide it (the change stands, the decision is kept, nothing is sent) |
| `undoes.restore` | `zk` (sessions), `zk` (sessionshelper), `zk` (sessionshelpers), `zk` (sessionspanel), `zk` (sessionspanelchat), `zk` (sessionspanelpr), `zk` (sessionspromote), `zk` (sessionsside), `zk` (sessionstoolchain) | the call-out Undoes a decision (right rail): tell the agent which decision to put back |
| `undoes.replace` | `zc` (sessions), `zc` (sessionshelper), `zc` (sessionshelpers), `zc` (sessionspanel), `zc` (sessionspanelchat), `zc` (sessionspanelpr), `zc` (sessionspromote), `zc` (sessionsside), `zc` (sessionstoolchain) | the call-out Undoes a decision (right rail): changed on purpose, the old decision gives way |
| `undoes.notrelated` | `zq` (sessions), `zq` (sessionshelper), `zq` (sessionshelpers), `zq` (sessionspanel), `zq` (sessionspanelchat), `zq` (sessionspanelpr), `zq` (sessionspromote), `zq` (sessionsside), `zq` (sessionstoolchain) | the call-out Undoes a decision (right rail): a false alarm |
| `undoes.open` | `zC` (sessions), `zC` (sessionshelper), `zC` (sessionshelpers), `zC` (sessionspanel), `zC` (sessionspanelchat), `zC` (sessionspanelpr), `zC` (sessionspromote), `zC` (sessionsside), `zC` (sessionstoolchain) | the call-out Undoes a decision (right rail): show the decision in full |
| `undoes.dismiss` | `zX` (sessions), `zX` (sessionshelper), `zX` (sessionshelpers), `zX` (sessionspanel), `zX` (sessionspanelchat), `zX` (sessionspanelpr), `zX` (sessionspromote), `zX` (sessionsside), `zX` (sessionstoolchain) | the call-out Undoes a decision (right rail): hide it for this session until it changes (the decision is kept) |
| `notes.sheet.done` | `<CR>` (notesedit), `<Esc>` (notesedit) | a note's sheet: save and close |
| `notes.sheet.edit` | `i` (notesedit) | a note's sheet: type the sentence (INSERT) |
| `notes.sheet.every` | `e` (notesedit) | a note's sheet: every agent reads it |
| `notes.sheet.claude` | `c` (notesedit) | a note's sheet: only Claude reads it |
| `notes.sheet.repos` | `+` (notesedit) | a note's sheet: list the org's other repos to read it in |
| `notes.sheet.repo` `<n>` | `1` (notesedit), `2` (notesedit), `3` (notesedit), `4` (notesedit), `5` (notesedit), `6` (notesedit), `7` (notesedit), `8` (notesedit), `9` (notesedit) | a note's sheet: read it in the listed repo with this number (or not) |
| `notes.sheet.remove` | `x` (notesedit) | a note's sheet: remove the note (asks first) |
| `repo.scan` | `r` (repos) | refresh: rescan the repo roots |
| `worktree.new` | `o` (repos) | start work in the repo under the cursor |
| `setup.review` | `S` (repos) | the setup heed detected for the repo's new worktrees: approve, edit or never |
| `repo.toolchain` | `T` (repos) | the repo's Toolchain page: what heed found and how it gets a worktree ready |
| `toolchain.trust` | `y` (sessionstoolchain) | getting-ready card: trust the repo's setup and go on |
| `toolchain.skip` | `n` (sessionstoolchain) | getting-ready card: skip what is left and start the agent now, told what did not run |
| `toolchain.start` | `<CR>` (sessionstoolchain) | getting-ready card: start the agent now (when it asks: trust and go on) |
| `toolchain.retry` | `r` (sessionstoolchain) | getting-ready card: run the step that failed again |
| `toolchain.runanyway` | `a` (sessionstoolchain) | getting-ready card: run the setup that was skipped because the work is from an external contributor, after asking |
| `toolchain.output` | `s` (sessionstoolchain) | getting-ready card: show or hide each step's command and output |
| `toolchain.dismiss` | `<Esc>` (sessionstoolchain) | getting-ready card: close it, the agent is running already |
| `toolchain.folder` | `e` (sessionstoolchain) | getting-ready card: clone into another folder instead |
| `toolchain.cancel` | `C` (sessionstoolchain) | getting-ready card: cancel the session, removing the clone folder heed made for it |
| `setup.approve` |  | approve the detected setup for the repo's new worktrees |
| `setup.never` |  | no setup for the repo's new worktrees, and no more proposals |
| `setup.edit` |  | edit the repo's setup commands (Settings, Orgs & repos) |
| `repo.setup` `[repo]` | `M` (browse), `M` (browsebulk), `M` (repos), `M` (where) | set up get it merged and get it green for the repo: sample its history, propose, validate, write config |
| `select.remove` | `d` (VISUAL), `dd` (repos) | remove the selected worktrees, or the one under the cursor (asks first) |
| `select.pin` | `m` (VISUAL) | pin selected |
| `select.copy` | `y` (VISUAL) | copy paths |
| `select.open` | `o` (VISUAL), `<CR>` (repos) | open the worktree's session, importing it when it has none |
| `select.shell` | `s` (repos) | open a shell, in a new tab, in the worktree under the cursor |
| `select.reveal` | `R` (repos) | show the worktree under the cursor in Finder |
| `wizard.leave` | `<Esc>` (wizarddone), `<Esc>` (wizardgo), `<Esc>` (wizardplan) | wizard: back to the goals; it keeps its place |
| `wizard.discard` | `D` (wizarddone), `D` (wizardgo), `D` (wizardplan), `D` (wizardraw) | wizard: discard this goal: deleted for good when nothing is attached to it, else archived (a in the Goals list brings it back); asks first |
| `wizard.next` `[anyway]` | `<D-CR>` (wizarddone), `<D-CR>` (wizardplan) | wizard: on to the next stage (the prompt's Continue; with `anyway`, Start anyway while the bars are not met); on Getting it done, the same as go.start |
| `wizard.keep` | `I` (wizardplan) | wizard: keep planning: another round with the planner (the prompt's Keep planning) |
| `wizard.step` `<stage>` | `H` (wizarddone), `L` (wizarddone), `H` (wizardgo), `L` (wizardgo), `H` (wizardplan), `L` (wizardplan) | wizard: show a stage already reached (prev, next, plan, done or go) |
| `wizard.pick` `<n>` | `1` (wizarddone), `2` (wizarddone), `3` (wizarddone), `1` (wizardplan), `2` (wizardplan), `3` (wizardplan), `4` (wizardplan), `5` (wizardplan), `6` (wizardplan), `7` (wizardplan), `8` (wizardplan), `9` (wizardplan) | wizard: answer the planner's question with option n; on Done when, highlight replacement n |
| `wizard.answer` | `i` (wizarddone), `i` (wizardplan) | wizard: type to the planner |
| `wizard.expand` | `<CR>` (wizardplan) | wizard: Plan: open the item under the cursor, or fold it (again) |
| `wizard.raw` | `r` (wizardplan), `r` (wizardraw), `<Esc>` (wizardraw) | wizard: Plan: read the full plan as it is written (toggle) |
| `wizard.invite` `[reviewer]` | `<Esc>` (wizardinvite), `+` (wizardplan) | wizard: Plan: invite a reviewer (the picker; with a name, that one; at most three) |
| `wizard.invite.pick` | `<CR>` (wizardinvite) | wizard: invite the reviewer under the cursor in the picker |
| `wizard.add` | `a` (wizarddone) | wizard: Done when: add a line (type it; ↩ adds it) |
| `wizard.edit` | `e` (wizarddone) | wizard: Done when: change the line under the cursor |
| `wizard.remove` | `x` (wizarddone) | wizard: Done when: remove the line under the cursor |
| `wizard.use` | `<CR>` (wizarddone) | wizard: Done when: use the highlighted replacement for the line |
| `wizard.define` `[n]` | `d` (wizarddone) | wizard: Done when: an agent reads the repo and proposes a check for the line |
| `go.step` `<delta>` | `h` (wizardgo), `l` (wizardgo), `<Left>` (wizardgo), `<Right>` (wizardgo) | Getting it done: the row's next (1) or previous (-1) notch; Track on GitHub flips |
| `go.pick` `<n>` | `1` (wizardgo), `2` (wizardgo), `3` (wizardgo), `4` (wizardgo), `5` (wizardgo) | Getting it done: notch or dollars n on the row under the cursor |
| `go.part` `<next|prev|n>` | `J` (wizardgo), `K` (wizardgo) | Getting it done: the part under the cursor on the board: next, prev or its number |
| `go.pin` `[agent]` | `p` (wizardgo) | Getting it done: the selected part on the next agent who could do it (with a name, that agent); it stays there |
| `go.unpin` | `u` (wizardgo) | Getting it done: the selected part back to where heed put it |
| `go.tracker` `[org/name]` | `t` (wizardgo) | Getting it done: Track on GitHub: the tracker repo, typed as org/name |
| `go.sub` | `s` (wizardgo) | Getting it done: Track on GitHub: a sub-issue for each part, or none |
| `go.lead` | `w` (wizardgo) | Getting it done: take the lead tier the plan's complexity suggests (again: back) |
| `go.start` | `<D-CR>` (wizardgo) | Getting it done: Get it done: the split becomes the swarm's approved plan, the agents start, the goal's page shows |
| `go.save` | `S` (wizardgo) | Getting it done: save it, start later; the wizard waits here |
| `wizard.handoff.edit` | `e` (wizardplan) | wizard: Plan: edit the session's handoff, which is GOAL.md's Handoff section (the wizard waits) |
| `tldr.copy` | `y` (tldr) | TL;DR: copy it as markdown |
| `tldr.act` | `d` (tldr) | TL;DR: do the first open point's action |
| `page.fold` | `<CR>` (goalpage), `<Esc>` (goalpage) | the goal's page: fold the part out (again: in); without a part, open the goal |
| `page.steer` | `s` (goalpage) | the goal's page: steer the running part: its live helper or worker opens |
| `page.pick` `<n>` |  | the goal's page: answer your next step with option n |
| `page.answer` | `i` (goalpage) | the goal's page: type an answer to your next step |
| `recall.ask` | `i` (recall) | Recall: type a question (↩ asks, ⎋ leaves the box) |
| `recall.chip` `<n>` | `1` (recall), `2` (recall), `3` (recall) | Recall: ask the answer's follow-up question n |
| `recall.follow` `<question>` |  | Recall: ask a question as typed |
| `recall.only` | `O` (recall) | Recall: Only this org, on or off. On, nothing from other orgs is searched; off, their public facts are added and labelled |
| `recall.scope` | `c` (recall) | Recall: make the questions about the component in front (again: about everything) |
| `recall.scope.clear` | `x` (recall) | Recall: ask about everything, not one component |
| `recall.open` | `<CR>` (recall) | Recall: open the component or decision in front |
| `recall.back` | `<Esc>` (recall) | Recall: close the box, the page or the confirmation, or leave Recall |
| `recall.another` | `a` (recall) | Recall: another "Remember when" |
| `recall.outdated` | `X` (recall) | Recall: Outdated or wrong? Remove the decision in front from memory (press again) |
| `recall.rename` `<name>` | `r` (recall) | Recall: rename the component on its page (the old name stays as an alias) |
| `recall.merge` `<name>` | `m` (recall) | Recall: merge the component on its page into another |
| `recall.end.dropped` | `d` (recall) | Recall: a loose end that was not needed: let it go |
| `recall.session` | `s` (recall) | Recall: open the session behind what is in front |
| `personas.toggle` | `<Space>` (personas) | Personas: turn the persona under the cursor on or off |
| `personas.try` | `t` (personadefine), `t` (personas) | Personas: try the persona on a recent merged PR in its scope (a cheap model call); defining one: another PR |
| `personas.edit` | `e` (personas) | Personas: edit the persona's file in place (again, ⎋ or ⌘S: save it) |
| `personas.share` | `p` (personas) | Personas: copy the persona's file, to send to a teammate |
| `personas.join` `<panels|pr|plans>` |  | Personas: what the persona joins on its own, on or off |
| `personas.add` | `a` (personas) | Personas: add one: heed reads your repos and proposes the people they serve (a cheap model call) |
| `personas.pick` | `<Space>` (personaadd) | Add a persona: pick the proposal under the cursor (again: unpick) |
| `personas.read` | `r` (personaadd) | Add a persona: read the repos picked again and propose again |
| `personas.repo` `<repo>` |  | Add a persona: look at a repo, or not |
| `personas.describe` | `i` (personaadd) | Add a persona: describe one in your words; heed drafts it |
| `personas.overlap` `<sharpen|keep>` | `s` (personaadd), `b` (personaadd) | Add a persona: a proposal that overlaps one you have: sharpen that one, or keep both |
| `personas.drafted` | `<M-CR>` (personaadd) | Add a persona: add the picked as drafted, into the library |
| `personas.define` | `<D-CR>` (personaadd) | Add a persona: define the picked with an agent: an ACP session per persona that reads the repo and writes nothing |
| `personas.answer` | `i` (personadefine) | defining a persona: type an answer to its agent |
| `personas.option` `<n>` | `1` (personadefine), `2` (personadefine), `3` (personadefine) | defining a persona: answer with option n |
| `personas.next` | `n` (personadefine) | defining a persona: the next picked persona |
| `personas.save` | `<D-CR>` (personadefine) | defining a persona: save it into the library |
| `personas.close` | `<Esc>` (personaadd), `<Esc>` (personadefine) | Personas: close Add a persona, or the persona being defined (nothing saved) |
| `panel.ask` `[persona…]` | `gL` | ask the panel for a look at the session's work: yes to its offer, open its verdict, or ask now (a cheap model call); with names, only those personas |
| `panel.notnow` |  | the panel's offer: not now (the next milestone offers again) |
| `panel.never` |  | the Second opinions row: never offer a look in this session (you can still ask) |
| `panel.open` | `<CR>` (sessionspanel), `<Space>` (sessionspanel), `<Space>` (sessionspanelpr) | the panel's verdict: read the persona under the cursor's full reasoning in place (again: fold it) |
| `panel.send` `[all]` | `s` (sessionspanel), `S` (sessionspanel) | the panel's verdict: send the full reasoning of the persona under the cursor to the agent, or of every persona with `all` (its inbox, else typed under the usual rules) |
| `panel.talk` | `i` (sessionspanel), `<Esc>` (sessionspanelchat) | the panel's verdict: talk to the persona under the cursor (again: close the chat) |
| `panel.say` | `i` (sessionspanelchat) | talking to a persona: type to it |
| `panel.dismiss` | `x` (sessionspanel) | the panel's verdict: dismiss it |
| `panel.close` | `<Esc>` (sessionspanel), `<Esc>` (sessionspanelpr) | close the panel's popover |
| `panel.pr` `<open|concern|hold>` | `<CR>` (sessionspanelpr), `s` (sessionspanelpr), `h` (sessionspanelpr) | a PR held for the panel: let it open, send the concern first, or hold the PR |
| `personas.signal.toggle` | `<Space>` (personasessions) | Personas in sessions: the milestone under the cursor on or off |
| `helpers.never` `<second-opinions|loose-ends>` |  | the Helpers card: never show this helper in this session |
| `helpers.back` `<second-opinions|loose-ends>` |  | the Helpers card: show a helper you hid in this session again |
| `helpers.menu` |  | the Helpers card: its menu (never here, show again) |
| `side.ask` | `a` (sessionsside) | the helper's pane: ask the agent about the loose end under the cursor |
| `side.issue` | `n` (sessionsside) | the helper's pane: open an issue for the loose end under the cursor (the page opens on GitHub; nothing is created until you send it) |
| `side.dismiss` | `x` (sessionsside) | the helper's pane: dismiss the loose end under the cursor |
| `side.undo` | `u` (sessionsside) | the helper's pane: take the answer to the loose end under the cursor back |
| `side.type` | `i` (sessionsside) | the helper's pane: type to the helper |
| `side.go` | `<CR>` (sessionsside) | the helper's pane: when every loose end has an answer, review what the agent will read; in the review, send it and close the pane (it closes by itself when nothing is for the agent) |
| `side.tick` | `<Space>` (sessionsside) | the helper's pane, in the review: leave the loose end under the cursor out of the message (or put it back) |
| `side.close` | `<Esc>` (sessionsside) | the helper's pane: back from the review, then close the pane without sending |
| `settings.change` `<1|-1>` | `h` (settings), `l` (settings) | Settings: on the row with the ring, the next (1) or previous (-1) choice, or one step of a number |
| `settings.toggle` | `<CR>` (settings), `<Space>` (settings) | Settings: on the row with the ring, switch it, or take a choice's next option |
| `notices.filter` | `<Tab>` (statuslog) | the message log: all, errors only or warnings only |
| `notices.copy` | `y` (statuslog) | the message log: copy every message |
| `notices.clear` | `x` (statuslog) | the message log: clear it, and the counts on the status card |
| `notices.dismiss` |  | take the status card's message off it (an error stays until you do) |
| `notices.toggle` | `<CR>` (statuslog) | the message log: open or fold the entry under the cursor |
| `notices.fix` | `f` (statuslog) | the message log: make the fix the entry names, then run it again |
| `notices.retry` | `r` (statuslog) | the message log: run the failed work again |
| `notices.diagnose` | `c` (statuslog) | the message log: copy the entry's diagnostics (what ran, its output, the items) |
| `notices.shell` | `s` (statuslog) | the message log: open a shell in the entry's first item |
| `notices.items` | `t` (statuslog) | the message log: show every item under the entry, or the first few |
| `worktree.reveal` | `r` (statusworktree) | show the session's worktree in Finder |
| `worktree.copy` | `y` (statusworktree) | copy the session's worktree path |
| `worktree.shell` | `s` (statusworktree) | open a shell in the session's worktree, in a new tab |
| `worktree.editor` | `e` (statusworktree) | open the session's worktree in your editor |
| `worktree.update` | `U` (statusworktree) | fast-forward the session's worktree to its upstream (asks first; a branch that has diverged is left alone) |
| `worktree.push` | `P` (statusworktree) | push the session's own branch to its remote, never forced (asks first) |
| `worktree.run` | `<CR>` (statusworktree) | the worktree menu: run the entry under the cursor |
| `rail.pill.prev` | `h` (railpill) | a Summary popover: the pill before it |
| `rail.port.open` | `<CR>` (railports) | the Ports popover: open the port under the cursor in the default browser |
| `rail.port.copy` | `y` (railports) | the Ports popover: copy the address of the port under the cursor |
| `timeline.tab` | `<Tab>` (railtimeline) | the timeline: Summary, Commits, then PRs |
| `timeline.copy` | `y` (railtimeline) | the timeline: copy the version shown as text |
| `popout.open` | `<CR>` (railpopout) | the Pull requests and Issues popout: open the row under the cursor |
| `popout.tab` | `<Tab>` (railpopout) | the Pull requests and Issues popout: the other tab |
| `popout.chip` | `c` (railpopout) | the Pull requests and Issues popout: the next state chip |
| `popout.filter` | `/` (railpopout) | the Pull requests and Issues popout: type a filter |
| `rail.flyout.open` | `<CR>` (railstrip) | the narrow rail's strip: open the glyph under the cursor (an action runs) |
| `rail.drawer.act` | `<CR>` (raildrawer) | the narrow rail's open drawer: run the card's main action (Answer, Make it green, Tackle, Merge, Park) |
| `glance.open` | `<CR>` (glancepulls), `<CR>` (glancerepos) | a row's popover: open the PR under the cursor, or the repo's checkout in Browse |
| `glance.chip` | `c` (glancepulls), `c` (glancerepos) | a row's popover: the next state chip |
| `glance.act` | `a` (glancepulls) | the PRs popover: Make it green or Get it merged on the PR under the cursor |
| `glance.browse` | `b` (glancepulls), `b` (glancerepos) | a row's popover: the PR's or the repo's page in Browse |
| `glance.filter` | `/` (glancerepos) | the repos popover: type a filter |
| `sessions.menu.pick` `<1-4>` | `1` (sessionsmenu), `2` (sessionsmenu), `3` (sessionsmenu), `4` (sessionsmenu) | the open choices: take the numbered one |
