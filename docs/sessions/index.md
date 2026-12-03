---
navigation_title: Sessions
description: The Sessions view, part by part.
---

# Sessions

Every agent you run is a session, and the Sessions view shows all of them at once. heed opens on this view. `gs`
returns to it from anywhere. The view is rounded sections on a dark canvas: three parts, with the title bar above them and the status card below.

![The Sessions view with its sidebar, center and inspector highlighted](../images/shots/sessions/anatomy.png)

1. **The sidebar**: every session, grouped by what it needs from you. See [The sidebar](sidebar.md). `zs` hides it.
2. **The center**: the selected session's tabs and panes, real terminals running the agent and anything else.
   See [Panes and tabs](panes-and-tabs.md).
3. **The inspector**: the session's worktrees, PRs and agent events. See [The inspector](inspector.md). `zi` hides it, and it also gives way on windows narrower than 1180 points.
4. **The status card**: the mode, what you are looking at, and two hints. `F` shows the rest.

The sidebar lists every open session. Pinned sessions come first, then the sessions that need you, the stalled ones and
the ones heed is watching.

![The sidebar: pinned sessions, then those that need you, stalled and watching](../images/shots/sessions/anatomy-sidebar.png)


The center shows the selected session. Its agent runs in a real terminal pane, and a shell can sit beside it.

![The center: the selected session's agent pane and a shell beside it, each with its tab](../images/shots/sessions/anatomy-center.png)

The inspector explains the session around the agent: what it is about, which PRs it opened and how they stand, and
which worktrees it holds.

![The inspector: the session's summary, its goal, its three PRs with checks and review, its issues, loose ends, agent events and worktrees](../images/shots/sessions/anatomy-inspector.png)

The status card is a rounded bar with the mode as a coloured pill on the left (NORMAL, INSERT, VISUAL, COMMAND, HINT,
FILTER), then what you are looking at: the session's repo, branch and PR, or the item under the cursor. On the right it
shows at most two hints (`F keys`, `? help` in NORMAL) and the cursor's position in the list. A state that owns its keys,
such as a confirmation, a picker or a VISUAL selection, shows its own line there instead.

![The status card: the mode, what you are looking at, and two hints](../images/shots/sessions/anatomy-status-bar.png)

Across the top, the title bar names the five views as quiet tabs, with no key caps; `F` shows them. On the right, one
amber pill says what is waiting on you (`1 blocked · 1 asking`), and a click goes to the next one.

![The title bar: the five views, and the one pill for what is waiting on you](../images/shots/sessions/anatomy-title-bar.png)

## In this section

- [The sidebar](sidebar.md): every session, grouped by what it needs from you.
- [Moving around](moving-around.md): `j` and `k`, counts, pins and the jump to the next session that needs you.
- [Typing into agents](typing-into-agents.md): INSERT mode, and getting the keyboard back.
- [Panes and tabs](panes-and-tabs.md): split, move, zoom and close panes and tabs.
- [The inspector](inspector.md): a session's PRs, issues and what heed learned around it.
- [Pin, park, close, delete](pin-park-close-delete.md): what each one keeps.
- [Resuming sessions](resume.md): how sessions come back when heed starts.
- [Handing off](handoff.md): give a session to another agent when one hits its limit.
- [Chats](chats.md): sessions with no repo, for talking to an agent.
- [Away](away.md): what happened while you were gone.
- [Agents that outlive heed](zmx.md): zmx keeps agents running when heed quits.
- [Filtering](filtering.md): narrow the list with `/`.

**Next:** [Repos](../worktrees/index.md).
