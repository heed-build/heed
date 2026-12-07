---
description: "The new-goal wizard: talk the plan through with a big model, say what done looks like, then set how it gets done, before any work starts."
---

# Your first goal

`n` in Goals asks for a title and what you want, then walks the new goal through three stages before any work starts,
shown as a chevron flow: **Plan**, **Done when** and **Getting it done**. A check marks a stage done; `H` and `L` go back
and forth between the stages you reached, `⌘↩` moves on. A goal with no plan opens the wizard at Plan.

![The flow, two stages done](../images/shots/goals/wizard-rail.png)

## Leaving, and discarding the goal

`⎋` goes back to the Goals list. Leaving keeps the wizard's place: `↩` on the goal, or `:goal.wizard`, comes back.
`D` discards the goal from any stage, and asks first: a goal with nothing attached is **deleted for good**, any other
is **archived** (`a` brings it back).

![The confirmation that D asks](../images/shots/goals/wizard-discard.png)

## 1. Plan

The planner's chat is on the left, bordered; its ring is green while you type to it. It asks one question at a time,
each with options: `1`, `2` or `3` picks, `i` types your own answer. The questions come from your default agent on its
strongest model, headless and read-only in the goal's repos.

![The Plan stage](../images/shots/goals/wizard-plan.png)

On the right is the plan as **items**, one line each with its size, a dot where the planner is unsure, and a
confidence ring. Tap an item (`↩`) to open it: what it is, what it waits for, what it touches, how it is tested, what
the planner doubts.

![An item open: what it waits for, what it touches, how it is tested and what the planner doubts](../images/shots/goals/wizard-plan-item.png)

The ring shows the reviewers' score for the item where they objected to it, else the planner's own confidence; an item
with neither has no ring, never a made-up one.

`r` reads the full plan as it is written. Every version is also a new version of the goal's `GOAL.md`.

![The plan as it is written](../images/shots/goals/wizard-plan-raw.png)

At the foot of the chat, one prompt says where the plan stands: the planner working, not ready (with the reasons and
**Start anyway**), or the quality bars met (**Keep planning** or **Continue**).

![The planner is working](../images/shots/goals/wizard-prompt-working.png)

![Not ready yet: the reasons, and Start anyway](../images/shots/goals/wizard-prompt-not-ready.png)

Under the plan, the reviewers reading it, one line each: who, the score, what it said. The plan critic always reads it;
the planner suggests up to three more and **Invite** (`+`) takes one, which reads the plan at once.

Reviewers read every round: when the planner's turn ends with a plan, each reviewer reads it as it stands (the plan and
nothing else, on the cheap model, no tools) and a line says how happy it is and why, a few seconds later; its objections
are tagged to the items they are about, and an item's ring is the score they give it. A round does not count in the day's
reviewer runs, and a reviewer that cannot answer says so on its line instead of leaving it empty.

## 2. Done when

The planner proposes what must be true when this is done, and what is not the goal. Tell it what to change in the
chat, or edit the lines yourself: `a` adds one, `e` changes the line under the cursor, `x` removes it. Each line says
how it is checked (a test, a CI step, a command, or nothing yet). A line nothing checks gets measurable replacements:
`1` `2` `3` highlight one, `↩` uses it; `d` defines it with an agent. Under the lines, the quality bars they set.

![The Done when stage](../images/shots/goals/wizard-done.png)

![Adding a line: typed under the lines, its check proposed](../images/shots/goals/wizard-done-add.png)

The quality bars under the lines are the ones the lines set, and the marker on each is yours to move: drag it, or click
the track, and the bar is set in half points and kept on the goal (`:goal.bar <lens> <0-10>` does the same; `+0.5` and
`-0.5` step it). Change a line and the bars that follow from it move, but a bar you set stays where you put it.

`⌘↩` writes the lines into `GOAL.md`'s **Done when**, each with its check after it.

## 3. Getting it done

Three sliders and the live agent distribution: see [Getting it done](go.md).

## TL;DR

`T` on any stage of the wizard, and on a goal's page, opens the goal's TL;DR: each stage with a summary, what is
**settled**, and what is still **open**, each with what to do about it. `d` does the first open point, `y` copies it as
markdown, `T` or `⎋` closes it. A cheap model writes it, again only when something it was written from changed.

![The TL;DR on a goal's page](../images/shots/goals/wizard-tldr-page.png)

![The TL;DR over the wizard at Getting it done](../images/shots/goals/wizard-tldr.png)

## What it costs

Plan's questions run on your strongest model, one headless run per question. Everything else is heed's
[model calls](../configuration/inference.md) on the cheap model: the bars after each answer, the done-when draft and
its changes, the replacements, the split and the TL;DR. In the tutor and the docs' pictures nothing is called.
