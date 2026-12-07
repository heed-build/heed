---
description: "A run that runs: parts start when what they wait for has landed or has a PR to stack on, each in a worktree of its own, and stop at the run's limits."
---

# Running

:::{note}
New goals go through the [wizard](../first-goal.md), whose [Getting it done](../go.md) step starts their run. This page
is how the run works once it has started.
:::

Once the plan is approved, heed starts workers on the parts that are ready, up to the run's limit on agents at once.
Each worker is the part's agent, in a worktree of its own on the part's branch, with heed's hooks: its state, its usage
and its end are heed's to see. Workers commit, push and open their pull request; heed never merges for them.

A worker runs as a helper by default: an agent over ACP with no tab of its own, whose activity is on the
[worker popover](watching.md#a-worker-at-a-glance) and in the helpers' list under Now. A worker that has a terminal tab
(a run started the old way, a handover) opens from the same popover's **Open the session**.

## When a part starts

A part is **ready** when everything it waits for (its `after`) is merged or done, or when exactly one of them still has
its pull request open. Then it starts:

| What it waits for | Where it starts | Its PR goes against |
|---|---|---|
| Nothing, or all of it merged or done | The repo's default branch | The default branch |
| One part whose PR is open (the rest merged) | That part's branch: it **stacks** on it | That part's branch |
| A part with no PR yet | It waits | |
| Two parts with open PRs | It waits until one merges: a branch stacks on one parent | |
| A part whose PR was closed unmerged | It waits for you | |

A part stacks as soon as its blocker's PR is open, failing checks or not. Its worker's first prompt names the base
twice: where its branch was made from, and that `gh pr create --base` takes that branch, not the default branch. Once
its parent merges, a stacked PR moves to where the parent merged and is rebased there ([Landing](landing.md)).

Ready parts start in plan order while the run is under its limits:

- **Agents at once**: a cap, not a limit. A part waits for a free slot (`3 of 3 agents at work`).
- **Hours** (counted from the first worker) and **dollars** (what its workers cost, reported or estimated): reaching one
  pauses the run and asks you.
- **Rate limits**: a part whose agent is rate limited waits until the limit lifts (`claude is rate limited until
  14:00`); the others go on.

## Where each part stands

| State | |
|---|---|
| `waiting` | What it comes after has no PR yet |
| `ready` | It could start; the reason says what holds it (a slot, a rate limit, a pause) |
| `working` | Its worker is at it: its agent, `asking` or `blocked` when it is, its time against its estimate, `stacked on 1.1` when it stacks |
| `paused` | You paused it |
| `stalled` | Its worker ended without a PR, or its PR closed unmerged: it waits for you (resume it, or hand it to another agent) |
| `PR` | Its PR is open: a draft, checks running or failing |
| `green` | Its PR is open and green ([Landing](landing.md)) |
| `merged` | Its PR merged; its done-when has no evidence yet |
| `done` | Every line of its done-when has evidence, and nothing of it is still open; with no done-when, its PR merged |

Evidence moves the part's item on as for any item: a worker starting is `built`, its PR puts it in verify, the merge in
done. A worker checks its done-when with `heed goal criterion check <n> --item <id> --evidence <text>`. The rail's Plan
card shows the parts in one bar by these states; the Board lists them as Working, Planned and Done.

## The run's state

| State | When |
|---|---|
| `planning` | The plan is a draft, or approved and no worker has started |
| `running` | Workers start and work |
| `paused` | You paused it, or it reached a limit |
| `landing` | Every part has its PR (or is done); a part that loses its PR makes it run again |
| `stopped` | You stopped it |

The goal's own state is what the header and the rail's list show: **running**, **needs you** (a question, a limit, a
plan change or a PR to merge waits for you), **stalled**, **failed**, **paused** or **done**. Every change is a row in
the steering log: a worker starting (which agent, from which base, stacked or not), a worker ending and how, a limit
reached.

## Steering it

You steer in the [lead's chat](lead.md): type what you want, or use the dock under the rail. The same acts are keys on
the Plan page:

| Key | |
|---|---|
| `p` | Pause the part under the cursor: its worker stops, its worktree stays; again, it resumes (a stalled part too) |
| `t` | Hand the part to another agent (`:swarm.task.swap claude:opus`). A worker at it stops and the new agent starts in its worktree, told what it takes over |
| `s` | The part's worker: its tab, or its feed when it runs as a helper (`:swarm.task.open [part]`) |
| `:swarm.pause` | Pause the run: nothing more starts, workers at work finish their turn; again, it resumes |
| `:swarm.stop` | Stop it: its workers stop, their worktrees and branches stay until you remove them |

A right-click on a part offers the same. Swapping is a small plan change: the plan stays approved. Dropping a part (`x`)
stops its worker too.

## At a limit

A run that reaches its hours or dollars stops starting work and asks you: `y` raises that limit by half (at least an
hour or $5) and it goes on, `n` keeps it paused and stops asking. The header's chip counts it and the Lead page shows
it as a card. `:swarm.pause` on a paused run does the same as `y`. Workers at work when it paused finish their turn. The
dollars count what workers at work used so far, not only what ended workers cost: heed writes each worker's cost and
tokens onto its record as it works, so a restart loses none of it ([Watching](watching.md#what-it-used)).

## A dropped part

A part dropped from an approved plan stays on the goal as an item: it keeps the stage its evidence gives it and wears
**DROPPED**, and the run no longer counts it, starts it or waits for it. Its worker, if one was at it, stops; its
worktree and branch stay. An item the run took in (the goal had it before) goes back to being an ordinary item.

## What a worker leaves

A worker's branch is `swarm/<goal>/<part>`, outside `heed/`, so cleanup never removes it: it holds the part's pull
request. Its worktree is under `heed/<repo>/swarm-<goal>-<part>` in your worktree root and is kept when the worker ends,
so a resumed or handed-over part carries on where it was. A worker on a part heed was quit during is recorded as
interrupted at the next launch; the part then waits for you.

## On a host

A run runs where it was started: this Mac, or one of your [hosts](../../hosts/index.md). On a host its lead runs there,
and each worker runs there as a session on a host does:

- its worktree is made on the host, in the host's clone of the repo, under its `worktree_root`
  (`<worktree_root>/heed/<repo>/swarm-<goal>-<part>`); nothing is cloned to this Mac;
- heed's hook files go on the host first, so its state, its usage and its tool calls come back through the host's event
  log, as a remote session's do;
- its agent runs in zmx there, in a tab whose pane is an ssh to the host, with the host's strip over it; messages and
  answers heed hands it are typed into that pane like any worker's;
- `heed goal` (and `heed swarm`, the same) work in it: heed's `heed` on the host passes them to heed on this Mac
  ([On a host](../cli.md#on-a-host));
- its worktree's file changes are read over the host's shared ssh connection every three minutes (once a minute here),
  only while the host answers;
- its worktree is kept on the host when it ends, so a resumed or handed-over part carries on there; it is registered in
  [Repos](../../worktrees/repos.md), so `dd` removes it on the host once you are done with it.

A part can run somewhere else than the run: its `host` in the plan, the plan editor's **Host** field, or
`:swarm.task.host <host|local|->` on the part (`local` is this Mac, `-` where the run runs; a right-click offers the
hosts). It is a small plan change: the plan stays approved, and a worker already at it stays where it is. Its lane on the
Board wears the host's chip.

A host that does not answer when a part should start stalls that part, saying why (`@devbox does not answer: gH shows
why`); resume it once the host is back. Pull requests, stacking and moving a stacked PR on are GitHub's: heed runs `gh`
for them on this Mac, against the branch the worker pushed ([Landing](landing.md#where-it-runs)).
