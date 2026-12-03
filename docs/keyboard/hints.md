---
description: F shows the key of every action and a jump label on every row; type a label to go there, or a key to run it.
---

# Hints

heed keeps its windows quiet: key caps are not drawn beside every button, tab and row. `F` shows them. It puts heed in
HINT mode, which reveals two things at once:

- **The key of every action** on screen, in teal beside the thing it does.
- **A jump label** on everything you can jump to in the current view.

Type a label and the cursor goes there. Type a key and that action runs. `⎋` leaves.

![Hints in Sessions: a label on every session and pane, and the keys beside the actions](../images/shots/keyboard/hints-sessions.png)

| Key | |
|---|---|
| `F` or `f` | Enter HINT: labels and keys |
| a label | Jump: the cursor moves to the labelled item |
| an uppercase label (`A` for `a`) | Jump and act: a pane enters INSERT, and some list rows open |
| a key that no label uses | Leave HINT and run that key, as in NORMAL |
| `⎋` | Cancel |

`f` and `F` do the same thing. Before, `f` showed labels and `F` jumped and acted; the uppercase label now does what
`F` did, and the old behaviour is still the command `hint.insert` (`:hint.insert`, or "Jump and type" in the Go menu).

Keys stay visible where they are the point: in menus and tooltips, in dialogs, in `?` (the full reference, searchable),
in these docs, and in the status card for a state that owns its keys (a confirmation, a picker, VISUAL's selection).

## The labels

heed labels items in the order they appear on screen. With 26 items or fewer, each label is one letter, from the home
row outwards: `a`, `s`, `d`, `f` and so on. With more, every label is two letters, and you type both.

A label wins over a key: with ten rows labelled `a` to `j`, `j` jumps to the tenth row. A key no label uses, such as
`?` or `z`, is handed back to NORMAL, so `F` then `zp` pauses the pilot. A wrong second letter of a two-letter label
cancels hints. Nothing moves.

## What gets labelled

- **Sessions.** The labels go on every session in the sidebar and every pane of the open tab.
- **Other views.** The labels go on the list's rows: Browse, PRs, Autopilot, Repos, History, the ledger, the Mindmap, the call log, Goals and the rest.

![Hints on the PRs list](../images/shots/keyboard/hints-list.png)

## What an uppercase label does

An uppercase label (or the command `hint.insert`) jumps like a lowercase one, then acts on what it landed on:

| On | It does |
|---|---|
| A pane | Enters INSERT, with the keyboard in that pane |
| A row in Browse, PRs or Autopilot's Now | Opens the row in the reader |
| A worktree on the Worktrees tab | Opens the worktree's session, or imports it |
| A goal | Opens the goal |
| A session in the sidebar, or a row in History | Moves the cursor, as a lowercase label does |
