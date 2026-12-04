---
description: The split view, and notes to the agent on a hunk.
---

# Reviewing changes

`t` switches between the unified and the split view.

![The split view: old on the left, new on the right](../images/shots/diff/split.png)

From the line under the cursor, or the [selected lines](index.md#selecting-lines):

| Key | |
|---|---|
| `a` or `↩` | Write a note on this line (below); a double-click on a line does the same |
| `A` | Ask the agent about it now: its location goes to the agent's pane, and you finish the question there |
| `s` | Send the notes in the batch to the agent |
| `e` | Open the file at that line in your editor |
| `y` | Copy `path:line` |

Changed words within a line are highlighted, so a one-character fix stands out in a long line. There is no bar of
actions under the diff: the keys above, the right-click menu and the **+** in the gutter do all of it.

## Notes on lines

Hover a line and a **+** appears in the gutter. Click it, or drag it over several lines (or select with `v` and `j` `k`,
then `a`), and a composer opens under the lines, naming them (`Lines 11 to 12 · RedirectFile.cs`). Everything you type
goes into it until you add the note or cancel:

![The composer under a range of lines: the range named, the typed note, and To the agent, Cancel, Add to batch and Send now](../images/shots/diff/range.png)

| Key or button | |
|---|---|
| `↩` or **Add to batch** | Keep the note as a card under its line, and count it in the header |
| `⌘↩` or **Send now** | Deliver it at once |
| `⇧↩` | New line |
| `⎋` or **Cancel** | Close the composer |

![A note added to the batch: a card under its line, and the header says 1 note with a button, Send 1 to the agent](../images/shots/diff/note-queued.png)

A note in the batch is an amber card with **Edit** and **Remove**. The header counts them and holds one button,
**Send N to the agent** (`s`), which delivers them as one message: each note with its file and lines (`path:11-12 (you):
your words`) and up to 20 lines of the hunk around it, fenced as heed's own text. A note that has been sent stays as a
grey card, so you can see what was said.

Where it goes, as the status line says when you add it:

- **The session has a pull request** in that repo: the note joins the PR's [review feedback](../github/review-feedback.md)
  as a queued item, next to the review threads and failing checks, and goes out with them (`s` in the PR overlay,
  or on its own with **Auto when idle**).
- **No pull request yet**: it waits on the session. `go` opens the PR overlay on a **your notes** tab, where `space`,
  `s` and `x` work the same, and the inspector lists them. `s` types them into the session's own agent once it is
  idle. When the session tracks a PR in that repo later, its notes move into that PR's feedback.

## Comments on a pull request

In a pull request's diff the composer offers a second choice, **PR comment** (`⇥` switches). It posts a review comment
on the lines to GitHub, as you, against the pull request's head commit; a range becomes a multi-line comment. The
comment stays as a grey card under its line. On a deleted line the comment is on the old side; a range across both
sides ends on the new one. Nothing is posted until you press **Post comment** (`⌘↩`); if GitHub refuses it, the
composer comes back with your words and the message log says why.

![The composer in a pull request's diff: To the agent and PR comment, with PR comment chosen](../images/shots/diff/pull-comment.png)
