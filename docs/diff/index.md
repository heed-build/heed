---
navigation_title: Diff
description: The Changes modal, what the agent changed by source, scope, file and hunk.
---

# Diff

`gd` opens the Changes modal over the session: what changed, file by file, hunk by hunk, with word-level highlights.
The session stays behind it where it was, and the status bar reads ZOOM while it is open. The **3 files +39 −2**
element in the status bar opens it too.

![The Changes modal: commits and files on the left, the diff on the right, and a note under a line](../images/shots/diff/overlay.png)

![The diff's left side: the branch's commits, then its files with their status, whether each is staged, and the lines added and removed](../images/shots/diff/files.png)

In a window narrower than about 900 points there is no room for the files beside the diff, so the modal opens on the
files alone, and a file's diff is a screen of its own (see [In a narrow window](#in-a-narrow-window)).

| Key | |
|---|---|
| `⇥` / `⇧⇥` | Scope: **all**, **committed**, **staged**, **unstaged** |
| `p` | The scope menu (below) |
| `]s` / `[s` | Next / previous source: the worktree, each open pull request, all of them |
| `c` | One commit at a time (cycles through the branch's commits) |
| `]f` / `[f` | Next / previous file |
| `n` / `N` | Next / previous hunk |
| `j` / `k` | Move by line |
| `v` | Select lines (below) |
| `a` or `↩` | Write a note on the line, or on the selected lines |
| `s` | Send the batch to the agent: your notes and the review threads you picked |
| `]t` / `[t` | In a pull request: next / previous open review thread (`␣` picks it, `x` skips it) |
| `gd` or `⎋` | Close |

See [Reviewing changes](reviewing.md) for the split view, for notes and for a pull request's review threads.

## In a narrow window

Under about 900 points the files are not a sidebar. `gd` opens on the list of changed files: each row has the path with
its directory dimmed, a glyph for what happened (added, modified, deleted, renamed), the lines added and removed, a thin
bar of how big the change is against the biggest file, a dot when the file is staged and a bubble when it has queued
notes. `j` and `k` move, `↩` or a click opens that file's diff, and `⎋` (or **Files**, above the diff) comes back to the
list with the cursor on that file. `⎋` on the list closes the modal. `]f` and `[f` still step between files from inside a
file. From 900 points the sidebar is back, and nothing else changes.

![The Changes modal at 560 points: the list of files, each with its status, its size and a bar of the change](../images/shots/diff/narrow-list.png)

## Worktree and pull requests

The menu beside the title switches what the modal shows the changes of. **Worktree** is what the session changed
against its base; its scope bar (**All**, **Committed**, **Staged**, **Unstaged**) narrows it. Under it comes each open
pull request the session opened, with its checks and review state (`1 failing · changes asked`, `approved · green`), then
**All open PRs** when there are two or more. A pull request's diff is `gh pr diff`, read when you choose it; it has one
diff, so choosing a scope goes back to the worktree. The files and the notes follow the source.

![The scope menu open under the title: the worktree, two pull requests with their checks and review state, and all open PRs](../images/shots/diff/scope-menu.png)

## With the mouse

The scope bar and the menu are buttons, as are **Unified** and **Split** (`t`), **Send N to the agent** and the close
button; a click outside the modal closes it. A file in the list shows that file; a commit shows that commit alone, and
**all** the whole branch again. A click on a line moves the cursor there. Hover a line and a **+** appears in its
gutter: click it to write a note on that line, or drag it over more lines to write one on the range.

## Selecting lines

`v` starts a selection on the line under the cursor, and `j` and `k` extend it. With the mouse, drag over the lines,
or shift-click where the selection should end; a click on a hunk's header selects the whole hunk.

![Three lines selected in the unified diff](../images/shots/diff/select.png)

While lines are selected, `a` writes a note on them (the composer opens under the last of them and names the range),
`A` asks the agent about them (`About path lines 77-78 …`), and `y` copies `path:first-last`. A right-click on a selected line offers the same, for
all of them; a right-click anywhere else moves the cursor there first. `⎋` drops the selection, and a second `⎋`
closes the overlay.

Selecting works in the unified view; the split view is for reading.

## In this section

- [Reviewing changes](reviewing.md): the split view, notes to the agent on a hunk, and review threads under their lines.

**Next:** [Hosts](../hosts/index.md).
