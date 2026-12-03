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

## Task tabs

Pinned tasks open as tabs in new sessions, one each, running their command. The tab's glyph shows the last run: done
when it passed, a red square when it failed.

```toml
[repos."acme/docs-toolkit".tasks]
test = "dotnet test"
```

`!` (`:task.run`) runs any task of the session's worktree in a new tab of the same kind. The picker lists the pinned
tasks, then what heed finds in the worktree, each marked with where it comes from:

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

![!: the session's tasks, pinned and found in its worktree](../images/shots/sessions/task-picker.png)

Type to narrow the list, `↩` runs the task under the cursor. What a worktree offers is read the first time the picker
opens on it; `⌃r` in the picker (`:task.refresh`) reads it again, after a branch added a target or you trusted a mise
config. `:task.run <name>` runs one by name without the picker.

## Zoom

![⌃w z: the agent pane filling the center](../images/shots/sessions/zoom.png)
