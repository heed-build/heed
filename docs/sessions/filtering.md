---
description: Filtering the sessions list with /, and every other list.
---

# Filtering

`/` filters the list you are on. Every list filters the same way: a field at the top of the list, the filters you keep
as tokens beside it, a **+ Filter** menu and a count (`3 of 11`). You type in the field (the status bar shows the same
text, in FILTER mode) and the list narrows as you type.

![Typing a filter: /docs in the status bar, with the number of matches](../images/shots/sessions/filter-typing.png)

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

**+ Filter** does the same with a menu: pick a facet, then its values, each with how many rows have it. A click on a
token's name reopens its values; its ✕ drops it. `⇥` completes what you are typing: `re` to `repo:`, then `repo:do` to
a value from the list. A word before a colon that is not one of the view's facets stays an ordinary word, so what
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

Press `↩` to stop typing and keep the filter. The tokens stay beside the field, and `j` and `k` move through the matches.

![The kept filter: only sessions matching docs, the pill showing it](../images/shots/sessions/filter-kept.png)

| Key | |
|---|---|
| `↩` | Keep the filter and stop typing |
| `⎋` | Clear the filter and stop typing |
| `⇥` | Complete the facet or value being typed |
| `⌫` | Delete a character. On an empty filter, `⌫` stops typing |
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
