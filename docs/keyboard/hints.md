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
| the keys of a view (`gs`, `gb`, `gG`, `gr`, `gi`) | Switch to that view. The first key narrows, the second runs |
| an uppercase label (`A` for `a`) | Jump and act: a pane enters INSERT, and some list rows open |
| a key that no label uses | Leave HINT and run that key, as in NORMAL |
| `⌫` | Take back the last key you typed |
| `⎋` | Cancel |

`f` and `F` do the same thing. Before, `f` showed labels and `F` jumped and acted; the uppercase label now does what
`F` did, and the old behaviour is still the command `hint.insert` (`:hint.insert`, or "Jump and type" in the Go menu).

Keys stay visible where they are the point: in menus and tooltips, in dialogs, in `?` (the full reference, searchable),
in these docs, and in the status card for a state that owns its keys (a confirmation, a picker, VISUAL's selection).

## The labels

heed labels items in the order they appear on screen. With 26 items or fewer, each label is one letter, from the home
row outwards: `a`, `s`, `d`, `f` and so on. With more, every label is two letters, and you type both.

The views' keys are multi-key labels too: the top bar shows `gs` Sessions, `gb` Browse, `gG` Goals, `gr` Recall and `gi`
Insights. Type the first key and HINT stays on: labels that do not start with what you typed dim, the ones that do show the
rest of their keys in full, and the status card reads `Hint · g …` with what can follow (`b Browse · G Goals · …`). The
second key runs the view. A key that continues no label is ignored, `⌫` takes the last key back, and `⎋` cancels. Typed
keys narrow only the labels, so there is no timeout to wait for.

Labels never start one another, so a typed prefix is always either a whole label or the start of one. To keep it so, row
labels skip any letter a view's key starts with (`g` here), and a view key that starts another is left out of HINT.

A label wins over a key: with ten rows labelled `a` to `j`, `j` jumps to the tenth row. A key no label uses, such as
`?` or `z`, is handed back to NORMAL, so `F` then `zp` pauses the pilot. A wrong second letter of a two-letter row label
is ignored, and `⎋` leaves. Nothing moves.

## What gets labelled

- **Sessions.** Every session is labelled with its own [id](../sessions/moving-around.md#session-ids), the two letters
  it wears on its row all the time, so the label never moves when the list reorders. The panes of the open tab get
  letters as usual, chosen so none of them starts an id. Type the first letter of an id and only the ids that letter
  starts stay lit; the second letter jumps, and a session in a folded group opens its group.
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

An uppercase label is typed in HINT, which `f` (or `F`) enters. In Browse `F` is Fix, so there `f` enters HINT, and
`:hint.insert` is the way to jump and act in one go: it enters HINT, and the label you pick (lowercase or not) jumps and
then does what the table says.
