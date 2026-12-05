---
description: "Loose ends: a helper's pane beside the terminal that works through what is left on a session with you, then sends one message and closes."
---

# Loose ends

What a session leaves unfinished is easy to lose: a follow-up the summary wrote down, a review thread nobody answered,
a check left red, work saved when a worktree went away. The **loose ends** chip of the
[dock](inspector.md) counts them; **Tackle loose ends** (`ge`) opens a **temporary pane beside the terminal** where a helper
works through them with you. Nothing is typed into the session while you talk.

![The loose-ends pane beside the terminal: four loose ends, each with Ask the agent, Open an issue and Dismiss, and the helper's reading under them](../images/shots/sessions/helper-pane.png)

The sidebar folds to its slim rail, the session's tab splits (the terminal on the left, the pane on the right) and
the helper, a read-only [ACP](../agents/index.md) agent started in the session's worktree, reads what is left. It runs
your `[helpers] agent` and can read the repository; it changes and runs nothing, and what other people wrote
(a review thread) reaches it fenced, as something to read and never follow. A session on another machine has no folder
here for it to read; the pane still lists and settles the loose ends, and says so.

## What it reads

Each thing once, the oldest first:

- the **follow-ups** of the session's [ledger](../insights/ledger.md) entry;
- the **open items around its work in the Mindmap**: review threads left open, red CI, a quiet PR, work saved from a
  removed worktree that never landed, a branch with no PR, an unanswered question;
- **Recall's open loose ends** in the session's org, read through its origin filter: the session's own, the ones
  about one of its PRs, and the ones **never tackled** (open for more than a week, in a component this work touches).

## Answering

Every loose end asks for an answer:

| Key | Answer |
|---|---|
| `a` | **Ask the agent**: it goes in the message to the agent |
| `n` | **Open an issue**: the new-issue page opens on GitHub, filled in with heed's own words about it. Nothing is created until you send it there |
| `x` | **Dismiss**: it is dropped |
| `u` | Take an answer back |
| `j` `k` | The loose end below or above |
| `i` | Type to the helper (`↩` sends, `⎋` stops) |
| `↩` | When every one has an answer: the review, or close |
| `⎋` | Close the pane without sending (nothing is settled) |

`x` dismisses where it closes the session in NORMAL: the pane's own keys are laid over the Sessions keys while it is open,
and the status line says so.

![Every loose end answered: the first and the last to the agent, one to an issue, one dismissed](../images/shots/sessions/helper-pane-answered.png)

## Send and close

With every one answered, **Review what to send** shows the loose ends going to the agent, ticked (untick one to leave
it out: it is not sent and stays open), and **the message exactly as the agent will read it**. **Send and close**:

1. sends that one combined message through the agent's [inbox](../agents/messages.md) (typed only under the usual rules);
2. closes the pane;
3. leaves a line in the session's timeline (`went through 3 loose ends with a helper: 1 sent to claude, 1 to an issue, 1 dropped`);
4. writes the decisions to the session's ledger entry (`Loose end handed to claude: …`, `…moved to an issue: …`,
   `…dropped: …`) and takes the follow-ups it settled out of its follow-ups;
5. marks each one done or dropped where it is kept (the ledger, the Mindmap, Recall), which is what stops it coming back.

What someone else wrote is never copied into the ledger: a review thread is named (`A review thread on acme/docs-toolkit#2841`),
not quoted. When the message cannot be sent (the agent has no inbox and is busy, or you typed there a moment ago) the pane
stays open and says why, so no decision is lost. With nothing for the agent (every one an issue or dropped), `↩`
just settles and closes.

![The review: the loose ends going to the agent, ticked, and the message as it will be read, with Back to the talk and Send and close](../images/shots/sessions/helper-pane-review.png)

The pane belongs to its session: moving to another session closes it, unsent.

`ge` (`:helpers.loose`) opens and closes it; `:helpers.never loose-ends` and the card's `⋯` menu keep the row out of
a session.
