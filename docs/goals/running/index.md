---
navigation_title: Running a goal
description: "A goal worked by several agents at once: the Lead page is a chat with the goal's lead, the Board shows who does what, the Plan page holds the plan, and the rail beside them says how close it is."
---

# Running a goal

:::{note}
New goals go through the [wizard](../first-goal.md): its [Getting it done](../go.md) step starts the run. These pages
describe the goal once it runs: what you see, what you can change and what heed does on its own.
:::

A goal run is a burst of parallel work. A lead agent keeps the plan, the agents work its parts side by side, each in a
worktree of its own, and you steer by talking to the lead, not by running anything. A run is not something next to
Goals: it is the goal at work. It reuses the goal's `GOAL.md`, its items, evidence, reviewers and done rule, the GitHub
mirror and `heed goal`. A goal has at most one run going; when it ends the goal carries on as a normal goal, and a
follow-up is the next run on the same goal. Old runs stay readable.

## The three pages

A running goal has three pages, as buttons in its header (`L`, `B` and `S`, each again goes back to the Lead):

| Page | What it is |
|---|---|
| **Lead** (`L`) | A chat with the goal's lead: what it reports, what it asks, what you tell it. [The lead](lead.md) |
| **Board** (`B`) | Who does what: a lane per agent against a time ruler, the parts listed Working, Planned and Done. [Watching](watching.md#the-board) |
| **Plan** (`S`) | The plan itself: its items, its parts by phase, the lead's questions, the versions and the steering log. [The plan](plan.md) |

Beside every page sits the [rail](watching.md#the-rail): what is at work, the plan's progress, how close the goal is
and its pull requests, with the dock at its foot. The header says what state the goal is in (running, needs you,
stalled, failed, paused or done) and, in amber, how many things wait for you: a click goes to the first.

## What runs it

heed does the mechanical work and keeps all the state: the scheduler starts a part when what it waits for is merged or
has an open PR to stack on ([Running](running.md)), the PRs merge in an order, stacked ones moved on as their parents
merge ([Landing](landing.md)), a worker that looks stuck is nudged and then helped ([Watching](watching.md)), and every
question climbs a ladder until someone who may answer it does ([Steering](steering.md)). The lead adds judgement: it
briefs the agents, checks the longest chain, answers what is within its reach, proposes changes to the plan and writes
the summary ([The summary](summary.md)). If the lead stops, heed starts it again from the saved chat and the goal goes
on.

A part's agent normally runs as a helper in a worktree of its own, with no tab to look at: its activity, its files and
its PR are in the worker popover that opens from the rail ([Watching](watching.md#a-worker-at-a-glance)).

## Starting one

A run starts from the wizard's Getting it done step (`n` in Goals makes the goal; `:swarm.start` opens the wizard on the
goal under the cursor). Before it, the goal is only a plan: a goal that has none opens the wizard at Plan, from what
the session that made it handed over.

`:swarm.new` opens the form the run used to start from: a title, where it runs (this Mac or one of your
[hosts](running.md#on-a-host)), its repos, the team, how much say you want, the limits and how its PRs get merged. It is
kept for runs that start outside the wizard; Getting it done sets the same things with three sliders.

### Any repo

The form's repo chips are the repos heed knows where the run runs, but its field takes any repo: `owner/name` or its
GitHub URL (checked as you type, then looked up with a read-only `gh repo view`), or a path to a checkout on this Mac
(`~/src/name`), which joins Repos. A repo not where the run runs yet is cloned there with `gh repo clone` into the first
repo root (`[worktrees] repo_roots`) when the run starts.

`:swarm.stop` ends the goal's run: nothing more starts, its workers stop (their worktrees stay), and its plan and
steering stay readable.

## When it is not simply running

| State | What the Lead page says |
|---|---|
| Stalled | Nothing moved for an hour while work remains, or nothing left can move |
| Failed | The goal stopped, or its lead was lost, with the done-when unmet |
| Paused | Nothing new starts; parts at work finish |
| Done | Every done-when line is met; the summary is written |

[The lead](lead.md#when-it-is-not-simply-running) has each one's buttons; the dock at the rail's foot offers the same.
