---
description: "A run's end-of-build summary: what got built, its PRs in merge order, who did what when, what the agents ran into, every question and who answered it, decisions and follow-ups; and a follow-up run in one key."
---

# The summary

:::{note}
New goals go through the [wizard](../first-goal.md), whose [Go](../go.md) step starts their run; this page is the
reference for the run machinery Go runs.
:::

When a run is done (every task merged, in merge order), heed writes its end-of-build summary from the run's record,
and asks the lead to write its part. The summary opens from the done goal's Lead page (**Open the summary**, `:goal.summary`), and is in
History's ledger; its decisions go into `GOAL.md`.

![The end-of-build summary: elapsed time, agent time, agents, plan versions and spend, the four merged PRs, who did what and when, the questions and what the agents ran into](../../images/shots/goals/swarm-summary.png)

## What is in it

| Part | From |
|---|---|
| The outcome | The lead's words; until it writes them, heed's: tasks merged, PRs opened, how many stacked |
| Elapsed, agent time, agents, plan versions, spent | The run's record: from its first worker to its end, every worker's time and cost |
| The PRs | Each task's PR in merge order, its state, and what it stacked on |
| Who did what, when | A lane per task: its workers at work, its waits for an answer, its stuck stretches; the lead's acts |
| What they ran into | Stuck episodes (and how they ended), waits of five minutes or more for your answer, PRs heed could not move |
| Questions | Every question, who asked it, who answered it (you, the controller, a peer, the lead) and how long it took |
| Decisions | The lead's, then every answer you or the controller gave |
| Follow-ups | The lead's, then every question left unanswered |

## The lead's part

When the run goes done, heed tells the lead (as its next message, once it is between turns) that the summary is due:

```sh
heed goal summary --outcome "Anchors survive page moves: ids come from heading text." \
  --decision "A missing anchor warns; it does not fail the check" \
  --follow-up "Pages moved twice: follow redirect chains"
```

`--decision` and `--follow-up` repeat. The newest summary counts; writing it again rewrites it everywhere. Only the
lead writes it. `:swarm.summary` assembles it again and asks the lead again.

## Where it goes

- **The goal's run**: `W` on a done run shows the summary first, and under it the agents as they were while it
  ran: each worker, the one under the cursor with its progress notes and activity (`j` `k` move between them, `s`
  goes to a worker), and what changed since you last looked.
- **History's ledger**: one entry per run, titled `Swarm: <goal>`, with its PRs, agent time, spend, decisions and
  follow-ups (`L` in History).
- **`GOAL.md`**: the lead's decisions are recorded under Decisions, as records (they apply at once and can be undone,
  like any decision an agent records).

## A follow-up run

`F` on the summary (`:swarm.followup`) opens the run form on the same goal with the last run's repos, lead, workers,
limits and stuck settings, and its follow-ups in the statement; ⌘↩ starts it. Its lead's first prompt says what the
last run ended with and the follow-ups it left. The new run is the goal's next run; the old one stays readable
with its plan, steering and summary.

## Repeat rules

"Same answer for similar questions" (`A` in Needs you) makes a repeat rule the controller answers with in every run
on the goal. The Plan page lists the goal's rules; `:swarm.rule.delete <n>` (or a right click on one) deletes it, as a
steering row: the controller stops answering with it.
