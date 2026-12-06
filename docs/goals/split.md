---
description: "The goal's page while it builds: the board of its parts live, the way from plan to done, and one next step for you."
---

# The goal's page

## The goal's page

The agent distribution you draw in [Getting it done](go.md) is the board this page shows live.

A goal that went through Getting it done (or whose swarm has an approved plan) opens on the same board, live: done parts
filled with a check, running ones filling up to the **now** line, the part that asks you in amber, the rest hatched
while they wait. Over it, the goal's way from plan to done (planned, panel, split, building with its count, reviewed,
walked, done), and **one next step** for you: the oldest question the lead (or a worker through the lead) asks you,
with its options. Under it: parts done, hours left, and what it spent so far.


| Key | |
|---|---|
| `i` | Answer your next step (its options are buttons) |
| `h` `l` | Onto the board: the part before or after in time |
| `j` `k` | With a part under the cursor, the agent below or above; without one, the goals |
| `↩` | Fold the part out; without one, open the goal |
| `s` | Steer a running part: its worker's tab opens |
| `⎋` | Fold in, then off the board |

A goal without a plan of parts has a page that offers to plan it.

## What it costs

The split is one cheap [model call](../configuration/inference.md). In the tutor and the docs' pictures nothing is
called: the answers are scripted.
