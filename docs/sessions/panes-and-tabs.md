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

## Tasks and the Runs card

Pinned tasks open as tabs in new sessions, one each, running their command. The tab's glyph shows the last run: done
when it passed, a red square when it failed.

```toml
[repos."acme/docs-toolkit".tasks]
test = "dotnet test"
```

The **Run control** in the middle of the status bar is the way in: `▶ Run · test ✓ 2m  !`. It shows in Sessions, where
the bar names the session's worktree, and follows the session under the cursor. A click on **Run** opens the palette
(`:task.run`, `!`). A click on the result (`test ✓ 2m`) runs the last task again in the Runs card (`:task.rerun`, `g!`).
The result is the last run in the card: a green ✓ when it passed, a red ✕ when it failed (it stays until the next run,
and a click on it opens the card at the failure with `:task.show`), `■` when it was stopped. While a run is going the
control shows the working glyph, the task and its elapsed time, and **stop** (`:task.stop`); a click on the task brings
the card into view. With no run yet it is just **Run**, and **no tasks** (dimmed) says the worktree offers none. When
the bar is tight the control drops its key, then the task's name, then the age, and goes entirely before it would touch
the branch or the path.

![The Run control after a pass](../images/shots/sessions/run-control-passed.png)

![While a task runs](../images/shots/sessions/run-control-running.png)

![After a failure](../images/shots/sessions/run-control-failed.png)

`!` (`:task.run`) opens **Run a task**: a palette over the session's worktree, opening upward from the Run control.

![Run a task](../images/shots/sessions/run-control-palette.png)

Under the search field it shows the agent's working folder and where it is, this Mac or a host, so you know where a run
goes. The list has three groups: **Pinned**, **Found in this worktree · <source>** and **Built in**. Each row has a chip for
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
