---
description: "Watching a run: the Lead page and its rail, the Board of who does what, each worker's activity, the stuck signal and the ladder it starts, and what the run used."
---

# Watching

:::{note}
New goals go through the [wizard](../first-goal.md), whose [Go](../go.md) step starts their run; this page is the
reference for the run machinery Go runs.
:::

A running goal has several agents at work at once, each in a worktree of its own. You do not have to open their sessions
to know how it goes: the [lead](lead.md) reports when something changed, the rail beside its chat shows what is at work,
and the Board shows who does what. heed watches the workers for you too: one that looks stuck is nudged, then helped,
on its own.

## The rail

On the Lead page (`L`) the rail on the right holds, top to bottom:

- a filter for parts and pull requests (click it, or `:rail.filter`; `⎋` clears it) and a toggle per agent, which hide
  that agent's parts and PRs;
- **Working on**: each part at work with a bar of moving stripes that fills toward its estimate, and when it ends. A
  part that looks stuck says so in amber. A click opens the [worker popover](#a-worker-at-a-glance) beside the rail;
- **Plan**: the parts in one segmented bar by where they stand, the phase line (`Foundation ✓ Build 1/4`), the hours
  left, the spend against the limit, and, when the goal [mirrors to GitHub](../github.md), the sync line
  (`docs-planning #2850 · 2/8 sub-issues closed · synced 2m ago`, in amber when writes wait or one failed). Hover the card
  and the whole outline opens to its left: phases, each part with its state, agent, what it waits for and its estimate,
  the parts a filter hides dimmed;
- **How close**: the confidence ring, each quality bar with how far its lens has come and the done-when lines. The marker
  on a bar is yours to move: drag it, or click the track, and the bar is set in half points and kept on the goal (the
  same as `:goal.bar <lens> <0-10>`; `+0.5` and `-0.5` step it from where it stands);
- **Pull requests**: a card per PR with its state in a word and the part it is for; a click opens it.

Each section folds (`:rail.fold working|plan|close|pulls`), and the dock at the foot has Add a task, Change pace,
`GOAL.md` and Pause or Resume; for a failed goal it has what gets it going again (Restart the lead, Use a terminal
lead, or Start a follow-up, and Open GOAL.md), and its tab's dot is red.

## A worker at a glance

A click on a Working-on row opens a card beside the rail (`:worker.open <part>`; again, or another row, closes or moves
it): the part and its agent, how long the worker has run against the estimate, and what heed knows of it.

![A worker's card beside the rail](../../images/shots/goals/lead-worker.png)

- **Now**: the call the agent made last, while it works (`Edit(src/Validation/Anchors.cs)`);
- **Files**: the files its worktree changed, with the lines in and out;
- **Recent**: the last few lines it left, newest first, a failed call in red with the digest of its error;
- why it waits or looks stuck, in amber, when it does;
- its PR, with its state, which opens on a click, and **Open the session**, which goes to the worker's tab, or to its feed
  when it runs as a helper.

It is what [Activity](#activity) below records, drawn: nothing is watched for it. On the Board a click on a part's block
folds the same card out under it once the part has started; a part that has not started folds out what it would do.

## The Board

`B` on a goal (`:goal.board`) is who does what: a lane per agent against a time ruler, each part a block as wide as
its estimate that fills as it works, a now line, and the lead's spine with its moves. Hover a block to see what it
waits on and a line to the part it follows. Under the lanes the parts are listed as **Working**, **Planned** and
**Done**; a click on a row or a block highlights it in both, and `h` `l` `j` `k` move between parts, `↩` folds one out
(its worker, once it has started) and `s` goes to its worker. `B` again goes back to the Lead.

## Activity

heed keeps two kinds of activity for every worker, in its event log next to everything else it records:

- **Tool calls**, from the agent's `PostToolUse` hook (and, for Claude Code, `PostToolUseFailure` for a call that
  failed; one you stopped with Esc is not counted as a failure): the tool, its most telling argument cut to 80 characters
  (`Bash(dotnet build)`, `Edit(src/Links/LinkPass.cs)`), and whether it failed. A failure keeps a digest of its error:
  its telling line with numbers, hashes and quotes evened out, so the same error twice has the same digest. The tool's
  whole input and output are never kept. At most one call every two seconds is kept (a failure always is); the ones
  in between are counted on the next one.
- **File changes**, from the worker's worktree: `git status` and `git diff --stat` once a minute while it works (every
  three minutes for a worker on a host, over its shared ssh connection, and only while it answers), and a row only
  when something changed (files, lines, or a new commit).

Activity is kept 14 days and at most 4 MB of it; the oldest goes first. Measured on a fixture of one busy worker-hour
(every hook payload of the hour, and a worktree read a minute):

| | One busy worker-hour |
|---|---|
| Tool calls the agent made | 463 (225 KB of hook payload) |
| Kept, after the two-second throttle | 366, 13 of them failures |
| File changes kept (of 60 reads) | 27 |
| Rows | 393, 97 bytes each on average (38 KB) |
| Database growth, indexes included | 140 KB |

So the cap holds about 110 such hours, some 15 MB of database. The test that measures this runs with the rest of
heed's tests, so the numbers stay true.

## When a worker is stuck

A worker looks stuck when any of these holds:

| Signal | Default | Starts the ladder |
|---|---|---|
| The same error, so many times in a row | 3× | Yes |
| No tool call and no file change for | 10 min | Yes |
| Its screen reads waiting or stuck while its hooks say working | | Yes |
| Time on the task over its estimate | 1.5× | No: amber only |

Who reads the screen depends on your decider. With [Hunch](../../configuration/inference.md#hunch) chosen and its model
downloaded, Hunch reads the last 20 lines of each working worker's pane as *working*, *waiting for input*, *stuck:
looping or erroring* or *done*: at most once a minute per worker, only when its screen changed, and never on the main
thread. Waiting and stuck are signals; working and done are not, and a reading Hunch is less than 50% sure of leaves
it to heed's guess. Otherwise heed guesses from the screen as it always has: a permission or question prompt on a pane
whose hooks say working reads waiting. The stuck signal says which one read it: *its screen reads stuck
(Hunch)*, *its screen reads waiting (heed's guess)*, and under it Hunch's newest reading with its confidence.
`:hunch.screen` has Hunch read the worker under the cursor now.

Waiting for an answer is not being stuck: while a question of its own waits, its quiet does not count (the question
has its own ladder). Two more settings belong to that ladder: how long a question may wait on a peer before it moves
on (8 min), and how long one may wait on you before heed reminds you (15 min). A reminder is a steering row, and
Needs you notifies again, once.

When a worker is stuck, heed climbs the ladder for it, and every step is a steering row:

1. **Try another way.** heed tells the worker what it saw and to note what it tried, then take a different approach.
   The nudge is a message like any other: typed into its pane once its agent is idle and you are not typing there.
2. **Ask.** Still stuck ten minutes later, heed asks on its behalf how it should go on ("try a different approach" or
   "stop and wait for the owner"). Getting a worker unstuck is a reversible choice, so the question goes to a peer at
   work nearby, then the controller, then you, as any question climbs ([Steering](steering.md#the-ladder)). The answer
   is typed into the worker's pane.
3. **Over.** Once it moves again (or its worker ends), the episode ends.

`:swarm.stuck <estimate|errors|quiet|peer|you> <value>` changes a setting for the goal's run (`0` turns one off;
the estimate is a ratio), and is a steering row. A follow-up run starts with the same settings.

## What it used

Each worker's hooks report its tokens and cost (estimated from `[usage.prices]` when the agent reports none). heed
keeps them on the worker's record as it works, every cent or ten thousand tokens, not only when it ends, so the run's
dollars count work in progress, a restart loses nothing, and reaching the dollar limit pauses it as before
([Running](running.md#at-a-limit)). The Plan card shows the run's spend against its limits.

## Not yet

- No hook reports "stuck", so Hunch learns working, waiting and done from your screen snapshots, and judges stuck from
  its checkpoint alone. Before it has learned from your snapshots, the checkpoint is rarely 50% sure of a pane, so
  heed's guess usually stands until it has.
- Codex and other agents report failures only as far as their tool output says so.
