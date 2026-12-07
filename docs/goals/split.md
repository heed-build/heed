---
description: "The Board page of a running goal: each agent a lane against time, the parts live, and what each is doing."
---

# The Board

The agent distribution you draw in [Getting it done](go.md) is the Board a running goal shows live. `B` on a goal that
is running opens it; it is the second of the page's three pages after the [lead's chat](running/lead.md) (`L`).

![The Board: each agent a lane against time, parts under it](../images/shots/goals/board-page.png)

Each agent is a lane on a time ruler, the lead's moves on top (brief, re-plan, done). Done parts are filled with a check,
running ones fill up to the **now** line, the part that asks you is amber, and the rest are hatched while they wait.
Under the lanes the parts are listed as Working, Planned and Done, each with its agent and where it stands (its PR, `asking`,
`stacked on 1.1`). The header counts parts done and, while work remains, about how long is left.

| Key | |
|---|---|
| `h` `l` | Onto the board: the part before or after in time |
| `j` `k` | With a part under the cursor, the agent below or above; without one, the goals |
| `↩` | Fold the part out; without one, open the goal |
| `s` | Steer a running part: its worker's tab opens |
| `⎋` | Fold in, then off the board |

What waits for you is not here: the lead asks as cards on the Lead page, and the `N need you` chip in the header takes
you to the first. A goal without a plan of parts has a page that offers to plan it.

A click on a part opens its worker: what it is doing now, its files and its recent steps.

![The Board with a worker open](../images/shots/goals/board-worker.png)

## What it costs

The split is one cheap [model call](../configuration/inference.md). In the tutor and the docs' pictures nothing is
called: the answers are scripted.
