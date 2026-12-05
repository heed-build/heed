---
description: What each piece of work did, why, how and which components it affects, written by a cheap model and kept after its worktree is gone.
---

# Ledger

`L` in Insights (or `:ledger`, `history.ledger`) shows the ledger: one entry per session or chat, newest first. Each entry says what the work did, why, how and which components it affects, and the entry stays after the worktree is removed. `L` again goes back to
History.

The list is the [filter every list shares](../sessions/filtering.md) (facets `outcome`, `repo`, `agent`, `followups`,
`decisions`, `version`, `component`) over entries grouped by week, each in three lines. The right side is a stack: the entry's island (the summary: what, why, affects, how, with its `‹ v2 of 2 ›` version stepper), an island that scrolls with the decisions, follow-ups, versions, numbers and files, and the actions dock with **Write again**, **Edit**, **Reopen** (locked once the session is gone from History) and **List**. The count (`5 entries`) sits in the filter row.

![The ledger: the filter bar and week groups on the left, the selected entry as a column of cards on the right](../images/shots/history/ledger.png)

![The ledger's list: entries newest first under week headers, each in three lines: title and day; repo, agent, PR, outcome and how long; the start of its summary](../images/shots/history/ledger-list.png)

## What an entry holds

| Part | From |
|---|---|
| What, why, how, affects, decisions, follow-ups | A cheap model, through heed's [model calls](../agents/model-calls.md), in one call |
| Diff and files | git, in the worktree, or its branch, or the work [saved when it was removed](../worktrees/removing.md#saved-first) |
| Lifetime, PRs, outcome | The session |
| Agent time | The states the agent's hooks reported (`≈` when some were read from the screen) |
| Model, tokens, cost | What the agent reported for the session |

## What, why, how and affects

One structured call writes four fields, each from its own inputs:

| Field | Is | Read from |
|---|---|---|
| **what** | The result, one sentence. The session's title is a short form of it. | The PR's title and description, the outcome, the commits |
| **why** | The reason, one sentence | The session's prompt, the issues it links, its goal and the goal's criteria, the review discussion (other people's text stays fenced as data) |
| **how** | The approach, a short paragraph | The diff, the commits and the decisions |
| **affects** | The components the work touched, at most six | The changed files, grouped by heed into candidates (a project, a package or a folder, with its tests); the model names each the way the repo names it |

Affects is built in two steps so that the same part of a repo gets the same name every time: heed groups the changed
files into candidates without a model, then the model names them, and is given the names the repo's earlier entries
used and asked to reuse one when it is the same thing. That is what makes `component:` a useful filter in History, the
Ledger and the Mindmap, and what makes "what did we decide about the preview bundler" a search.

The Mindmap's synopses, the campaign naming and the memory a new session starts with read **what** and **why**; **how**
stays in the entry. The inspector's Summary and the ledger are fed from this one result, with no second call. An entry
written before this keeps its old summary, shown until the work is next written up.

The model also reads the work's commits and diff against its base branch, its PR (description, reviews, review
threads), heed's timeline of the session, and the agent's last message.
heed adds your `summary_instructions` (Settings › Autopilot › Instructions, or per org and repo) to its prompt. Summaries and the ledger stay in `heed.sqlite` on this Mac.

A field can have an instruction of its own, added to heed's for it (and after `summary_instructions`, which applies to
all of them):

```toml
[summary.prompts]
what = "Lead with the user-visible change."
why = "Name the issue or goal when there is one."
how = "Mention the tests added."
affects = "Use the package names, not folder names."
```

![An abandoned spike's entry: its summary, one follow-up, its facts with the agent time marked as an estimate, its files, and the keys](../images/shots/history/ledger-detail.png)

## Versions

The ledger keeps the latest entry, and every version of its summary besides. An entry that has been written more than
once shows a **version 3 of 3** stepper in its Summary card, and **N versions** as chips under its decisions, each with why
it was written (when the PR opened, on demand, idle, renamed, edited by you); hover a chip for how long ago:

![An entry's versions: three, the second shown, and what it changed from the first](../images/shots/history/ledger-versions.png)

`<` shows the version before the one shown and `>` the one after (`ledger.version.older`, `ledger.version.newer`); the
stepper's arrows do the same, and a click on a chip shows it. The version's title, what, why, how, affects, decisions and follow-ups take the place of the entry's, and under the
list heed says what changed from the version before it: the title (`Title: old → new`), which of what, why, how and
affects changed (`Changed: what and affects`), each component added (`+ Affects:`) or removed (`−`), that an older entry's
summary was rewritten, and each decision and follow-up added (`+`) or removed (`−`). The facts below, the diff, the files and the outcome, stay
the entry's own, as they are now.

A version is written with the entry, in the same step, when:

- the entry has a summary and its last attempt did not fail (a failed attempt keeps the summary before it and writes
  nothing), and
- the title, the what, why, how or affects (or an older entry's summary), the decisions or the follow-ups differ from
  the latest version's. The same components in another order are the same version.

So writing again with the same words adds nothing, and neither does the outcome or the diff moving on. A rename that
shows the next time the entry is written is a version of its own (*renamed*), and so is your edit (*edited*). All the
versions of a session are kept, and they stay as long as its ledger entry does, which heed never deletes. The first time
this build opens an older `heed.sqlite`, it starts every entry's history with the summary it holds.

## When a new version is written

A trigger (below) does not always write. heed first looks, without a model, for something concrete that happened since
the last version: new commits, a PR opened, merged or closed, a review verdict, checks that flipped to passing or
failing, a question you answered, or the idle timer. If nothing did, nothing is written and no model is called.

If something did, heed asks the decider (`[decisions]`, see [inference](../configuration/inference.md)) one yes/no question, with the previous summary and what
happened since: *has the what, why or affects of this work changed, as opposed to only how or progress?* A yes writes a
version; a no only refreshes the entry's quiet stamp, so the same events do not ask again. The decisions are logged with
the session as their subject, like the others. With decisions off, or the decider unavailable, the trigger itself is
enough, as it was before. Writing on demand (`S`) never asks, and neither does the first summary of a session.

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
| `/` | Search titles, what, why, how, affects, decisions and follow-ups |

An edited summary says so, and stays until you write it again. Editing a structured entry changes its **what**.

## Decisions as cards

The same call that writes a summary also returns each decision worth remembering as a card: the decision, why it was taken, the option that lost, a short quote copied word for word from the session record, when it holds from (and until, once something replaces it) and the components it touches. heed runs this call itself, with no tools, from the session record only. An agent can read cards and has no way to write one.

A quote that is not in the record drops the card. Where the quote came from sets its trust: you, an agent's conclusion, or text other people wrote (a PR body, an issue, a comment). Other people's text can add support to a card that is there and never creates one. A card seen once says "once"; one backed by a merged PR or by something you said says "settled". A new decision replaces an older one only when its trust is equal or higher, and the older card stays, marked replaced. The start brief carries only settled cards and the ones you said; the rest turn up in search, labelled.

Every card carries an origin, `private` or `public`, from the repos it came from. It takes the most restrictive of its sources, and replacing or merging never lowers it.

**Components** are worked out, not typed in. They start from the names in Affects, join the folders and packages that change together in merged PRs, and keep an alias list, so renaming or merging a component on its page never splits its history. A component is shown once 3 sessions or 2 merged PRs back it.

**Loose ends** are the ledger's follow-ups, review threads left open and the "later" you wrote. Each has a state (open, tackled, dropped) and an age. A later session closes one when it names a PR the loose end is about, or covers most of its words in a component it touches. The Never tackled list shows the open ones oldest first, with the sessions and merged PRs in their components since.

### How cards get in

- **With each summary.** The decisions already on record for the components the work touches go into the call that writes the summary (as "Known decisions"), so a card can say which one it replaces. The call's answer is remembered when the version is written. When the gate says nothing changed, no version is written and nothing is asked or remembered. Known decisions are never evidence: a quote found only there is dropped.
- **From GitHub.** PR and issue text reaches the search index as it changes. A merged PR settles the cards of the session behind it and adds to the components its files imply. A review thread left open becomes a loose end, and one that was resolved closes it.
- **The timeline** reaches the index about a minute after it happens.
- **Old entries.** After launch, with model calls on, heed gives entries written before cards existed their cards: at most 3 calls every 5 minutes, at most 30 a launch, newest first, from the entry's own words (the session record is mostly gone, so these cards carry agent trust at most). The first refusal, such as a daily cap, stops it until the next launch. A repo whose visibility GitHub has not answered stays private.
- Persona and helper talks are not stored anywhere yet, so they are not indexed.

## The agent's own summary

This is off by default. With `summary_sign_off` on, heed asks the agent at launch to end its final message with one line that starts with `heed-summary:`. When the session's last message has that line, it becomes the summary, marked "the agent's own sign-off". It becomes the **what**; the model writes the rest (why, how, affects, and the decisions and follow-ups when included). With nothing of the summary included, heed calls no model at all. The sign-off works with model calls off too.

```toml
[pilot]
summary_sign_off = true        # or under [orgs.<name>] and [repos."org/name"]
```

claude gets the request as `--append-system-prompt`, codex as `developer_instructions` (`-c`). heed does not ask other agents.
Settings › Autopilot › Instructions has the switch, and Orgs & repos › Instructions the per-org and per-repo ones.

