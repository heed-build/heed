---
description: "The inspector: what the selected session is about, its PRs and issues, and what was learned and left open around it."
---

# The inspector

The inspector, on the right of the Sessions view, shows the selected session's surroundings. Each fact shows one line and
opens on demand. The top part scrolls; the **dock** at the bottom (four actions, with the session's ports and loose ends) stays put.

![The inspector: summary and goal, PRs and issues, then loose ends and agent events at the bottom](../images/shots/sessions/inspector.png)

At the top, scrolling:

- **Summary**: its [ledger](../insights/ledger.md) entry as one quiet card. The header holds the version
  (`v2 · PR merged`), a **Timeline** glyph and the glyph that hides the rail. **What**, the result, shows in three lines at
  most, with the goal line under it. Rest the pointer on the card and a flyout opens beside it with the rest: the version
  stepper, What, **Why**, **Affects** (the components the work touched as chips, with the repos they are in) and **How**.
  It closes a moment after the pointer leaves both the card and the flyout, and does not open while a key is mid-way or
  something else of the rail is open. A click on the card opens the [timeline](#the-timeline). `zy` and the other
  pill keys still open one part of it as a popover under the card; `⇥` or `l` moves to the next, `h` to the one before,
  `⎋` closes it. An entry written before the structured summary shows its old summary until it is next written; with no
  entry yet, what its agent said last. The goal line: click it to go there; right-click to move it to another goal or
  take it off; the [Mindmap](../insights/mindmap.md) campaign's stage sits beside it.

![The compact rail: What in three lines, pills, a goal line, pull requests, issues, and the dock](../images/shots/sessions/rail-compact.png)

![The Affects pill's popover: the components and the Why line, beside the pills](../images/shots/sessions/rail-affects.png)

- **Pull requests**, open first, then merged, then closed, each newest first. A merged or closed one shrinks to its
  number and title. An open one has a row for each part of its way through:
  - **checks**: the bar, one segment a check, and the one that failed;
  - **review**: the state in words (approved in green, changes requested in amber), its open threads (`2 threads`, or
    `no threads`), how many comments they hold, and the reviewers' avatars (initials until they load), each ringed by
    their latest verdict;
  - **the agent**: only while something heed sent it is open: what it is doing about it, and heed's rounds for this PR
    as dots, lit as each is used;
  - **heed**: its background runs on the PR as small blocks, oldest first (green pushed, grey no change, red timed out
    or failed, blue running; click one to open it).

  Each open PR is its own card on the canvas, with no frame round them; the header and the merged line are plain rows
  between them. Under each open card shows the button that makes sense now, and only
  that one:

  | Button | Shows when | Click |
  |---|---|---|
  | **Make it green** | a check failed, review threads are open, or changes were requested, and heed is not on it | sends everything new on the PR to the agent now |
  | **Get it merged** | every check passed, it is approved or needs no review, no thread is open and it can merge | merges it now (`gh pr merge`) |
  | **Request review** | it is a draft, or nobody was asked to review it and there is nothing else to do | asks the repo's reviewers |
  | progress and **Stop** | heed (a helper or a run) works on it | stops that work |

  A merged PR dims to its title and has no button. **Make it green** and **Get it merged** are split buttons: the main part
  always does it now and never asks a second time. Its glyph says whether heed would do it by itself for the repo: a bolt when
  `green = auto` (or `merge = auto` or `heed`), a pointer when it waits for you (`ask` or `off`); hover says which setting. The
  caret opens the **quick settings** under the card: the level with the same glyphs, whether it applies to this repo or all of
  them, the max rounds, and **More in Settings**. `⎋` closes it.

Every open PR is a full card, however many the session tracks, most urgent first: failing a check, changes requested or
review threads open, then running and waiting, then green and approved (a PR with nothing yet to know is a full card too,
with its retry). From **four or more** tracked PRs, the merged and closed ones fold into a count (`3 merged`) that opens
on a click. The merged count is said once, on that line; the header says what needs you: `1 failing · 1 review · 2 green`.
When every PR is merged, the rail shows the header and the `32 merged` line only.
Opened, the finished ones are one calm list, not a card each: a line per PR (the merge glyph, `#number` and the title;
`repo #number` for a repo other than the session's), a hairline between lines, a wash only under the pointer. A click
opens the PR and a right-click has its menu, as before. The list is as tall as nine lines and scrolls; only the lines
in view are built, so ninety-six merged PRs cost what nine do.

![The merged PRs of a session as one island of lines](../images/shots/sessions/merged-pulls.png)
A PR is on one session's rail only: the session on its branch, or the one you moved it to ([One PR, one session](../github/tracking-prs.md#one-pr-one-session)).

![A session with seven PRs: the four open ones are full cards, most urgent first, and three merged ones are a count; below, the dock](../images/shots/sessions/many-pulls.png)

![The inspector's Pull requests section: three PR cards in a well, the open one with its check bar, its review row and Make it green, the merged one dimmed to its title](../images/shots/sessions/inspector-prs.png)

![The quick settings under Make it green: level, applies to, max rounds](../images/shots/sessions/quick-settings.png)

  The speech bubble with a number beside it counts the open review threads and opens the PR in the
  [diff](../diff/reviewing.md#review-threads) on the first one, where you pick which go to the agent.
- **Issues**, open first. From four, the open ones are a line each (four at most, then `N more open`) and the closed ones
  fold into a count (`3 closed`) that opens on a click. The header counts them and has a popout glyph.

At the bottom, the **dock**, which never scrolls away. It is a plum island of its own, so it reads as the place you act:

- A **tab** at its top right carries the session's id and what it is doing now: `pa · working` with the working glyph,
  `pa · needs you` with a lit dot. A click on the tab opens the agent's events: the model and what it used, as far as its
  [hooks](../agents/hooks.md#model-and-usage) tell (`claude · model-a · 12.3k in / 4.1k out · ≈$0.42 · ctx 38%`), its
  subagents, and the latest states, newest first.
- Four buttons of equal weight, each a named command with its key: **Open diff** (`gd`), **Second opinion** (`gL`, which
  asks the persona panel for a look, or opens its verdict), **Tackle loose ends** (`ge`, which opens the
  [loose-ends pane](loose-ends.md)) and **Park** (`zz`; **Unpark** on a parked session). With nothing left to tackle,
  Tackle loose ends wears a lock and its tooltip says so.
- Under the tab line, up to two chips, both closed to start with: **`N ports`** (green dot) and **`N loose ends`** (amber).
  A click opens the list inside the dock, which grows and scrolls inside. Ports are each TCP port in LISTEN state under
  the session's terminals, and each address a terminal printed that answers, as `:5173`, what is behind it and **Open**,
  which opens it in your default browser; the dot says whether anything answered (green, amber for a 4xx, red for a
  5xx), and a page's favicon replaces it. A port goes when its process stops. `gx` opens the Ports popover, with each
  port's process, pid, status and age, and **Open** and **Copy**. Loose ends are the same set **Tackle loose ends** works
  through, so the count and the button agree; a dot is amber once one is over a week old. With nothing to show, there are
  no chips. heed only looks while the session is on screen, only at processes under its own panes, and only at loopback;
  a session on a host lists none, because what listens is on the host. Page titles are other people's text and are shown
  as text.

![The Ports popover over the dock](../images/shots/sessions/rail-ports.png)

![The dock: four actions and the ports and loose ends chips](../images/shots/sessions/helpers-card.png)

![The dock at rest: the working tab at its top right, the two chips, the four actions](../images/shots/sessions/dock.png)

![The Ports chip open inside the dock](../images/shots/sessions/dock-ports.png)

![The loose ends chip open inside the dock](../images/shots/sessions/dock-loose-ends.png)

![The dock with nothing to show: no chips, only the actions](../images/shots/sessions/dock-empty.png)

Two sections scroll with the rest when they have something to say: **Learned decisions** (what was decided in the
session's campaign and still stands, pinned ones first; three lines show) and **Overlapping sessions** (other open
sessions changing the same files in the same repo; click one to go to it).

The worktree is not in the inspector: it is on the [status card](index.md#the-worktree-and-the-diff), with its path,
what is ahead and behind, and a menu.

## The timeline

`gV`, or the version pill or the popout glyph in the Summary's header, opens the timeline over the session (ZOOM). On the
left is the spine of what happened: the session started, each version of its summary written (with what it changed: `What
changed`, `Affects 2`) and each PR that merged or closed. On the right is the version you pick, in full: What, Why,
Affects and How, with the parts that changed since the version before marked (the What it replaced is quoted, a new
component is green with a `+`, a removed one red with a `−`). `h` and `l` move between versions, `j` and `k` down the
spine, `⇥` between the **Summary**, **Commits** (the branch's commits since it left its base) and **PRs** tabs, `y` copies
the version as text, `⎋` closes.

![The timeline: the spine on the left, v3 on the right with what changed since v2 marked](../images/shots/sessions/rail-timeline.png)

## Many pull requests and issues

The **popout** (`gQ` for pull requests, `gi` for issues, or the glyph in either header) lists everything the session
tracks, one line each, over the session (ZOOM). It has a tab for each, a filter (`/`), state chips (All, Open, Merged,
Needs me; issues: All, Open, Closed) with their counts, groups by state and then by week (Open, Merged this week, Closed
this week, Earlier), how long ago the PRs were last read (`checked 4 min ago`, the oldest read among them) and a
refresh (`r`, the same as `gX`). `j` `k` move, `↩` opens the row on GitHub, `c` the next chip, `⇥` the other tab. The
filter here is its own box, drawn like the shared filter control; it matches words in the title, number and repo.

![The Pull requests popout: 13 PRs grouped by state and week](../images/shots/sessions/rail-pulls.png)

![The same popout on Issues](../images/shots/sessions/rail-issues.png)

## Links

**Click a link** to open it on GitHub. `go` opens the session's PR in the [diff](../diff/reviewing.md#review-threads), on its first open review thread,
and the [issue reader](../github/reading.md#issues) is a key away in Browse. A **right-click** on a PR card offers
the pilot's commands for that PR alone ([right-click](../keyboard/mouse.md)).

A session's issues come from three places:

- its prompt's closing words: `Fixes #12`, `Closes org/repo#3`, `Resolves <issue URL>`. Start work from
  [Browse](../github/browse.md) writes these for you;
- the issues its PRs close, as GitHub reports them;
- `heed issue add <url>` from the agent, or `gI` (`:issue.add <url>`; the copied URL when you give none).
  `:issue.remove` takes one off.

![The inspector's Issues section: docs-website#88, Old links to moved pages](../images/shots/sessions/inspector-issues.png)

A PR with a [run](../autopilot/green-and-merged.md#runs) working on it says so on its card: the agent and model, the round, how long,
and the key to its tab (`gv`), with the last line of the run's screen under it. Click the box to go to the tab.

![A PR card with a get it green run working on it](../images/shots/sessions/run-card.png)

With no PR and no issue yet, the inspector says what comes next. A pushed branch offers **Open a PR on GitHub**, the
compare page for the branch.

### Opening them in the browser

| Key | |
|---|---|
| `gB` | One link opens it. Several open a picker: `1`–`9` opens one, `j` `k` `↩` too, `a` opens all, `⎋` closes. None opens the repo. |
| `gl` | The same picker, even with one link |
| `gR` | The repo on GitHub (a session in several repos asks which) |

![gB on a session with three PRs and two issues](../images/shots/sessions/links-picker.png)

In the other views `gB` opens the item under the cursor and `gR` its repo.

## Runs

A session's get it green and get it merged runs are the blocks on each PR card's heed row. Click one to read it: the
agent and the model it was asked to use (and the one it actually ran), how long it took, how it went, its tokens and
`≈` cost, its branches and its last screen. A running one opens its tab.

`zi` collapses and expands the inspector. Collapsed (and in a window narrower than 1180 points) it leaves a 44 point strip of glyphs, bare on the window (no island or border around them, like the collapsed [sessions rail](sidebar.md#the-rail)), all drawn at one size, for the Summary, the pull requests, the issues, the ports and the loose ends, and the dock's actions at its foot. A dot on a glyph says what is going on: red when a check fails, amber when changes were requested or checks run, green when the pull request is fine, purple on the Summary while the session asks you. Rest the pointer on a glyph and its card opens as a flyout over the terminal, with no click (it opens after a moment, moving to another glyph switches at once, moving into the flyout keeps it, moving away closes it a moment later); a click pins it open until `⎋` or a click away, the first glyph opens the rail again. Under 720 points the rail is a drawer above the status bar: a handle with chips and, opened, one 124 point card for what to do now on this session (an ask, a failing check, changes requested, a loose end, a merge), stepped with `‹` and `›`, with no scrolling and no Diff button (`gd` opens the diff over the window). [Zen and window sizes](../zen/index.md#the-right-rail-in-a-narrow-window) has the keys and the rest.

A chat has no worktree, so its rail is three cards: Chat (its folder and what kind it is), Goal (the goal it is on, or the two ways to put it on one) and Events (what its agent last reported).
