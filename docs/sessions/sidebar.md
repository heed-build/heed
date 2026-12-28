---
description: The sessions sidebar, its groups, and the collapsed rail.
---

# The sidebar

The sidebar lists every open session. Grouped by status, whatever needs you is near the top; grouped by anything else, nothing moves.

![The sidebar: pinned sessions, then those needing you, stalled, working, watching and parked](../images/shots/sessions/sidebar.png)

The bar at the foot of the rail holds **Group**, **Sort**, **Filter** and **Density** as four quiet glyph buttons, and the
**Repos** and **Worktrees** buttons with their counts ([below](#grouping-and-sorting)); the
bordered **+** button in the header runs what `o` does, and a right-click on it offers **new chat** (`gc`). Every group,
special or repo, has the same header: a tile, its name in semibold, a chevron at the right and, only when sorted by idle, a
quiet note on a repo's right (how long its quietest session has been left alone); Can close says `merged`. An open group
shows only the chevron; a folded one shows its count beside it. Needs you wears a violet hand,
Pinned a pin. Click a header, or fold with `za`.

| Group | Holds |
|---|---|
| **Pinned** | Sessions you pinned with `m`, in the order you pinned them. `'1` to `'9` jump to them. |
| **Needs you** | Blocked or asking: an agent waiting on you. Also a PR with feedback and no session to send it to. |
| **Stalled** | A PR of the session used its get-it-green rounds without a new approval, so heed stopped sending. `zr` gives it another round. |
| **Working** | Agents busy on their task. |
| **Watching** | Heed is getting a PR of the session green or merged. Leave these be. |
| **Chats** | [Chats](chats.md): sessions with no repo or worktree. One that asks or is blocked is in Needs you instead. |
| **Parked** | Sessions you set aside with `zz`, and finished ones. |

A session that started from work by an [external contributor](../github/browse.md#external-contributors) shows the grey `external` glyph
before its age (hover for who and what heed did), and its inspector says what heed did: it ran none of the setup, and a reopen runs none either.

![A session started from an external contributor's work](../images/shots/sessions/external-origin.png)

A session whose agent is working shows three short bars, green, blue and violet, that draw left to right one after
another and start over, the last with a cursor at its end: the same glyph is on the agent's tab, in the inspector's
events line and on a helper's line. With reduced motion on, the bars stand still at about four fifths. Heed uses three
different signs for three different things: those bars for an agent working, a ring for the app itself waiting on
something (one to a pane, never one to a row) and a still question mark or hand for a session that waits on you.

Each row has one shape: the session's state glyph, its title (`zt` shows worktree names instead; hover for the other, and
for the other repos the session touches) and, at the end, a pin, the other repos' tiles, one glyph for its PRs, an `external` glyph when it started
from an outside contributor's work, and how long it has been since you touched it, in quiet grey: colour on a row means state, so a
row that waits on you takes a tinted pill (below) instead of the age. A title heed just renamed has a small blue dot until the cursor
has been on it. A second line shows only when there is something to say, and it says it without sentences: the session's repo (its tile and
name) when the groups are not by repo. Words stay only where nothing else says it: `can't hear it` and why a session can close (a stall, a rate limit and a stopped agent are pills). A session with no repo record still shows the best it has: the repo of a PR it
tracks, else its worktree's folder. Grouped by repo, the second line leaves out the repo its header names. The cursor's
row has the same lines as any row; what the rows leave out is under the [inspector](inspector.md)'s summary. Pin keys
(`'1`) and the numbers that count rows from the cursor show while keys do (`F`).

**A session that waits on you lights up.** A blocked session (its agent asks for a permission) shows a raised hand in amber,
its row tints amber with a soft edge and its pill says how long it has waited (a hand and `2h`). A session that asks you
something shows the violet question mark and tints violet. The glyph and the colour say it, so the row carries no
sentence about what it asks or wants. Nothing moves or pulses. The pane header of its agent carries the same hand and the
same words, and the right rail has the question. Heed does not repeat the agent's prompt: you answer it where it is, in
the agent's own prompt in the terminal, and `gy` still lists every ask in one place.

**PRs at a glance.** One glyph at the right of the title stands for all of the session's PRs, in the state of the most
pressing one (the same ranking Autopilot uses, so conflicts count). There is no number: the tooltip says how many.

| Glyph | Means |
|---|---|
| nothing | No open PR, and nothing merged that is still news |
| grey pull-request glyph | A PR is open and nothing needs you: checks running or passed, in review, a draft, feedback sent |
| the same, with a tiny green dot | A PR meets every merge requirement |
| amber | Changes were requested or review threads are open: your turn |
| red | A check failed, the PR conflicts with its base, or heed is stuck or stalled on it |
| a plain check | Every PR is merged. Drawn only while the agent is not done, so a done row never shows two checks |

**The status pill.** In the age's place, a session that needs something draws a small pill: the state's icon and how long.
Working and paused rows have none (the state glyph already says it); they show the quiet idle time as before.

| Pill | Means |
|---|---|
| amber hand and `23h` | Waiting on a permission since then |
| violet question mark and `2h` | Asking you something |
| red `!` and `3h` | Stalled after its get-it-green rounds: the tooltip says `Stalled after 3 rounds, last output 3h ago` |
| amber hourglass | Rate limited (amber, as the dashed ring of its state glyph) |
| grey power glyph | Its agent is not running |

The words are in the tooltip. On a narrow rail (260 pt or less) only the high-value states keep a pill, as an icon-only
20 pt disc: waiting, asking, stalled and rate limited; a quiet PR glyph and the external glyph give way first when the
title would otherwise fall under about 14 characters.

**The other repos.** A session that touches more than one repo shows, before its PR glyph, only the additional repos' tiles,
overlapped, up to three, with a small `+` when there are more: no text and no count. Hover lists them with their PR states;
a click opens the repos popover (`zB`) at the mark. A session in one repo shows nothing, and condensed and narrow rails
leave the mark out (the title's tooltip still names them). The end of the row, left to right: other repos, external,
PR glyph, pill or age, id.

The external glyph (a person with a shield) is grey, not violet: violet already means a session that asks you something.

Hovering the PR glyph gives the summary first (`2 PRs · most pressing: #44 failing: lint`), then a line for each PR with its
state, open comments, whether changes were requested and whether heed is on it (a PR heed is working on is also in
Watching), or from four open PRs the counts by state. A click, or `zP`, opens the PR popover: a row for each PR with its state glyph, number, title,
a short checks bar and its comment count; on the row under the cursor the glyph of the autopilot button (`a` runs it:
Make it green or Get it merged, as the PR's card does). With many PRs the popover has state chips with the counts
that filter the list (`c` cycles them), most urgent first, a fade, and Open all in Browse. `↩` reads the PR, `b` opens its
repo in Browse.

![A row with many open PRs: the popover's state chips](../images/shots/sessions/row-prs-many.png)

**Other repos.** A session in more than one repo says so in its title's tooltip (`Also touches: ingest · markgraph`), in the
[inspector](inspector.md)'s summary and on the row card (`zI`). `zB` opens the repos popover: the prompt the session was given on one line, then a row for each other
repo with its state (`#1920 approved`, `3 files`, `↑2`, `clean`), most active first. With eight or more repos it gets a
filter (`/`) and state chips (`c`), and Open all in Browse.

![The PR popover: each PR with its state, number, title, checks bar and comments](../images/shots/sessions/prs-popover.png)

![A session with many PRs: the popover's state chips](../images/shots/sessions/prs-popover-many.png)

![The repos popover: the prompt on one line, then a row for each other repo](../images/shots/sessions/repos-popover.png)

![The repos popover with many repos: filter and state chips](../images/shots/sessions/repos-popover-many.png)

**The row card.** Rest the pointer on a row and a card opens to the right of the sidebar, over the terminal and never over
the list, level with the row. It names what the agent is doing and for how long, the summary and the prompt (each cut to
three lines, the prompt's links as chips), the first repo and how many more, and every open PR with its checks bar and
comment count. Moving the pointer off the row, any key, or a dialog, the keys view (`F`) or a popover opening closes it;
moving to another row while a card shows swaps it at once. `zI` opens the card of the row under the cursor without waiting.

![The row card: what the agent does, the summary, the prompt, the repos and every open PR](../images/shots/sessions/row-card.png)

**Links in a prompt.** Wherever a prompt is quoted, its links are chips. A GitHub issue or PR link is `#88 docs-toolkit`
(with its title when it is the only thing there and heed knows it), any other site is its host and the end of its path,
and two or more links lead as chips with `+N` for those past the second. Query strings are never shown, and a chip
opens its page.

![A prompt's links as chips: #88 docs-website, #2841 docs-toolkit, +1](../images/shots/sessions/prompt-chips.png)

![One session row: its state glyph and title, how long ago you touched it, then its repo and what heed is doing about its PR](../images/shots/sessions/row.png)

**Kind and size.** The inspector's summary shows every repo of the session (one chip per worktree, then one per repo it
opened a PR in), the kind of work (`feat`, `fix`, `refactor`, `docs`, `chore`, `plan`) and its size, and `↑2` in amber for
commits not pushed and `~3` for files not committed (summed over its worktrees, only when there are any; hovering `↑` says
when no PR carries those commits yet). The kind is the one picked in Start work or named by heed; else what its PR's title says
in conventional-commit style (`fix(nav): …`); else its branch's prefix. `K` (`:session.kind docs`) changes it. The three bars
are its size against where its branch left the base, committed or not: one under 100 lines, three past 800 lines or 20 files.
Heed measures it for open sessions' worktrees, again each time their agent finishes a turn. The same badges show on the
session's [Mindmap](../insights/mindmap.md) card. The numbers on the left of a row are relative to the cursor, as in vim: the
number on a row is how many `j` or `k` presses away it is. They are not drawn while hint mode (`f`) is on, where the ids are the labels: the typed letters fade and the ids that still match read in full.

![Hint mode on the rail with p typed: the matching id reads in full, the others dim, no row numbers](../images/shots/sessions/by-repo-fmode.png)

**Titles follow the work.** A session starts with its prompt's first words as its title. Heed names it once its agent
finishes its first turn, and again when it opens a PR, from what it is doing now: on Apple's on-device model where the
Mac has it, else a model call (at most 40 a day). Once the session's [summary](../insights/ledger.md#what-why-how-and-affects)
has a *what*, the title is a short form of it (at most eight words) and is renamed whenever a new version's what changes,
so the title and the summary cannot disagree; that rides the summary's call and needs no budget of its own. A title that
is just a link or a bare host (a session started by pasting a URL) is replaced as soon as any what exists. A new name
has a blue dot until the cursor has been on the row, and the session's timeline and the ledger's versions keep the
old one. The first-name path renames a session at most six times, so a title settles. `R` (or
`:session.rename Your title`) gives it your title, which heed keeps; `:session.autoname` hands it back. Your title is
on its [Mindmap](../insights/mindmap.md) card too. `[sessions] name_sessions = false` turns naming off.

**How long you have been away.** The age on a row (`48m`, `3h`, `2d`) is the time since you last typed in the session
or went into it, not since its agent last did something. It shows from 15 minutes, always in grey.

A session with a get it green or get it merged [run](../autopilot/green-and-merged.md#runs) working, and each
[helper](../autopilot/helpers.md) on one of its PRs, gets a one-line child under it, in any group: the kind's glyph, the
verb and its target (`getting #412 green`), a time pill (`3m 00s`) and, instead of the kind's glyph once it is not working,
the state's: a hand when it waits for you, a check when it succeeded, a cross when it failed, a stop sign when it stopped.
Who runs it (`claude via ACP`), its latest line of output and its step are in the tooltip, not on the row. Condensed draws
the same line, only tighter. A 1 pt hairline under the row shows how far it is: a helper's plan steps done of all of them
(only when its agent sends a plan), a run's PR checks passed of all of them, a moving stretch while nothing says how far,
and nothing once it waits or is over. Hover shows **Stop** and **Open**; a click goes to the run's tab, or watches the
helper in a split under the session's panes (`gW`). The helper under the panes has the sunken well, and in hint mode (`f`)
each helper takes a letter key. The one thin tree line starts under the parent's state glyph, two points below it, runs
down past the children and turns into each child's glyph, whatever the parent's second line, PR glyph or density.
![The rail with two helpers under the pinned session: one-line children on a tree from the parent's glyph, pills and the other repos' tiles](../images/shots/sessions/rows-helpers.png)

![The same, condensed](../images/shots/sessions/rows-helpers-dense.png)

![A narrow rail keeps only the high-value pills, as discs](../images/shots/sessions/rows-narrow.png)

A helper has no tab of its own. The session itself gets one line at the foot of its panes for all the helpers on its PRs, however many (a PR held for the [personas' look](../personas/in-sessions.md) is the only other line there): what
needs you first, amber only then, and a finished one until you have seen it. `gW` watches the one helper, or lists
them when there are more; `gO` takes one over. Nothing is typed into the session.

![The lines at the foot of a session's panes: the helper line in amber on top, then a PR held for the personas' look](../images/shots/sessions/foot.png)

![The sidebar with a helper's row under the pinned session: a helper's one-line child: getting #2841 green and its time pill](../images/shots/sessions/helper-row.png)

![One helper on the session's PR: the line at the foot of its panes](../images/shots/sessions/helper-line.png)

![Watch it: the helper in a split under the session's panes](../images/shots/sessions/helper-watch.png)

Click a session to select it; double-click it (or press `↩`) to type into its agent (INSERT). Rows in the other lists (Attention,
Autopilot, Repos, Insights and the rest) take clicks the same way: a click moves the cursor there, a double-click opens the
row as `↩` does. A right-click opens a menu of what you can do with it, each item with its key
([right-click](../keyboard/mouse.md)).

## Needs you

Needs you is one queue with several sources. The sessions whose agents ask or are blocked are the group above. What
heed asks you that is not a session is not in the list: the rail shows sessions only, and these asks have no row there
(where they surface is open, see the plan). `gN` goes to them, newest first:

- a goal's proposals to `GOAL.md`, and a goal heed marked done (`:goal.reopen` undoes it);
- heed's which-goal question for a new session or chat ([Attach](../goals/attach.md));
- a goal's question that is yours, a limit it paused at, or PRs heed could not move to their new base
  ([Steering](../goals/running/steering.md));
- reviewers held by the day's budget or with nowhere to run, and spawns held past the goal's cap;
- a colleague's change to one of a goal's sub-issues on GitHub ([the mirror](../goals/github.md)).

`gN` goes to the first ask (`:asks.focus <text>` to the one with the text in its title), `j` and `k` move through them
and on to the sessions, and `⎋` goes back to the session. The center shows the ask in place of a
session's panes, with its card and its keys: `y` `n` `m` `i` answer a which-goal question, `1`…`9` `i` `c` `A` answer a
goal's, `y` and `n` the limits, the held spawns and the colleague's change, `↩` goes to the goal. `x`, `zz` and the
other keys that act on a session do nothing while an ask is chosen. `ga` goes to the next session that needs you, and
when none does, to the asks.

A goal's question notifies as an agent asking does ([Notifications](../outside-the-window/notifications.md)).

## Watching

A session is in Watching while heed is doing something about one of its PRs: feedback sent and not yet addressed, get
it green on `auto` with checks failing or threads open, or merging on and the PR on its way. The PR glyph's
tooltip says `heed is on it` for that PR; the cursor row shows everything. The agent's typing bars still show while it works
on what heed sent.

![Watching and Stalled in the sidebar](../images/shots/sessions/watching.png)

**Typing makes it yours.** Once you type into a session, it goes back to Working or Parked, by its agent's state, and
stays there until heed next does something on one of its PRs (sends feedback, updates the branch, merges). So a session
you keep working in, that has PRs in flight, stays where you work. Its PRs still show their state on the row.

**Pinned sessions stay pinned.** The PR glyph's tooltip says `heed is on it` whenever heed is getting a PR green or merged, and a
stalled one still says so, typed in or not.

**Needs you comes first.** An agent that asks or is blocked is in Needs you, whatever heed is doing. And a session you park (`zz`) stays in Parked while heed works on its PRs.

The cursor stays on its session. When a session changes group (a parked agent starts working, or one starts asking),
the rows move but the selection does not, so what you are looking at, and typing into, never switches under you. Heed
does not move the session under the cursor at all: a session it starts or stops watching changes group when you move
off it. What you do yourself (pin, park) and what needs you show at once.

## Grouping and sorting

One bar, clamped to the foot of the rail, says how the list is grouped, sorted, filtered and drawn, and changes it. It
holds four quiet glyph buttons on the left, each with a tooltip that names its key:

- **Group by** and **Sort by** open their choices above the button, the button sunk while they are open; with keys shown (`F`) each choice has its number, and `r` reverses the sort.
- **Filter** opens the [filter menu](filtering.md#the-filter-menu). While filters narrow the list the funnel is tinted blue and wears a count badge (`:sessions.menu filter` opens it from the keyboard).
- **Density** is a toggle: its glyph is the current mode and a click flips between quiet and dense (`zR`), sunk while dense.

On the right, **Repos** and **Worktrees** carry how many there are (a number, then the glyph; the glyphs sit in one right-aligned row at the edge of the rail's content, whatever the numbers say, and `1.2K` stands for 1,200) and leave for [Browse](../github/browse.md): **Repos** (`zb`, `:sessions.repos.open`) opens All checkouts on **Issues & PRs**, **Worktrees** (`zW`, `:sessions.worktrees.open`) opens All checkouts on the [Worktrees](../worktrees/index.md) tab, every worktree grouped by repo. On a narrow rail (a third of the window) the two keep their glyphs, in the same place, and drop the numbers; the tooltip still says them. Each choice is a
command too, with a key in the sidebar, and `:sessions.group`, `:sessions.sort` and `:sessions.rows` complete their choices:

| | Key | Choices |
|---|---|---|
| Group | `zG` (`:sessions.group repo`) | **status** (the groups above), **repo** (each session's first repo), **goal** (the goal it serves; the rest last), **none** |
| Sort | `T` (`:sessions.sort idle`) | Grouped by repo: **recent** (the repo used last first), **name** (the repo's name, A to Z) or **created** (the repo whose newest session was created last first, and the sessions in each group newest first); under recent and name the sessions in a group are the ones you used last first. Otherwise: **auto** (`attention`: as they came, Parked last touched first), **idle** (longest first), **created** (newest first, `:sessions.sort newest` still works), **name**; created never moves a session you use, and ties keep their order; **Reverse** (`r`, `:sessions.reverse`) turns it round. `:sessions.sort touched` and `size` remain |
| View | `zR` (`:sessions.rows dense`) | **Quiet**, two lines a row, or **Dense**: one 28 pt line with the state, the title, the PR glyph, the age and the id last |

The id (`ka`, `mo`) is a quiet keycap, monospace in a capsule with a hairline (a little stronger on the row under the cursor), after the age, in one column at the right edge of every row, quiet and dense.
A fading hairline in the gap above each group (not the first) separates the groups.

**Pinned** and **Needs you** are groups of the status grouping only, where the groups are states. Grouped by repo, goal
or nothing, no session is lifted out of its group: each stays where the sort puts it, and its own row says what it is.
A session that waits on you stays quiet: a small glyph (a question mark when it asks, a hand when it is blocked) and its
words in violet or amber, never a filled row, so the row under the cursor is the only one with a fill. A pinned one keeps
its pin glyph. A folded group that hides waiting sessions turns its name violet (amber when one is blocked) and shows the
question mark or the hand before its count, so it still says it holds one. Grouped by repo, the groups and the sessions in
them are ordered by what you used last (or the groups by name, from the Sort button), and a parked session stays in its
group, after the live ones, dimmed.
A stored grouping by campaign (an older version) reads as status. The choice is kept on this Mac.

![Sessions grouped by repo: each session in its repo, the one that needs you lit in place](../images/shots/sessions/by-repo.png)

![Dense rows: one line a row, idle longest first](../images/shots/sessions/one-line.png)

## Folding

Click a group's header, or press `za` (`:sessions.fold`) on a session in it, to fold the group: its header stays, its rows
go, and `j` and `k` skip them. The chevron at the right of a header points right while the group is folded, and only a folded
group shows its hidden count, right-aligned beside it. And `}` and `{` open a folded group next to the one you are in. **Parked** starts folded. Folding the group the cursor is in first moves the cursor
to the nearest row outside it, so what you look at never disappears; selecting a session in a folded group (from History, a
goal or `ga`) opens it. Pinned and Needs you (status grouping) fold too, and `'1` and `ga` open a folded group to reach their row. Which groups you folded is kept on
this Mac. The status card counts what is shown: `1 of 7`.

![A folded group: its header with the hidden count beside the chevron](../images/shots/sessions/folded.png)

![Grouped by repo with a group folded: its name in violet, the question mark and the count beside the chevron](../images/shots/sessions/by-repo-folded.png)

![A folded group that hides a blocked session: its name in amber, the hand and the count beside the chevron](../images/shots/sessions/by-repo-blocked.png)

## Selecting several

`v` starts select mode on the row under the cursor, `j` and `k` extend it, and `space` or a click picks or drops a row.
Picked rows tint amber with a check in place of the state glyph. The bar under the filter becomes the selection
bar: how many are selected, then Pin, Delete, a divider and a Done button (an x). `m` pins (or unpins when all are
pinned), `zz` parks (or unparks) and `x` closes, asking once for all; the Delete button deletes, asking once for all.
`⎋` or Done leaves select mode and does nothing to the picks.

![Select mode: rows picked, and the selection bar with Pin, Delete and Done](../images/shots/sessions/select-mode.png)

## Can close

A session whose work is done with leaves its group for **Can close** at the bottom: every PR it tracks merged or
closed, nothing in its worktrees not pushed or not committed, its agent neither working nor waiting on you, and no
follow-up left open in its [ledger](../insights/ledger.md) entry. A pinned session, or one that needs you, stays where
it is. Heed never closes anything itself: `X` (`:sessions.close.ready`) closes everything in the band after one
confirmation, each to History as merged or closed, and `R` in History reopens one.

![Can close at the bottom of the sidebar](../images/shots/sessions/can-close.png)

The Repos and Worktrees buttons at the foot count them; `gb` opens [Browse](../github/browse.md), whose second tab is [Worktrees](../worktrees/index.md).

## The rail

`zs` collapses the sidebar to a narrow rail, bare on the window with no island or border around it: one tile per session, the repo's avatar with the session's state as a badge
on its corner (purple asks, amber blocked, blue working, a green check done, a hollow ring idle) and its two-letter id
under it. The tiles are always in the order the sessions were created, newest first, whatever the sidebar's own grouping and sort say: a new
session appears on top and selecting one never moves any tile (the order is not the used-last one, which would put the selected session
always on top; `⌃Tab` still walks that one). With the sidebar sorted by Created and Reverse on, the rail turns round with it. The rail does not number them, and a `+N` at the
foot says how many do not fit (a click opens the sidebar). A session that waits on you has its id in the amber or purple
of its state. `zs` again brings the sidebar back.

Rest the pointer on a tile and a flyout opens beside the rail with that session's card (title, repo, what it is doing,
its last words, notes and PRs) and the sessions that need you; there is no need to click. Moving to another tile
switches at once, moving into the flyout keeps it, and moving away closes it a moment later. A click on a tile still goes
to that session (a double-click types into its agent), and `⎋` closes the flyout. The terminal is never resized.

![The collapsed rail](../images/shots/sessions/rail.png)
