---
description: The steps an agent set itself, in a pane beside its terminal.
---

# Agent plans

When Claude Code writes itself a to-do list, Heed keeps it. The list is the session's plan, and it appears as a pane to
the right of the terminal: the count and a thin green line of progress on top, then the steps, each with its number and
a glyph.

The pane is drawn in the terminal's own colours: its surface, text and 16 ANSI colours, read back from Ghostty. It
matches the terminal beside it in a light or a dark one (including `[ui] dark_terminal` under a light window), under any
Ghostty theme, and follows when either changes. It never takes the window's colours.

![⌃w p: the plan beside the terminal](../images/shots/sessions/plan.png)

| Glyph | Meaning |
|---|---|
| a green tick | Done: its text is dimmed and struck through |
| a blue dot, pulsing | The step the agent is on (the pulse stops under Reduce Motion) |
| a hollow ring | Still to come |
| the yellow raised hand | The agent waits for you on this step |

The dim number in front of each step is its place in the plan. A step that starts with a short `Title:` shows it in bold,
and `code` in backticks is drawn as a chip. The header says where the list came from (`TodoWrite` or `ExitPlanMode`) and
how long ago it changed; the footer counts what is done, in hand and to go. The pane scrolls to the step in hand.

A step that made a PR or linked an issue shows its reference underneath; click it to open it on GitHub. A session with
no plan has no pane and nothing to dismiss: Heed never asks you to write one.

## Showing and hiding

`⌃w p` (`pane.plan`) opens the plan beside the terminal, or closes it when it is open. The same pane closes with its `×`
or `⌃w q`, and the checklist button in the terminal's header (Plan, `⌃w p`) opens it again and, while the plan is open,
shows pressed and closes it. The choice is kept per session, across restarts:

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
