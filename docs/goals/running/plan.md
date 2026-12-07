---
description: "The Plan page of a running goal: the plan's items that open in place and split again when you change them, its parts by phase, the lead's questions, the versions and the steering log."
---

# The plan

:::{note}
New goals go through the [wizard](../first-goal.md), whose [Getting it done](../go.md) step starts their run. This page
is the Plan page of the goal once it runs.
:::

`S` on a running goal (or **Plan** in its header) opens the Plan page: the plan's parts on the left, and on the right
the plan's items, what the lead asks, a change waiting for you, every version of the plan and the steering log. The
Lead is [a chat](lead.md) and the Board is [who does what](watching.md#the-board); the Plan is the plan itself.

![The plan's items, each with what it touches and what is unsure](../../images/shots/goals/plan-items.png)

![The Plan page](../../images/shots/goals/plan-page.png)

## The plan's items

At the top of the right column, **Plan items** are the plan you agreed in the wizard, one line each: its number, title,
size and a dot where the planner was unsure. A click opens one in place, as it does in the wizard: what it is, what it
waits for, what it touches, how it is tested, what the planner doubted, and where its parts stand (`3 parts · 1 started`).

**Change** on an open item types over its description. When you press `↩` heed splits the item again, with the same
model call the wizard used, and asks before it does anything:

- the parts of the item that **have not started** are replaced by the new ones, in the place the first of them was;
- a part that has **started or finished** is never touched, and the question says which ones stay as they are;
- what waited for a replaced part waits for the new parts, and what the replaced parts waited for the new ones wait for;
- the question carries heed's numbers, the same ones an added task shows: the finish moves by this much, the spend by
  that, and what it would ask you.

An item with every part started has no **Change**: there is nothing of it left to split. An item the split did not
name (a plan made before parts knew their items) cannot be changed here; the plan editor below changes its parts.
Confirming saves the new description as a new version of `GOAL.md`'s plan and the new parts as a new plan version, by
you.

## The parts

The plan reads by phase. Each part has a number (`2.1`: the first part of the second phase), a title, the agent (and
model) that owns it, an estimate, the parts it waits for (`after 1.1`) and how we will know it is done. The header says
whether it is the lead's draft, your edit or the plan you approved, and the plan's numbers: parts, estimate, agents.

| Key | |
|---|---|
| `⇥` | The goals, the parts, the versions, the steering log, in turn |
| `j` `k` | Move through the parts, the versions or the steering log |
| `e` | Edit the part under the cursor: title, phase, host, estimate, the owner (an agent, its model and effort, picked from [lists](../../agents/models.md) with Custom… for any other id), after, done when |
| `a` | Add a part after the one under the cursor, in its phase: the form shows what it would do to the finish and the spend before it is added |
| `J` `K` | Move the part down or up; past the edge of its phase it joins the next |
| `x` | Drop the part; nothing waits for it any more |
| `r` | Re-plan: tell the lead what should change |
| `1`…`9` | Answer the question under the cursor in the steering log (else the first open one) with that choice; on an answer someone else gave, an overrule |
| `i` | The same, in words |
| `c` | Hand that question to heed's controller ([Steering](steering.md)) |
| `w` | The steering log by who decided: everyone, you, the controller, the lead, agents, heed |
| `q` | Between a question and its answer in the steering log |
| `A` | Approve the plan |
| `y` | Yes to the change waiting for you, as in `GOAL.md` |
| `n` | Say no to the change waiting for you |
| `d` | The version under the cursor's whole diff; again, its first lines |
| `u` | Restore the version under the cursor, as a new version |
| `p` `t` `s` | Once it runs: pause the part, hand it to another agent, its worker ([Running](running.md)) |

Everything takes the mouse too: a click puts the cursor on a part, a double-click edits it, a right-click offers what the
keys do; a click on a question's choice answers with it.

![Adding a part: its finish and its spend before it is added](../../images/shots/goals/plan-add.png)

Every change you make is a new plan version, and a row in the steering log saying what you did. In the editor ⌘↩ saves
and ⎋ leaves; `after` takes part numbers (`1.2, 2.1`) or ids, and a plan where parts wait for each other in a circle is
refused with the circle named. A part that has started is never changed by the lead's proposals, and a proposal to one
says so.

## Questions

![What the lead asks](../../images/shots/goals/swarm-questions.png)

What the lead or a worker cannot decide from the goal and the code, it asks, with the choices it sees and what each would
change. Each question says who asks, what it is about, and its answer with who gave it, or whom it waits for. The first
open question's choices are numbered: `1` answers with the first, `2` the second, and a click on any choice answers with
it; `i` answers in words. On the Plan page a digit picks a choice rather than starting a count. The same question is a
card in the lead's chat and in Needs you, and answering in one answers all. Who may answer which question, the ladder it
climbs and Needs you are in [Steering](steering.md).

## Approving

`A` approves the plan (Getting it done approves its first version for you). Its parts become the goal's items, with
source `swarm` and the plan's owner, phase, estimate, after and done when; items already on the goal that the lead took
into the plan keep their history and gain those fields. They show on the Board like any other part, and workers start on
the ready ones ([Running](running.md)).

After approval the default is to ask only when the plan changes (the goal's autonomy sets how much you keep). A change
from the lead is small or structural:

- **Small** applies by itself and the plan stays approved: parts reordered, another owner, host, phase or estimate.
- **Structural** waits for you: a part added, dropped or renamed, what a part waits for, or when it is done. In the chat
  it is a proposal with confirm chips and heed's numbers; on this page it shows as **The lead proposes a change** with
  its diff; `y` takes it, `n` says no (the lead hears why), as with a change to `GOAL.md`. `A` takes it too.

At the top autonomy every change applies. A plan never changes the goal: what the goal would need goes to `GOAL.md` as a
proposal.

## Versions and the steering log

![What one version changed](../../images/shots/goals/swarm-diff.png)

The versions list says who made each one (the lead, you, a restore) and why; the one under the cursor shows what it
changed from the one before: parts added and dropped, fields changed, parts moved. `u` restores an old version as a new
one, so nothing is lost.

The steering log keeps every decision: who decided (you, the lead, heed), what, when and why. Rows are only ever added:
an answer, an approval or a no is a new row pointing at the one it is about.

Each version is also written as `PLAN.md` next to the goal's `GOAL.md`, for agents and editors; heed does not read it
back.
