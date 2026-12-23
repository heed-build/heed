---
description: The steps an agent set itself, in a pane beside its terminal.
---

# Agent plans

When Claude Code writes itself a to-do list, Heed keeps it. The list is the session's plan, and it appears as a pane to
the right of the terminal: one segment per step along the top, then the steps, each with a glyph.

![⌃w p: the plan beside the terminal](../images/shots/sessions/plan.png)

| Glyph | Meaning |
|---|---|
| a tick | Done |
| the working glyph | The step the agent is on |
| an empty circle | Still to come |
| the raised hand | The agent waits for you on this step |

A step that made a PR or linked an issue shows its reference underneath; click it to open it on GitHub. A session with
no plan has no pane and nothing to dismiss: Heed never asks you to write one.

## Showing and hiding

`⌃w p` (`pane.plan`) opens the plan beside the terminal, or closes it when it is open. The same pane closes with its `×`
or `⌃w q`, and the checklist button in the terminal's header opens it again. The choice is kept per session, across
restarts:

- The first time a plan appears in a session where you never chose, the pane opens by itself when the window is on the
  Medium rung of the size ladder (760 points) or wider, and stays closed at Side, Slim and Mini. Focus stays in the
  terminal. `⌃w p` opens it at any size, and the dot below says when a closed plan changed.
- Once you have shown or hidden it, a plan that changes never undoes that. While it is hidden, a small dot on the
  checklist button says the plan changed since you last had it in view.
- The pane goes when the plan does, and the choice stays.

## What is captured

Heed reads the plan from the agent's hooks, on this Mac, always. Nothing is sent anywhere.

| Agent | Captured |
|---|---|
| Claude Code | `TodoWrite` lists, and the numbered steps of a plan approved with `ExitPlanMode` (its bullets when it has no numbers) |
| Codex, opencode, pi, Cursor, Gemini | Not captured: their plan formats are not read yet |

A subagent's own list is not the session's plan. The plan helpers and swarm workers keep in their own cards is not
part of it either. The exact shape of what Claude sends is read tolerantly: a payload Heed does not recognise is
ignored. The first payload of each shape is noted in the run log (`heed.log`) as key names and kinds, never values.

## What is kept

Plans are kept in `heed.sqlite`: each plan, its steps (with when each started, finished and needed you) and every
change to them. Steps and changes are dropped after [`[local] keep_days`](../configuration/reference.md) (30 by default);
each plan's row stays, with its counts (steps, done, times it needed you, replans) and how the work ended. The queries
stay inside one org.
