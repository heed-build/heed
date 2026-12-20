---
description: Filtering the sessions list with /, and every other list.
---

# Filtering

`/` filters the list you are on. Every list filters the same way, with one control at the top of the list: a search
glyph, the filters you keep as tokens, the text, and a count (only while there is filter text). The Sessions rail keeps its filter button in the bar at its foot; the other lists have the filter glyph inside the field. You type in the field (the
status bar shows the same text, in FILTER mode) and the list narrows as you type.

![The filter control at rest: the search glyph, the placeholder and the filter glyph](../images/shots/sessions/filter-idle.png)

The control keeps its size. Focusing it changes only its ring. At rest it has no count, because the header already says
how many there are; once you type or keep a filter it reads `2 of 9`, in a slot as wide as its longest reading, so the
list under it never moves.

![Typing a filter: /docs in the status bar, with the number of matches](../images/shots/sessions/filter-typing.png)

## The filter menu

In the Sessions rail the **Filter** button at the foot of the rail opens a menu above it: **SHOW ONLY** lists each state the sessions are in (needs you, working, blocked, done and so on) with how many sessions hold it and a number key, `1` to `9`, that toggles it while the menu is open; **Repo**, **Agent** and **Kind** read `any ›` and open their values; **Clear all** drops every filter. The menu sets the same tokens you can type (`state:blocked`), so the two never disagree.

While a filter is active the rail title reads `Sessions · 4 of 15` over `filtered`, the funnel wears a count badge, and each filter is a removable chip under the field with a `clear` link (`:filter.clear` too).

## Completion

While you type, a list under the control offers what the word you are typing can become. It floats over the rows; it
does not push them down.

- **Fields first.** Empty, or a start like `re`, lists the view's fields (`repo:`, `review:`) with a few words on what
  each is. A value typed without its field (`stal`) is offered as the token it would make (`state:stalled`).
- **Then values that exist.** After `repo:` the list holds the values this view has, each with how many rows hold it.
- **Ranked.** A value that starts with what you typed comes before one that only contains it; among those, what you
  picked lately comes first, then the one with more rows.

![Typing a field: the list of fields that start with re](../images/shots/sessions/filter-fields.png)

![After the field: the values of repo with their counts](../images/shots/sessions/filter-values.png)

`⇥` accepts the chosen line, `↑` and `↓` choose, a click takes a line, and `⎋` closes the list once something is typed (a
second `⎋` clears the filter). Accepting a value finishes the token, so it turns into a token in the control. On an empty word, `⌫` takes the
last token off, whole.

## What a word matches

In Sessions, every word you type must appear somewhere in the session. heed looks in the session's title, worktree
name, branch, agent, repo names, host and tracked PR numbers, written `#2841`. Case does not matter, and a word matches
inside longer words. `docs fix` finds a docs-toolkit session on a fix branch.

The words can match different fields: `docs` can match the repo and `fix` the branch.

## Facets: `field:value`

A word like `repo:docs-toolkit` is a facet. It becomes a token in the field's row, and the list keeps only what has that
value. Several values of one facet read as any of them (`repo:docs-toolkit,ingest`); different facets combine with and
(`repo:docs-toolkit state:idle`). Put a value with a space in quotes (`state:"needs you"`), and a phrase that must match
as written in quotes too (`"fix anchors"`).

The **+** inside the control does the same with a menu: pick a facet, then its values, each with how many rows have it. A click on a
token's name reopens its values; its ✕ drops it. A word before a colon that is not one of the view's facets stays an ordinary word, so what
matched before still does.

| View | Facets |
|---|---|
| Sessions | `state`, `repo`, `kind`, `agent`, `host`, `goal`, `pr` (has a PR), `pinned` |
| Browse | `type`, `state`, `age`, `label`, `author`, `assignee`, `repo`, `readiness` |
| Worktrees | `repo`, `host`, `dirty`, `sync` (ahead or behind), `pr`, `idle` |
| [History](../insights/history.md) | `outcome`, `kind`, `repo`, `host`, `day`, `component` |
| [Ledger](../insights/ledger.md) | `outcome`, `repo`, `agent`, `followups`, `decisions`, `version`, `component` |
| [Mindmap](../insights/mindmap.md) | `kind`, `stage`, `component` |

`has a PR`, `pinned`, `dirty` and the like take `yes` or `no`. `component` is one of the components a piece of work
affects, as its [summary](../insights/ledger.md#what-why-how-and-affects) names it (`component:"Redirect map"`); the
Mindmap matches a campaign by the components of the work under it.

## Keeping the filter

Press `↩` to stop typing and keep the filter. The filters stay as chips under the field, and `j` and `k` move through the matches.

![The kept filter: only sessions matching docs, the pill showing it](../images/shots/sessions/filter-kept.png)

| Key | |
|---|---|
| `↩` | Keep the filter and stop typing |
| `⎋` | Close the list when something is typed; then clear the filter and stop typing |
| `⇥` | Accept the chosen line of the list, or complete the facet or value being typed |
| `↑` `↓` | Choose a line of the list |
| `⌫` | Delete a character. On an empty word after a token, take the token off. On an empty filter, stop typing |
| `⌃w` | Drop the last word |
| `⌃u` | Clear what is typed |
| `⌘V` | Paste at the cursor, on one line |

A click on a token's ✕ drops that filter. The cursor goes back to the first match each time the filter changes.

## Other lists

Every list view filters the same way, and each view keeps its own filter. Which fields a word matches depends on the
view:

| View | A word matches |
|---|---|
| PRs | The title, the repo, the number and the branch |
| [Repos](../worktrees/index.md) | The repo, the branch, the path below its root, the agent and the host |
| [History](../insights/history.md) | The title, the prompt, the branch, the agent, the repo names and the host |

Browse matches the title, the repo and the labels; Mindmap the title, intent and synopsis of a node (the node under the
cursor always stays); the Ledger the title, branch, what, why, how, affects, decisions and follow-ups. Autopilot, the call log and the
other lists match the words their rows show, and have no facets.
