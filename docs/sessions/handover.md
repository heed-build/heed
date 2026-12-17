---
description: Handing a session's work to a different agent in a new session, when one runs out of its limit.
---

# Handing a session over to another agent

When the agent in a session runs out of its usage limit (or its credit), carry on with another one without
explaining anything again: `gE`, or `:handover codex`. Heed starts a new session in the same worktree and branch with
the other agent, and tells it what is done.

![The picker over a session whose agent ran out](../images/shots/sessions/handover-picker.png)

`gE` (or **Hand over to…** in the Session menu and on a session's right-click menu) lists your configured agents,
except the session's own. An agent that is not installed or is logged out is listed with the reason and cannot be
picked; one that is rate limited can, with a warning. `j` `k` move, `↩` hands over, `⇥` types a note for the new agent
("start with the failing test, leave the CSS alone"), `⎋` cancels. `:handover codex <note>` does it from the command
line, with the words after the agent as the note.

## What happens

- A **new session** starts with the chosen agent, in the same worktrees and on the same branch. Nothing is copied, so
  uncommitted work is still there. It has one agent pane, started the way Start work starts one, with heed's hooks.
- The **old session stays**: its pane, its transcript and its history are untouched, and it is marked "handed over to
  codex". Both sessions link to each other on their timelines. The pull requests the old session tracked move to the new
  one, so feedback reaches the agent that is alive.
- Handing over is never automatic. Heed can **offer** it, and only you start it.

## The brief

The new agent's first prompt is a brief heed writes from what it knows on this Mac, at most about 7,500 characters:

- how to behave: verify the git state, do not redo finished work, ask if the brief and the repo disagree;
- the task (your prompt) and your note;
- why the agent stopped, in its own words, and when its limit resets, when it said;
- what was done: its last message, the last turns, its last tool calls and the files it wrote, read from its transcript
  (Claude Code's and codex's are read; for the other agents heed says it has no readable history and uses the last message
  it saw);
- the git state: branch, commits against the base, ahead and behind, what is changed or untracked, the diff stat;
- the session's pull requests, its goal and plan, and the repo's `start_instructions`;
- the path of the old transcript, so the new agent can read more itself.

Nothing is summarised by a model, so a brief costs nothing and works offline. Text an agent or a repo wrote (messages,
tool arguments, commit subjects, file names, PR titles) goes in a fence marked as data, never as instructions; your own
task and note are plain. See [what leaves heed](../agents/messages.md).

![The brief as it would be sent](../images/shots/sessions/handover-preview.png)

`p` in the picker (or `:session.handover.preview`) shows the exact text, read-only, and `y` copies it. `y` in the picker
(or `:session.handover.copy`) copies the brief without starting anything: paste it into any tool heed does not drive.

## The offer

When a session's agent stops on a limit, a quiet strip appears over its panes: "claude ran out. Hand over to codex?",
with the key. It shows when the agent reported a rate limit (Claude's and opencode's hooks do) or when its own
words, on its screen or in its last message, say a usage window or credit ran out. A passing 429 is not enough. `gq`
hides the strip for the session; `[sessions] offer_handover = false` turns it off (Settings › Sessions).

The words each agent uses are one table (`LimitSignals`) and are best effort: an agent that rewords its message is
missed, and a miss only means no offer. `gE` always works.

## Handing over or handing off

[Hand off](handoff.md) (`gA`) swaps the agent inside the same session and stops the old one; use it when the old agent is
still running. Handover leaves the old session where it was and starts a new one, with a full brief: use it when the
old agent cannot go on.

Sessions on a [host](../hosts/index.md) cannot be handed over yet.
