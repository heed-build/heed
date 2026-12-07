---
navigation_title: The lead
description: "The goal's lead is a chat: it talks to you on the Lead page, asks with answers you tap, reports what changed, and proposes plan changes with heed's numbers for you to confirm."
---

# The lead

The lead of a goal run is a chat. The goal's **Lead** page shows the conversation: what the lead says as
bubbles, quiet event lines for what happened in the work (an agent started, a PR opened or merged, a pause), cards for what
needs you, and a field at the bottom to steer by typing.

The lead works over [ACP](../../autopilot/helpers.md), the way helpers do, in the goal's first repo. It can read the repo and
nothing else: it has no shell and cannot edit. Everything it does goes through heed's own tools, the ones a terminal lead
used as `heed goal` commands: it reads the plan, asks, notes, messages and briefs agents, reports, proposes changes, and
writes the summary. heed keeps the plan, the log and the numbers, so a lead that stops is replaced from the saved chat and
the goal goes on.

The lead runs on the goal's lead agent when heed knows an ACP way to it and its adapter is installed. claude is the
verified lead. codex, opencode and gemini have an ACP way and can lead, but are not yet verified. When the lead agent has
no ACP way (cursor, for one) or its adapter is not installed, the first agent that has one leads instead (claude first),
and the Lead page says so in one line, such as "cursor has no chat lead, so claude leads". If no adapter is installed, or
the lead will not start after two tries, the page says why and **Restart the lead** is the way back. There is no terminal
lead and no setting to turn the chat off; an old `lead_chat` key in the config file is ignored. `lead_model`,
`lead_model_complex` and `lead_cap` under `[goals]` (see [the configuration reference](../../configuration/reference.md))
choose its model, its higher tier and its cap.

## Cards

- **A question** has its answers as buttons. Tapping one answers it as you, and the lead hears it as its next message.
  The same question is in Needs you; answering there fills the card in here too.
- **A which-goal ask** is heed's own question about work it cannot place: a session or a chat that may belong to this
  goal. It shows here as a question with **Yes, put it here** and **No, not this goal**, and counts in the header's
  chip; it is also in Needs you and in Goals › Unassigned, and answering in one answers all. Asks about other goals are
  not shown here.
- **A status card** carries the numbers heed counts (parts done, bars met, the finish, spend) and what moved since the
  last one. A report that changes nothing is not shown: a report is for a change, never a timer.
- **A proposal** is a change the lead wants to make to the plan: add a part, skip or resize one that has not started,
  pause or resume. Its confirm chips carry heed's numbers, from the same schedule as the board and the spend so far: the
  finish moves by this much, the spend by that, and what it would ask you. Nothing changes until you confirm, and a part
  that has started is never touched.
- **An approval** shows an agent's permission ask while it waits, with **Approve** (the one deep-green button) and
  **Deny**; the approvals window answers the same ask.

### Updates: card or prose

The header has **updates** with two cells, **card** and **prose** (`:lead.updates card|prose`, no word picks the other).
Card is the status card above. Prose says the same in a paragraph: `Update at 4 h 30: 3 of 8 parts done, 2 of 4 bars met,
about 14 h left, $7.00 spent.` and then what moved and what comes next, in the lead's words. The numbers are heed's in
both. The choice is yours and is kept on this Mac, not per goal.

![The lead's update as a card](../../images/shots/goals/lead-attach.png)

![The same update as prose](../../images/shots/goals/lead-prose.png)

## The page around the chat

The chat sits in a bordered container on the left, its ring green while you type. Its header says what the lead is doing,
how it is spent and how long the goal has run; its foot has quick chips (**Add a task**, **Change pace**, **Pause**) and
the field. `i` (`:lead.say`) takes the keyboard into the field, `⏎` sends and `⎋` leaves it. The rail on the right is
[Watching](watching.md#the-rail). The header above both has the Lead, Board and Plan buttons, the goal's state and an
amber `N need you` chip that scrolls to the first card that waits. The lead's own words are sans, like the planner's; the
rest, the lines and the numbers, are the mono the rest of heed uses.

## When it is not simply running

When the goal is not simply running, the lead's place in the chat holds a message with what fits, and the dock under the
rail changes with it:

| State | The page says | Buttons (the dock has the same) |
|---|---|---|
| Stalled | Nothing moved for an hour, or nothing left can move | **Retry the part** (the part whose worker ended with no PR), Ask the lead what to do, Pause the goal |
| Failed | The goal stopped, or its lead was lost, with the done-when unmet | **Restart the lead** (or **Start a follow-up** when the lead is fine), Open GOAL.md |
| Paused | Nothing new starts; parts at work finish | **Resume** |
| Done | Every done-when line is met | **Open the summary**, Close the goal |

A failed goal has nothing to add to or pace, so the quick chips are gone and the dock's tab carries a red dot (a stalled
goal's or a waiting one's is amber, a running one's is the working glyph). A done goal's dock has GOAL.md.

A goal whose lead ran in a terminal tab (one that started before the chat was the only lead) is never switched under you.
Its Lead page shows the events from the steering log, heed's which-goal asks, and one message, "This goal's lead ran in a
terminal", with **Start the lead chat** (`:lead.restart`) while the goal is going. That starts the chat lead from the plan
and the log, and the goal carries on with it.

## Steering by typing

Type to the lead any time. While it works your words wait for its turn to end; `stop` or `pause` cancels the turn first.
heed also tells the lead what happens, as one message and never while it is working: an answer you gave elsewhere, an
agent's note or question for it, a part that finished on the longest chain, a limit reached. A quiet goal sends nothing
and costs nothing.

## What it costs

The lead runs on a mid-tier model (`lead_model`); on a complex goal (eight parts or more) the page offers the higher tier
(`lead_model_complex`). Its spend is its own line in the goal's spend and counts against the budget. `lead_cap` is the most
one goal's lead may spend: at the cap it waits, and the page offers to raise it.

## When the lead is lost

If the adapter stops, heed starts it again from the saved chat, keeping every question and what you decided. Two restarts
within ten minutes are allowed; a third means the lead is lost. The page says why and offers **Restart the lead**.
