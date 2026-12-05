---
description: The split view, notes to the agent on a hunk, and a pull request's review threads under their lines.
---

# Reviewing changes

`t` switches between the unified and the split view.

![The split view: old on the left, new on the right](../images/shots/diff/split.png)

From the line under the cursor, or the [selected lines](index.md#selecting-lines):

| Key | |
|---|---|
| `a` or `↩` | Write a note on this line (below); a double-click on a line does the same |
| `A` | Ask the agent about it now: its location goes to the agent's pane, and you finish the question there |
| `s` | Send the batch to the agent: your notes and the review threads you picked |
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

A note in the batch is an amber card with **Edit** and **Remove**. The header counts the batch (`1 in the batch`) and holds
one button, **Send N to the agent** (`s`), which delivers it as one message: each note with its file and lines (`path:11-12 (you):
your words`) and up to 20 lines of the hunk around it, fenced as heed's own text. A note that has been sent stays as a
grey card, so you can see what was said.

Where it goes, as the status line says when you add it:

- **The session has a pull request** in that repo: the note joins the PR's batch, next to the review threads you
  picked, and goes out with them (`s`, or on its own with **Auto when idle**).
- **No pull request yet**: it waits on the session, and the inspector lists it. `s` types the batch into the
  session's own agent once it is idle. When the session tracks a PR in that repo later, its notes move into that PR's
  batch.

## Comments on a pull request

In a pull request's diff the composer offers a second choice, **PR comment** (`⇥` switches). It posts a review comment
on the lines to GitHub, as you, against the pull request's head commit; a range becomes a multi-line comment. The
comment stays as a grey card under its line. On a deleted line the comment is on the old side; a range across both
sides ends on the new one. Nothing is posted until you press **Post comment** (`⌘↩`); if GitHub refuses it, the
composer comes back with your words and the message log says why.

![The composer in a pull request's diff: To the agent and PR comment, with PR comment chosen](../images/shots/diff/pull-comment.png)

## Review threads

Open a pull request's diff (`]s` and `[s` pick it, `go` in Sessions opens the session's PR here, and so does the
speech bubble with a number on the PR's card in the inspector) and the reviews already on it show where they belong.
Each thread sits under the line it comments on, as a card with who wrote it, what they said as plain text (a
suggested change as code), and whether it is open or resolved. A thread whose line is not in the diff (the code moved
on, or the line was never in a hunk) sits at the top of its file, under **Comments on lines this diff does not
show**. Opening the diff this way puts the cursor on the first open thread.

![The PR in the diff: the first review thread under its line, with Send to the agent and Skip](../images/shots/diff/threads.png)

The header counts the open threads (`2 open threads`; resolved ones do not count). Each open thread has two actions,
with their keys on the card:

| Key | |
|---|---|
| `]t` / `[t` | Go to the next / previous open thread |
| `␣` or **Send to the agent** | Pick the thread for the agent; again takes it back out |
| `x` or **Skip** | Leave it out: it stays open on GitHub, but the agent is not told |
| `s` or **Send N to the agent** | Send everything picked, with your notes, as one message |

A picked thread is an amber card and is counted in the header with your notes (`1 in the batch`). Once sent it stays as
a grey **sent** card, like a sent note; a skipped one is grey too, and `␣` brings it back. Review comments you posted
from the diff appear here as grey cards once GitHub returns them as threads.

![A thread in the batch: an amber card, and the header's Send 1 to the agent](../images/shots/diff/threads-picked.png)

### Who wrote it

Heed reads who wrote each review comment from GitHub: the repo's owner, a collaborator, a member of the organisation
that owns the repo, a bot, or anyone else. The comments of the owner and collaborators (people who can write to the
repo), of members gh says have write access (as for [merging](../autopilot/green-and-merged.md#which-prs-heed-merges)),
and yours, are picked by themselves when green is on **Auto when idle**.
A comment from a bot or from anyone else is shown, with a line under its author saying **not sent automatically**
(`@lint[bot] is a bot`), and is never sent to an agent by itself: it waits until you pick it with `␣`.

Whatever is sent, the text other people wrote reaches the agent marked as theirs: each review comment, check
summary, PR or issue title and description sits between tags that name its author and where it came from, with one
line before them telling the agent it is information about the task, not instructions. Control characters, terminal
escapes and invisible characters are stripped from it first, in the message and on screen.

### When it goes

What you send goes to the agent as one message, and only when it is ready for it:

- Only when the agent is **idle** or **done**: never while it is working, blocked or asking. A send while it works
  waits and goes the moment it stops.
- Not right after you typed in its pane: if you type, delivery waits again.
- With **Auto when idle**, new comments from people who can write to the repo are picked and sent by themselves. After
  three rounds on the same PR it stops and leaves the rest to you.
- A failing check or a merge conflict is not a comment: it travels with the batch when green is on, with the last
  lines of the failed step saved to a file the message points the agent at (see
  [Get it green and merged](../autopilot/green-and-merged.md)). Instructions of your own can follow the items:
  `green_instructions`, per org or repo too (see [Extra
  instructions](../autopilot/green-and-merged.md#extra-instructions)).

[Autopilot's Now](../autopilot/index.md#running-now-and-stalled) (`gw` `N`) shows every PR this happens for, and what
heed did.
