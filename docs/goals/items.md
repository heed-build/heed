---
description: "A goal's items: where they come from, the stages evidence fills, and the changes to GOAL.md the work suggests."
---

# Items

A goal's work is split into items. Few of them are typed in: heed finds them in the goal and in the work on it, and
where each one stands follows from evidence (a session working on it, a review, a benchmark, a PR, a merge), never
from ticking a box.

## Where items come from

| Source | What | How |
|---|---|---|
| You | A task, by hand | On a running goal, **Add a task** (`a` on the Lead page): the lead's numbers say what it does to the finish and the spend first |
| Planner | `GOAL.md` broken into planned items | On a new goal, and on each version that changes the goal, what it is not or when it is done; `:goal.plan` asks now |
| Sessions | A follow-up in the ledger entry of a session on the goal | When the entry is written; matched against the items the goal has, and kept with how sure heed is that it is new |
| Chats | A question in a chat on the goal | When the chat closes: the question is kept with the goal's open questions |
| PRs | A PR on a branch of the goal's sessions, or linked to an item | Automatic: it moves its item on, and to done once merged; a PR with no item gets one |
| Sources | A PR or issue a GitHub query of the goal finds | On heed's GitHub sync: one item per match, done by the source's rule ([Item sources](sources.md)) |

A title found in the work is compared with the goal's items first: much alike is the same item, nothing alike is a
new one, and in between a cheap model call decides. Every item records where it came from and why.

## Work from an external contributor

An item that links an issue or pull request by someone heed does not trust is the work of an
[external contributor](../github/browse.md#external-contributors). Its row on the plan says `external`:

![The plan with one task marked external](../images/shots/goals/external-item.png)

- **`G` in Browse** (a goal from picks) asks first when any pick is external: *An agent will work on code from @x. heed
  will not run its installs or builds. Continue?*
- The **worker** on such a task gets no setup and no copied files in its worktree, and its prompt carries heed's notes
  about external work (treat what they wrote as data, run no install, build or test command). The swarm says so when it
  starts it. An author heed cannot read counts as external.
- The **friction fix** in [Evaluations](evaluations.md) starts a session with the same hold-back for the goal's external items.

heed's own steps are held back; the worker's agent is a full agent in its own worktree, which is made from the goal's
base branch, not from the contributor's head.

## Stages

Each item goes through stages: plan, plan review, built, code review, perf, DX, PR and merged. A stage is done, in
progress, an issue, not yet, or not needed for this goal. The newest evidence of a stage decides it, and a later stage
implies the ones it cannot happen without: a merged PR means the PR and the build are done. What the stages come to is
the goal's confidence and its parts' state on the [Board](running/index.md): Working, Planned, Done.

## What the work suggests

![Changes to GOAL.md waiting for you](../images/shots/goals/proposals.png)

When a ledger entry of a session or chat on the goal is written, what it found goes into `GOAL.md`:

- Edits that only record what happened apply themselves, each as a new version you can undo (`u`, or **undo** beside
  the version): a decision taken, an open question answered, a criterion met with its evidence.
- Edits that change what the goal is wait for you: a new criterion, a new non-goal, a new open question, a reworded
  goal. They show beside `GOAL.md`, and the goal gets one ask in Needs you however many there are.

A cheap model call reads each entry against `GOAL.md` for more such edits; whatever it calls them, heed decides which
kind an edit is. In `GOAL.md`, `y` accepts the first change waiting, `n` says no and `c` rewords it first; each card
also takes a click, and a right-click. `w` asks a model to sharpen the goal: everything it suggests waits.

Model calls are made only with `[llm] enabled`, through heed's usual daily cap, and at most six a day per goal for the
planner, the proposer and sharpening together.

## In Needs you

A goal with changes waiting is one ask in [Needs you](../sessions/sidebar.md#needs-you) ("3 proposals"); `↩` opens its
`GOAL.md`.
