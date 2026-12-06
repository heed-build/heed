---
description: "History: the sessions and chats that ended, by day, each with its story; filters, every event, and reopening."
---

# History

`H` (or `:history`, `history.list`) shows History: the sessions and chats that ended, grouped by day,
newest first. Each day's header says what the day came to (`2 merged · 1 abandoned · 2 questions answered`).

![History: the filter field with its sort chip, the work that ended by day with its story under each, and the selected one in full](../images/shots/history/history.png)

A row is a piece of work in three lines: an outcome glyph, its title and PR, its outcome in words and how long it was open; its repo and agent; and its story. The story is from heed's event log: started, PR opened, you answered, merged, worktree removed, each with its time. A chat that ended gets a quiet line of its own. So does anything that belongs to no session (a worktree made by hand). Events of a session that is still open stay in Sessions until the session ends.

| Outcome | |
|---|---|
| merged | Its PR merged |
| closed | You closed it, with a PR |
| abandoned | Closed without a PR |
| cleaned up | Cleanup removed its worktree |
| promoted | A [chat](../sessions/chats.md) that became work (`:promote`) |

The right side is a stack of three: an island for the work under the cursor (when it ended, its title, agent, PR and how long, the prompt), a second island that scrolls (fading where it is cut) and the actions dock at the foot with **Reopen**, **New from prompt**, **PR** (locked when the work has no PR; the tooltip says why) and **Every event**, each on its own key, shown on the buttons in HINT mode. The filter row starts flush with the top of the page; it shows a count (`3 of 8 ended`) only while there is filter text. The second island holds what happened as a timeline, and how long the agent worked (from the states its hooks reported; `about` when heed read some from the screen). It also holds the [ledger](ledger.md)'s summary when there is one, and the agent's resume command. Heed keeps the prompt, the agent's
session id, the story and the agent's last message; the transcript belongs to the agent.

![A piece of work in full: its prompt, what happened, the ledger's summary and the resume command](../images/shots/history/detail.png)

## Filters

The filter bar at the top is the [filter every list shares](../sessions/filtering.md): words, `field:value` tokens
(`outcome`, `kind`, `repo`, `host`, `day`), a **+** menu with counts, and `6 of 21 · last 30 days`. The narrowing
the keys below make shows as tokens in the same row, each with an ✕ to drop it. The **Work / Every event** switch at
the top right does what `e` does.

![The filter bar: the field, the filters kept as tokens and how many lines are left](../images/shots/history/filters.png)

![Merged work only: the token beside the field and the count](../images/shots/history/filtered.png)

The sort chip in the filter row (`Ended ↑`; a click takes the next column, the arrow turns it round) orders the lines **within each day**; the days stay newest
first. `s` takes the next column, a click picks one, and the column already picked turns round.

| Key | |
|---|---|
| `e` | Every event as its own line, or folded into its work again |
| `s` | Sort each day by the next column: ended, outcome, open for |
| `t` | Every outcome, then each one alone |
| `r` | Every repo, then each one |
| `w` | Everywhere, then this Mac, then each host |
| `K` | Every kind, then each one alone: sessions, worktrees, PRs, questions, chats |
| `c` | Show or hide removed worktrees |
| `{` `}` | The previous and next day |
| `/` | Filter: words match titles, prompts, branches and lines |

Each takes a name on the command line too: `:history.outcome merged`, `:history.sort outcome` (or `reverse`),
`:timeline.kind worktrees`, `:timeline.repo docs-toolkit`, `:timeline.where devbox`, `all` to go back.

## Every event

`e` unfolds every event of the last 30 days as its own line, on one vertical rule per day. This is what the timeline was (`:timeline` and `history.timeline` open History this way). `e` again folds them back into their work.

![Every event as its own line](../images/shots/history/every-event.png)

| Line | When |
|---|---|
| Session started, ended, parked, reopened | A session's life; ended says how (merged, closed, abandoned, cleaned up) |
| Worktree created, removed | A worktree appeared or went away, here or on a host |
| PR tracked, merged | A session started following a PR; the PR merged |
| You answered | You answered a question an agent asked |
| Chat started, closed | A [chat](../sessions/chats.md)'s life |

A solid ring is something that still exists. A **dashed ring** and a **struck-through name** mark a worktree that no
longer does. When heed [saved its work](../worktrees/removing.md#saved-first) before removing it, the line says so
("work saved") and the detail names the ref.

![Only worktrees: the removed ones struck through, one with its work saved](../images/shots/history/every-event-worktrees.png)

![A removed worktree's session in full: the work it saved, in its story](../images/shots/history/every-event-detail.png)

`R` (or `↩`) reopens the work under the cursor, or the session of the event under the cursor, as [Reopening](reopening.md) describes. `O` starts a new session from the work's prompt. Right-click a line for the same actions.
