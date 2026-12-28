---
description: Splitting, moving between, zooming and closing panes, and tabs.
---

# Panes and tabs

A session's terminals are panes, arranged in tabs. Pane keys start with `⌃w`, as in vim.

With one tab there is no tab bar. The focused pane's header carries the state glyph, the agent and the session, and, on
the right, three buttons: split right, split below and new tab (zoom joins them once the tab has more than one pane).
Open a second tab and the bar appears: each tab with its own state, `+` right after the last tab, and split right, split
below and zoom on the right. Close back to one tab and the bar goes again. The keys below work either way, and the
buttons run the same commands (their tooltips name the keys).

![One tab: the pane header with the agent's state and the split and new tab buttons](../images/shots/sessions/pane-header.png)

| Key | |
|---|---|
| `⌃w v` | Split right |
| `⌃w s` | Split below |
| `⌃w h` `⌃w j` `⌃w k` `⌃w l` | Focus the pane left, below, above, right (`h` and `l` alone work too) |
| `⌃w z` | Zoom the focused pane (again to unzoom) |
| `⌃w q` | Close the focused pane; the agent's pane asks first |
| `⌃w p` | Show or hide the [plan](agent-plans.md) beside the terminal |
| `gt` / `gT` | Next / previous tab |
| `gn` | New tab with a shell (or click `+`) |
| `⌃w c` | Close the tab and every pane in it (or click its `×`); a tab with the agent asks first |
| `g>` / `g<` | Move the tab right / left (or drag it) |

## Sizing panes

A split starts equal. Drag the line between two panes to resize them: the pointer turns into a resize arrow over it,
and the terminals on both sides reflow as you drag. No pane gets smaller than about twenty columns by four rows, however
far you drag or however small the window gets. Double-click the line to make that split equal again.

| Key | |
|---|---|
| `⌃w >` / `⌃w <` | Widen / narrow the focused pane |
| `⌃w +` / `⌃w -` | Make the focused pane taller / shorter |
| `⌃w =` | Make every pane in the tab the same size |

Each press moves the line by a twentieth of its split; a count moves it further (`4⌃w >`). The sizes are part of the
session's layout: they come back when heed relaunches, and when a session is resumed.

## Moving tabs

Drag a tab along the strip to move it: the other tabs make room as it passes them, and it lands where you let go. `g>`
and `g<` move the open tab one place right or left; a count moves it further (`3g>`). The tab you were in stays the
one you are in.

![After ⌃w v: the agent pane split, a new shell on the right](../images/shots/sessions/split.png)

![The tab strip: agent, shell and a tests task](../images/shots/sessions/tab-strip.png)

In a narrow window the strip scrolls when the tabs are more than it holds: the pane buttons stay where they are, and
the tab you switch to scrolls into view.

The keys that matter where you are looking are on the status card at the foot of the window, and `F` shows every key in
place. In INSERT the card says how to get back out.

## When terminals end

A pane closes when its terminal ends: `exit` or `⌃D` in a shell, or a command that finishes. The last pane of a tab
takes the tab with it.

When a session has no terminal left, whether by `exit`, `×` or `⌃w q`, heed asks what to do with it. The safe
answer is the default one:

- **Keep** (`↩`, `y` or `⎋`): the session stays, with a new shell in its worktree.
- **Close, keep the worktree** (`c`): the session moves to History; the worktree stays.
- **Delete** (`d`): the session moves to History and its worktree is removed, with its local branch. A worktree with
  work not saved anywhere else is kept, and the dialog says so.

Terminals that end together across several sessions were lost, not closed (heed quitting, or being replaced while it
runs), and no session is touched: they reopen on the next launch. The same goes for every terminal while heed quits.

![Every terminal of a session closed: delete, close, or keep](../images/shots/sessions/all-closed.png)

New sessions open with the agent alone; set `shell_split = true` under `[sessions]` for a shell beside it.

## How much a pane remembers

Every pane keeps its own scrollback in memory, including the panes of sessions you are not looking at. Heed caps it
at 16 MB per pane (about 13,000 rows of an ordinary 142-column terminal; idle history is compressed, so it usually
costs a fraction of that) and Kitty graphics at 64 MB per screen, instead of Ghostty's 50 MB and 320 MB. These
are set after your own Ghostty config is read, so they win over it. They apply to panes opened from then on, not to
the ones already open.

Scrolling back inside a pane therefore stops at about 13,000 rows. With [zmx](zmx.md), zmx keeps its own history of
the session (recent output, measured at about 10,000 rows) and replays it when a pane reattaches, so a relaunch is
not shortened by this cap.

When Heed's window cannot be seen (minimized, covered, on another Space, or Heed hidden) the panes stop drawing, and
they pick up again the moment it is shown.

## Tasks and the Runs card

Pinned tasks open as tabs in new sessions, one each, running their command. The tab's glyph shows the last run: done
when it passed, a red square when it failed.

```toml
[repos."acme/docs-toolkit".tasks]
test = "dotnet test"
```

The **Run button** in the middle of the title bar is the way in: a split button, `[▶ Run | ⌄]`, in the one slot the
title bar keeps for the view's main action (Browse has its refresh there, Goals New goal, Recall New ask). It shows in
Sessions, for a session that works in a worktree, and follows the session under the cursor. At rest it is flat in its
glass capsule and does not move; the glyph moves only when the pointer is over it, and while a run is going.

- The left half, **▶ Run**, runs the task that ran last in the Runs card (`:task.rerun`, `g!`); when nothing has run yet
  it opens the picker. This is a change from earlier versions, where a click opened the picker.
- The right half, **⌄**, and `!` (`:task.run`) open the picker.
- While a run is going the button is one sunken pill with the working glyph and the elapsed time. A click brings the
  Runs card into view (`:task.show`); with the pointer over it the glyph is a stop, and a click stops the run
  (`:task.stop`).
- After a run the button stays and holds the verdict and how long it took: a green ✓, a red ✕ or a grey square (stopped).
  With the pointer over it, it says **Run again** and runs the same task again.
- With no tasks in the worktree, or tasks held back for a session that began from an outside contributor's work, it is
  dimmed and its tooltip says why.

Below 1180 points the word Run goes and the glyph stays. When the title bar has no more room the button folds into
the `⋯` menu, which leads with the same entries (Run again, Pick a task, or the Runs card and Stop while a run goes),
each with its key; the `⋯` wears a red dot for a failed run and a blue one for a run going. `!` and `g!` work in every
state.

![The Run control after a pass](../images/shots/sessions/run-control-passed.png)

![While a task runs](../images/shots/sessions/run-control-running.png)

![After a failure](../images/shots/sessions/run-control-failed.png)

`!` (`:task.run`) and the ⌄ half open **Run a task**: a picker centred in the window, the list on the left and the selected task's details on the right: its command, what its last run printed, and how long its recent runs took (a bar each, green for a pass, red for a failure, and what a pass usually takes). Tasks you ran before come first, under **Recent**; typing narrows the list by fuzzy match, and the list is the cached one, so it opens at once.

![Run a task](../images/shots/sessions/run-control-palette.png)

Under the search field it shows the agent's working folder and where it is, this Mac or a host, so you know where a run
goes. The list has these groups: **Recent**, **Pinned**, **Found in this worktree · <source>** and **Built in**. Each row has a chip for
where it comes from, and what heed finds is:

- **mise**: the repo's own tasks from `mise tasks ls`, not global or hidden ones, run with `mise run`. A mise config
  that is not trusted yet offers none, and the picker says so.
- **make**: the Makefile's targets, with the description from a `target: ## Description` comment, run with `make`.
- **package.json**: its scripts, without install and publish hooks or a script's `pre` and `post` hooks, run with the
  repo's package manager: `pnpm run`, `bun run` or `yarn` by its lockfile, else `npm run`.
- **just**: a justfile's public recipes that need no argument, with the comment above each (or its `[doc]`), run with
  `just`. Private recipes and recipes with a required parameter are left out.
- **task**: a Taskfile's tasks with their `desc`, run with `task`. Internal tasks, tasks that `requires` variables and
  wildcard tasks are left out.
- **deno**: the tasks of `deno.json` or `deno.jsonc`, run with `deno task`.
- **cargo**: the `[alias]` entries of `.cargo/config.toml`, run with `cargo`, with what each expands to.
- **vscode**: the shell tasks of `.vscode/tasks.json` run as written, with `${workspaceFolder}` filled in; a task that
  needs another variable (`${file}`) is left out. A launch configuration of `.vscode/launch.json` runs when it is a
  plain node or python program with arguments. An attach, a compound, another debug adapter or a pre-launch task
  shows as one that opens in VS Code instead.

Where the repo defines no task for `test` or `build` (any task named `test`, `test:unit`, `build-docs` and so on, from
any source), the picker also offers the toolchain's own command, marked built in: `cargo test` and `cargo build` with a
`Cargo.toml`, `go test ./...` and `go build ./...` with a `go.mod`, `dotnet test` and `dotnet build` with a solution or
project file.

![!: the session's tasks, pinned and found in its worktree, then the built-in commands](../images/shots/sessions/task-picker.png)

Type to narrow the list. `↩` runs the task under the cursor in the **Runs card**, `⇧↩` (`:task.run.tab`) opens it in a
terminal tab of its own instead, where it stays beside the agent's tabs. A launch configuration heed cannot run says
**Open in VS Code** and `↩` opens the worktree there. Every other row ends with how its last run in the card went:
`✓` and its age, `✕` and its age, `■` stopped, `…` running, `○` never run. What a worktree offers is read the first time the palette opens on it; `⌃r` (`:task.refresh`) reads it again,
after a branch added a target or you trusted a mise config. `:task.run <name>` runs one by name without the palette.

### The Runs card

A run opens its own card under the agent's, with a gap between them like every other section; the agent stays in view
above. The card opens on the first run without taking the keys from the agent, and closes with its last tab. It runs
in the session's worktree with its mise environment, so the output is the real output and you can type into it; a
session on a host runs it on the host.

![The Runs card: test running, lint and docs passed](../images/shots/sessions/runs-card.png)

- **One tab per task.** Running a task again reuses its tab and replaces the output. A task that is still running
  focuses its tab instead of starting a second copy. A different task opens a new tab. The tab's glyph is the status:
  a spinner, a check, a red square.
- **The strip** names the command, the worktree and where it runs, the time and the exit status. **Stop** is there
  while it runs; **Send to agent** and **Run again** once it ended. `⋯` lists the same actions with their keys, and
  closing tabs.
- **Send to agent** types the run's output into the agent's prompt, fenced as output and without pressing return, so
  you read it and send it.

`⌃w j` from the agent's pane goes down onto the Runs card, and the pill reads **RUN**. RUN is NORMAL with a name, like
ZOOM and ASK: every key keeps its keymap, and the card's own keys sit in front of it.

![⌃w j: RUN, with its two keys on the status card](../images/shots/sessions/runs-mode.png)

| Key | Does |
| --- | --- |
| `a` | send the open run's output to the agent |
| `r` | run again, in the same tab |
| `s` | stop |
| `y` | copy the output |
| `zo` | open full width, and back |
| `gt`, `gT` | next and previous tab |
| `x` | close the tab |
| `X` | close every tab that has finished |
| `⌃x` | close all |
| `i` | type into the run; `⌃\` goes back |
| `⎋`, `⌃w k` | back to the agent |

`F` shows the keys on the buttons. `x` closes the session in the list in NORMAL and the run's tab in RUN; the pill
tells them apart.
Runs are not kept across launches: a run's output is not state.

![F in RUN: every key beside its button](../images/shots/sessions/runs-keys.png)

![The ⋯ menu: the same actions with their keys](../images/shots/sessions/runs-menu.png)

## Zoom

![⌃w z: the agent pane filling the center](../images/shots/sessions/zoom.png)

## Narrow windows

Two terminals side by side need about 900 points, three need about 1350 (60 columns each, plus their padding). In a
window narrower than that, heed stops squeezing them. If the window is tall enough, the panes are **stacked**: every
split that does not fit side by side is drawn one above the other, each pane full width, left to right becoming top to
bottom (pane 1 on top, the numbers keep their order). Each pane keeps at least 8 rows (`min_rows`) under its header; a
pane in a column of three gets a third of the height, and the split ratios you set are kept. Dragging a divider while
stacked resizes the stack, and that is the ratio saved. `⌃w h` and `⌃w k` move to the pane above and `⌃w l` and
`⌃w j` to the pane below (a split that still fits side by side keeps its own left and right).

When even the stack cannot give every pane its rows, the pane you are in fills the area and every other pane is a
30 pt strip under it with its number, its name, its last line of output and the key that brings it back. A dot on the
strip says something happened there since it went out of sight (blue for new output); when the agent in it asks, the
strip turns purple and says what it asks. `⌃w h`, `⌃w l`, `⌃w j` and `⌃w k` switch which pane shows, as they always
moved the focus, and so does a click on a strip.

![A narrow window: the agent fills the area, the shell is a strip with a dot for new output](../images/shots/sessions/panes-folded.png)

Nothing about the layout changes: splitting, closing and sizing work as before, the split comes back by itself when the
area widens (the line has 24 points of play, in width and in height, so dragging across it does not flip the layout
back and forth), and a terminal is resized only when the layout does. The width and height count what the panes get,
not the window: the sessions list, the rail, the plan pane and a helper split have already taken theirs. The plan pane
folds first, as one strip, while the terminals still fit side by side; then the stack; then the single pane with
strips. `⌃w z` is your own zoom and wins: it hides the stack and the strips too. Zen applies the same rule to its
centre column.

Turn it off, or change the width and the rows a pane needs, in `[panes]` (Settings, General, Panes). `auto_tab` is the
one switch for all of it, stacking and folding:

```toml
[panes]
auto_tab = true
min_columns = 60
min_rows = 8
```

## The plan pane

When an agent writes itself a list of steps, the session has a plan, and the plan is one more pane. It never opens by
itself: `⌃w p` shows it to the right of the terminal (and hides it again), and it is moved, zoomed, sized and closed
like any other. It has no terminal behind it, so typing never goes there. See [Agent plans](agent-plans.md).

![⌃w p: the plan beside the terminal](../images/shots/sessions/plan.png)
