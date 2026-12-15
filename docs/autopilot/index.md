---
description: "Autopilot: what heed can do on its own, where it is on, what it is doing now, and what it did this week."
---

# Autopilot

Autopilot gets PRs green, merges them by your rules, answers permission asks with one key and tidies up afterwards.

![Autopilot: the PRs heed is working on, and what it did this week](../images/shots/landing/green.png)

Autopilot is a tab of each repo in Browse, next to **Issues & PRs** and **Worktrees**. `gw` opens it on the repo Browse is on, and
on the matrix of every repo when Browse is on All checkouts. There is no separate Autopilot view in the top bar. What heed is working
on, what it stopped on and what it did this week are queries in Browse's rail: **Autopilot** is pinned at its foot, with how many are running, done this week and stalled, each a click to its list.

| Where | Key | What it shows |
|---|---|---|
| **A repo's tab** | `gw` | a row per capability: its level, what it did here this week, and whether this repo overrides the default |
| **All checkouts** | `W` | the Where matrix: repos down, capabilities across, one glyph a cell, a Default row on top |
| **What heed can do** | `C` | a card per capability, with what it does and never does |
| **Running now** | `N` | the PRs heed is working on, the helper's run beside the PR |
| **Stalled** | `T` | the PRs heed stopped on, and why |
| **Done this week** | `D` | what heed did, by day |

The glyph is the level, not a gate: a **bolt** means heed does it on its own, a **pointer** means it waits for you to click. The buttons on a
PR (Make it green, Get it merged) always work, whatever the level.

![A repo's Autopilot tab, with Browse's tabs over it](../images/shots/autopilot/tabs.png)

`view.watch` and `:watch`, from when Autopilot was the Watch view, open the tab too. Settings › Autopilot stays the page for the defaults
(and links here); a repo's own levels are set on its tab.

## In this section

- [Get it green and merged](green-and-merged.md): the rules, the merge queue, runs, and stalled and paused PRs.
- [Setting up a repo](repo-setup.md): heed reads a repo's history and proposes its merge and green settings.
- [Approvals](approvals.md) (`gy`): one place to answer what every agent asks permission for.
- [Helpers](helpers.md): agents heed starts for one PR, in a split beside your session.

## A repo's tab

Each capability is a row: its icon and name, one sentence, what it did in this repo this week, and its levels, **Off**, **Ask** and **Auto**
(Merge, Copilot, Reviewers, Goals and Summaries have no ask-first, so no **Ask**). The chosen level is lifted; Auto carries the bolt, Ask and
Off the pointer. A click on a level sets it, and heed writes config.toml as Settings does (`[repos."acme/docs-website"] green = "auto"`).
A row that says **override** has a level of its own, different from the default; a row that says **inherited · off** follows the default.
Cleanup, Goals and Summaries are set once for every repo, so their rows say the same wherever you look.

On the right, **Running now** lists the PRs heed works on in this repo (with Stop while a helper is on one) and **Done here this week** the
last four things it did, with a link to the rest. `j` `k` move over the rows, `y` `a` `x` set the one under the cursor to Auto, Ask or Off,
`Y` turns it on in every repo, `↩` shows what it did here (Done, narrowed to the capability and the repo) and `S` opens its Settings page.

## What heed can do (`C`)

A tile for each thing heed does on its own once the capability is on. Each tile has its icon and name, one sentence, and one
line of state: where it is on (`on in 2 of 5 repos · 2 ask`, or for Summaries `on · 4 triggers`, from `[summary] when`) and
how often heed acted this week. Its key shows while you hold `F`. The picked capability is explained on the right.

![Can do: a card per capability, and the picked one's detail](../images/shots/autopilot/can-do.png)

| Card | What it does | Set where |
|---|---|---|
| **Green** | review comments and failing checks go to the PR's agent; heed checks again after each push | per repo: `green` (`off`, `ask`, `auto`), see [Get it green](green-and-merged.md#green) |
| **Merge** | merges green PRs, by GitHub's auto-merge or heed's own rules | per repo: `merge` (`off`, `auto`, `heed`), see [Get it merged](green-and-merged.md#get-it-merged) |
| **Copilot** | hands conflicts and review comments to GitHub's Copilot coding agent | per repo: `copilot_conflicts`, `copilot_comments` |
| **Reviewers** | asks the reviewers you name once a PR is ready | per repo: `reviewers` |
| **Cleanup** | removes worktrees idle for `idle_days` whose work is pushed | everywhere: `[cleanup] enabled`, see [Cleanup](../worktrees/cleanup.md) |
| **Goals** | puts new work on its goal, and asks when unsure | everywhere: `[goals] attach` |
| **Summaries** | writes the [ledger](../insights/ledger.md)'s summary of each piece of work when a PR opens or merges, before a worktree is removed, or after a day idle | everywhere: `[summary] when` (empty: off) |
| **Continue** | types `continue_prompt` into agents resumed mid-turn | everywhere: `[sessions] continue_prompt` (empty: off) |
| **Names** | names sessions from what they turn out to be about | everywhere: `[sessions] name_sessions` |

`h` `j` `k` `l` move between cards. The picked card's detail says what changes with the capability (**without** and **with**) and how
it works step by step. It also says what heed **never** does (the real limits: three rounds at most, never typing while you type, never
removing unpushed work) and which repos have the capability on. When heed has a number for it, the detail says where the capability would help: *docs-website:
you sent 7 items to its agents by hand this week*.

- `y` turns the capability on where it would help most: the repo that the nudge names, else the first repo where it is off. A global capability
  is simply turned on.
- `Y` turns the capability on everywhere. It sets the `[pilot]` default and removes every org and repo override that says otherwise.
- `x` turns a global capability off. `↩` shows what the capability did (Done, narrowed to it). `S` opens its Settings page.

The keys write config.toml as Settings does (`[repos."acme/docs-website"] green = "auto"`). A capability with no
ask-first (Merge, Copilot, Reviewers, Goals) says so instead of writing anything.

![The Cleanup card's detail](../images/shots/autopilot/can-do-cleanup.png)

## All checkouts

At All checkouts the tab is the **Where** matrix: every repo down the side, each capability across, and one glyph in each cell (bolt for
Auto, a bright pointer for Ask, a dim one for Off). The **Default for every repo** row on top sets what a repo inherits. A click on a cell
moves it to the next level (Off, Ask, Auto, round to Off); `h` `j` `k` `l` move the cursor, and `y` `a` `x` set the cell under it. A merge
that GitHub refuses to auto-merge shows as asking, with the reason on hover. `↩` opens the repo's tab, and `M` sets up merging there.
**What heed can do** stays below the matrix as the explainer, and *Show all* (`C`) opens it in full.

![Where: every repo against each capability, and the Default row on top](../images/shots/autopilot/where.png)

![The matrix's cells, from What heed can do's detail](../images/shots/autopilot/can-do-where.png)

## Running now and Stalled

Running now (`N`) and Stalled (`T`) are Browse queries over the PRs heed follows, shown by an `autopilot` chip (its ✕ goes back to Issues &
PRs). The list is on the left and the PR under the cursor on the right: the helper's run on it (its round, its latest steps, Stop), then
where the PR stands. With nothing picked, the right side shows what the capabilities that are not about one PR are doing.

On top, the **helpers at work**: a live tile per [helper](helpers.md), each in its own worktree beside your
sessions. A tile says what the helper is doing (*Getting #2841 green*) and shows its repo, agent and age. It also shows what the helper does now, its plan as pips,
the files it touched, its last tool calls, and what it asks you (`y` allows the request once the helper is open). `h` `l` move
between the tiles. `↩` opens the tile under the cursor in a split in the PRs' place, and `⎋` closes the split. `j` `k` go back
to the PRs.

![Now: the helpers at work above the PRs](../images/shots/autopilot/now-helpers.png)

![The three helper tiles: Getting #2841 green asking to run dotnet test, Reviewing #2845 for you, and Resolving #412's conflict](../images/shots/autopilot/now-helpers-tiles.png)

![A helper opened from its tile](../images/shots/autopilot/now-helper-open.png)

Under the tiles, the list shows what the pilot is doing, by card: **Green** (PRs being fixed, with the rounds used so far), **Merge**
(PRs with merging on, with what the next run of their queue does) and **Copilot** (PRs Copilot was asked about). **Stalled** is the other
query: heed stopped there and says why, with the key out (`zr` one more round). Merged and closed PRs move to Done.

![Now's list: 6 watched and 1 stalled, markgraph #418 stalled first with zr one more round, then the Green card with two PRs and the start of the Merge card](../images/shots/autopilot/now-list.png)

![Now: the PRs by card, the PR under the cursor, and what else is running](../images/shots/autopilot/now.png)

The PR under the cursor shows its green checklist, merge rules, items and timeline, described in
[Get it green and merged](green-and-merged.md).

The [pilot keys](green-and-merged.md#keys) work on the PR under the cursor. `↩` reads the PR, `A` asks Copilot about it, `R` runs its
merge queue and `gM` shows the queue.

## Done this week

Done this week (`D`) lists what heed did on its own, by day, newest first. Each day says how many things heed did, how many PRs it merged and how many items
an agent's push fixed. Each line is an outcome with its capability's icon, and its repo and PR on the right.

![Done: what heed did today and yesterday, one line each with its capability icon, and its repo and PR on the right](../images/shots/autopilot/done.png)

`t` narrows Done to one capability and `r` to one repo (the rail on the left counts each). `{` `}` move between days. `↩`
opens the line's PR, or its session.

![Done narrowed to Merge](../images/shots/autopilot/done-merge.png)

## Where the numbers come from

Autopilot counts only what heed records:

- **Green, Merge, Copilot, Reviewers**: the pilot's log, the same as Now's activity. What you did yourself (a send with
  `s` in the diff, a Copilot ask with `C`, `zv`) is marked *by you* there and is not counted as heed's. The Green nudge counts the sends you
  made by hand.
- **Goals**: heed's attach decisions that put something on a goal (Goals › Unassigned keeps them).
- **Summaries**: the ledger's versions, by when each was written. A rewrite with new words is a version; the same words
  again are not, and neither are your own edits and renames, which are not heed's work. Summaries is **on** with the
  number of triggers in `[summary] when`, and **off** when it is empty. `x` turns it off (`when = []`) and `y` turns it
  on again with the triggers you had, or the default four.
- **Continue**: the line heed adds to a session's timeline when it types `continue_prompt`.
- **Names**: the renames on sessions heed still names (not those you titled yourself).
- **Cleanup**: heed keeps no record of a sweep apart from removing by hand, so the card shows what the next run would
  remove instead of a count.

A week is the last seven days. The pilot's log keeps at least the last 14 days.

**Next:** [Goals](../goals/index.md).
