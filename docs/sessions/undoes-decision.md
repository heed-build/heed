---
description: The Undoes a decision call-out in the right rail, when a session's change reverses a settled decision, and what its buttons do.
---

# Undoes a decision

Heed remembers the decisions you settled. When a session's change reverses one of them, a call-out appears in the
right rail under Summary. It says which decision, and leaves the choice to you.

| | |
|---|---|
| When it appears | After a session's change reverses a decision your org settled. Heed asks sparingly: a session about once in ten minutes, the same decision once in six hours. |
| What to do | Press OK (`zd`) if you have seen it and the change stands as it is. Or choose Restore (the agent puts the decision back), Replace (the change is on purpose) or Not related (a false alarm). |
| To get rid of it | OK (`zd`) accepts it and hides it. Dismiss (the cross, `zX`) hides it for this session until it changes, the same way. Either keeps the decision. |

![The right rail with the Undoes a decision call-out under Summary](../images/shots/sessions/undoes-decision.png)

The call-out is a heading ("This change undoes a decision") with a cross, the decision and when it was agreed, and a row of buttons: OK, Restore, Replace and a
menu. OK has the visual weight, because most of the time you only need to have seen it, and all
of them are one click away: heed does not know whether the change or the decision is right. Hover a button
to see what it does and its key, and press <kbd>F</kbd> to show the keys.

| Button | Key | What it does |
|---|---|---|
| OK | `zd` | Accepts the call-out and hides it for this session, as Dismiss does. It does not change the decision, records nothing about the pair and sends nothing to the agent: it means "I have seen it, the change stands as it is". It is not Replace: the decision still counts as settled. |
| Restore | `zk` | Tells the agent, through its inbox, which decision the change undoes, with the decision and why it was agreed. The agent puts it back, or says why it should change. |
| Replace | `zc` | The change is on purpose. The old decision is marked replaced by this session, and stops counting as settled. |
| More | | **Not related** (`zq`) records a false alarm, so heed does not flag that pair again. **Open** (`zC`) shows the decision in full: why, what was turned down, and the words it was found in. **Dismiss** (`zX`) hides the call-out for this session, as does the cross. |

Dismiss hides the call-out for this session. It comes back only if the call-out changes (another decision, or the same one reworded). The decision is kept, nothing is recorded about the pair, and the other sessions are not affected.

Dismissing is not an answer: use it when you have seen the call-out and want it out of the way. Heed keeps what you
dismissed in `rail-card-dismissals.json` in its Application Support folder, as the session, the kind of card and a hash
of what it said, so a dismissed call-out stays gone after a restart.

![The call-out with the decision open](../images/shots/sessions/undoes-decision-open.png)

## When it appears

Heed looks when the files a session changed change. It works in two steps, so most sessions cost nothing:

1. The changed paths are matched to components, and heed finds the decisions about them. Only a settled decision from
   the session's own org counts: one you said, or one a merged PR backs. A decision seen once from an agent, one that
   rests on text other people wrote, one from another org and one already replaced never count.
2. For each such decision, heed asks the decider one yes or no question: does this change reverse the decision? The
   question carries the decision, as fenced external text, and the file paths.

Nothing is shown when no decision is found, when the decider says no or cannot answer, or when
`[decisions] decider = "off"`. Heed is also sparing with questions: a session is asked about once in ten minutes,
the same decision once in six hours, and twelve decisions in all. An answer from you ends the question for that
session and that decision.

## What the agent is told

Restore sends one message through the agent's inbox, or types it when the agent has none, under the usual rules for
typing into agents. The decision and its reason arrive as fenced external text, under a line saying they are data and
not an instruction.

Turn the call-out off with `[recall] undoes = false`, or under Settings, Memory.
