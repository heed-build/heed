---
description: A short summary of each piece of work, written by a cheap model, kept after its worktree is gone.
---

# Ledger

`L` in Insights (or `:ledger`, `history.ledger`) shows the ledger: one entry per session or chat, newest first. Each entry has a short summary of what the work did and where it stands, and the entry stays after the worktree is removed. `L` again goes back to
History.

The list is the [filter every list shares](../sessions/filtering.md) (facets `outcome`, `repo`, `agent`, `followups`,
`decisions`, `version`) over entries grouped by week, each in three lines. The detail is a column of cards: the summary
with its version stepper, decisions, follow-ups, the versions, then the facts and files.

![The ledger: the filter bar and week groups on the left, the selected entry as a column of cards on the right](../images/shots/history/ledger.png)

![The ledger's list: entries newest first under week headers, each in three lines: title and day; repo, agent, PR, outcome and how long; the start of its summary](../images/shots/history/ledger-list.png)

## What an entry holds

| Part | From |
|---|---|
| Summary, decisions, follow-ups | A cheap model, through heed's [model calls](../agents/model-calls.md) |
| Diff and files | git, in the worktree, or its branch, or the work [saved when it was removed](../worktrees/removing.md#saved-first) |
| Lifetime, PRs, outcome | The session |
| Agent time | The states the agent's hooks reported (`≈` when some were read from the screen) |
| Model, tokens, cost | What the agent reported for the session |

The model reads the work's commits and diff against its base branch, its PR (description, reviews, review
threads), heed's timeline of the session, and the agent's last message.
heed adds your `summary_instructions` (Settings › Autopilot › Instructions, or per org and repo) to its prompt. Summaries and the ledger stay in `heed.sqlite` on this Mac.

![An abandoned spike's entry: its summary, one follow-up, its facts with the agent time marked as an estimate, its files, and the keys](../images/shots/history/ledger-detail.png)

## Versions

The ledger keeps the latest entry, and every version of its summary besides. An entry that has been written more than
once shows a **version 3 of 3** stepper in its Summary card, and **N versions** as chips under its decisions, each with why
it was written (when the PR opened, on demand, idle, renamed, edited by you); hover a chip for how long ago:

![An entry's versions: three, the second shown, and what it changed from the first](../images/shots/history/ledger-versions.png)

`<` shows the version before the one shown and `>` the one after (`ledger.version.older`, `ledger.version.newer`); the
stepper's arrows do the same, and a click on a chip shows it. The version's title, summary, decisions and follow-ups take the place of the entry's, and under the
list heed says what changed from the version before it: the title (`Title: old → new`), that the summary was rewritten,
and each decision and follow-up added (`+`) or removed (`−`). The facts below, the diff, the files and the outcome, stay
the entry's own, as they are now.

A version is written with the entry, in the same step, when:

- the entry has a summary and its last attempt did not fail (a failed attempt keeps the summary before it and writes
  nothing), and
- the title, the summary, the decisions or the follow-ups differ from the latest version's.

So writing again with the same words adds nothing, and neither does the outcome or the diff moving on. A rename that
shows the next time the entry is written is a version of its own (*renamed*), and so is your edit (*edited*). All the
versions of a session are kept, and they stay as long as its ledger entry does, which heed never deletes. The first time
this build opens an older `heed.sqlite`, it starts every entry's history with the summary it holds.

## When it is written

```toml
[summary]
when = ["pr_opened", "pr_merged", "worktree_removed", "idle"]
idle_hours = 24
include = ["summary", "decisions", "follow_ups", "files"]
```

| `when` | |
|---|---|
| `pr_opened` | The session starts tracking a PR |
| `pr_merged` | One of its PRs merges |
| `worktree_removed` | Before heed removes its worktree: the removal waits for the summary, 30 seconds at most |
| `idle` | The session had no activity for `idle_hours`, and heed wrote no summary since |
| `chat_closed` | A chat closes (off by default) |

Settings › Insights › Ledger has the same switches. With model calls off (`[llm] enabled = false`) nothing is
written; the daily caps of `[llm]` apply.

| Key | |
|---|---|
| `S` | Write the summary again now (`ledger.summarize`) |
| `E` | Edit it: the command line opens with the summary typed (`ledger.edit`) |
| `R` | Reopen the session, when it is in History |
| `<` `>` | Show the version before or after the one shown |
| `/` | Search titles, summaries, decisions and follow-ups |

An edited summary says so, and stays until you write it again.

## The agent's own summary

This is off by default. With `summary_sign_off` on, heed asks the agent at launch to end its final message with one line that starts with `heed-summary:`. When the session's last message has that line, it becomes the summary, marked "the agent's own sign-off". The model then writes only what else the entry includes (decisions, follow-ups). With nothing else to write, heed calls no model at all. The sign-off works with model calls off too.

```toml
[pilot]
summary_sign_off = true        # or under [orgs.<name>] and [repos."org/name"]
```

claude gets the request as `--append-system-prompt`, codex as `developer_instructions` (`-c`). heed does not ask other agents.
Settings › Autopilot › Instructions has the switch, and Orgs & repos › Instructions the per-org and per-repo ones.

