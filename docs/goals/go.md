---
description: "The last stage of a new goal: three sliders (how granular, max budget, autonomy) with the agent distribution drawn live, an optional GitHub tracker, and Get it done."
---

# Getting it done

The third stage of [a new goal](first-goal.md). One page, three sliders, and the distribution they make drawn beside
them. Nothing is called while you drag: the plan is split once, at its finest, and every notch is made from that.

![Getting it done: the sliders on the left, who does what on the right, the numbers under them and the launch bar](../images/shots/goals/go.png)

## The sliders

| Slider | What it sets |
|---|---|
| **How granular** | Five notches from a few big parts to many small ones. Coarser notches merge the finest parts: the same group first, then a part with what it waits for. |
| **Max budget** | $5 to $100. The agents are bought with it, the lead and the reviews included; the line under it says how many fit and what would be spent. |
| **Autonomy** | **Ask me everything**, **Plan changes**, **Only when stuck**, **Hands off**. It sets how careful it is, who you are asked and who merges. The goal, limits, deleting data and merging to main stay yours at every notch. |

`j` `k` move between rows, `h` `l` a notch, `1` to `5` a notch (on the budget, its notches). Dragging works too.

## Who does what

A lane per agent on a time ruler, the lead's moves on top (brief, re-plan, done), each part a block as wide as its time.
Hover a part to see what it waits on and what it needs; the diamond marks the longest chain. Click one (or `J` `K`) to
see who could do it, best fit first, and `p` or a click puts it on that agent: it stays there until you let it go
(`u`). Changing the granularity lets all of them go.

Under the board, four numbers: the time (and what one agent would take), the spend against the budget, the agents used,
and the pull requests. When the plan is complex, a quiet line offers a stronger lead (`w`).

![A part picked: who could do it, best fit first](../images/shots/goals/go-part.png)

![Fewest, smallest parts on a small budget](../images/shots/goals/go-small.png)

## Track on GitHub

Off by default. On, it names one tracker repo (any repo you can write issues in, `t` types it), whether each part gets
a sub-issue, and previews what it will publish. Turning it on is the one confirmation.

![Track on GitHub on: the tracker repo, sub-issues per part and what will be published](../images/shots/goals/go-github.png)

## Get it done

`⌘↩` starts it. The distribution is the run's approved plan, its lead starts, and the agents light up one by one
before the goal opens on [its Lead page](running/lead.md).

`S` saves it for later: the wizard waits here.

![The launch: briefing the agents](../images/shots/goals/go-launch.png)

| Key | |
|---|---|
| `j` `k` | The row below or above |
| `h` `l`, `1` to `5` | The row's notch |
| `J` `K`, `p`, `u` | Pick a part, pin it to the next agent, let it go |
| `t`, `s`, `w` | The tracker repo, sub-issues, the lead tier |
| `⌘↩` | Get it done |
| `S` | Save, start later |

The lead asks you what it needs as cards on the goal's Lead page, each answer a button (`1`...`9` take them by key).

A goal with lanes runs as a [goal run](running/index.md), which takes over from here. Workers are helpers: agents
heed starts over ACP in worktrees of their own.

### Parts on helpers

A helper worker's permission asks join the [approvals](../autopilot/approvals.md), and its feed shows in Autopilot's
Now; `s` on its part on the goal's page opens it.

- **Its model.** The part's model goes to the helper's session as ACP's `model` session config option
  (`session/set_config_option`) before its first prompt. An adapter without the option keeps its own default, and the
  helper's feed says so.
- **What it is told.** An answer its `heed goal ask` is waiting on, it reads itself. Anything else for it goes over
  ACP: a prompt at once when it is between turns, else the next prompt once its turn ends. A message from you is urgent:
  its turn is cancelled and your words start the next.

## In the list

The Goals list groups goals by state (needs you, running, planning, stalled, failed, paused, done, archived), each with
its parts done and a confidence ring; hover a row for the glance.

![The goals list](../images/shots/goals/page-list.png)
