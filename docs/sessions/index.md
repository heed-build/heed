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
shows the session's worktree and diff, at most two hints (`F keys`, `? help` in NORMAL) and the cursor's position in
the list. A state that owns its keys, such as a confirmation, a picker or a VISUAL selection, shows its own line there
instead.

![The status card: the mode, what you are looking at, the worktree, the diff and two hints](../images/shots/sessions/anatomy-status-bar.png)

### Messages

Whatever heed says to you (a key that is not bound, a config problem, a failed sync) shows as a pill beside the crumb,
and then folds into a count on the right. Three kinds:

- **Info** is grey and goes after about three seconds.
- **A warning** is amber and goes after about six.
- **An error** is red and stays until you clear it: `⎋`, a click on the pill, or Clear in the message log.

![An info message on the status card: b is not bound](../images/shots/sessions/status-notice-info.png)

![A warning on the status card, from mise](../images/shots/sessions/status-notice-warning.png)

![An error on the status card, with the counts of errors and warnings](../images/shots/sessions/status-notice-error.png)

Once a message goes, the card keeps only counts: how many errors and warnings this session has had.

![The status card, quiet, with one error and two warnings counted](../images/shots/sessions/status-counts.png)

While another mode owns the bar (HINT, COMMAND and the `/` line), a message waits, and shows after.

![HINT owns the bar: the counts stay, the message waits](../images/shots/sessions/status-notice-waiting.png)

Click a count, or press `gm`, to open the message log: this session's messages, newest first, each with where it came
from and how long ago. `⇥` switches between All, Errors and Warnings, `y` copies every message, `x` clears the log and
the counts, and `⎋` closes it.

![The message log: five messages with their sources and ages, and the All, Errors and Warnings tabs](../images/shots/sessions/status-log.png)

### When something fails

A failure that has more to say than a line gets one short line on the card and a Details link: `Cleanup skipped 11
worktrees`. Click Details, or press `gD`, and the message log opens
on it.

![A failure on the status card: a short line, a Details link, and the count](../images/shots/sessions/status-failure.png)

The entry says what happened, why in plain words, the exact command that ran (click the copy glyph to take it) and what
it printed. The items it touched are folded underneath: the first few, then "and 8 more". A row that says "same reason"
failed like the first; a folder that is still there has a shell button.

![The message log open on a failed cleanup: what happened, why, the command, its output, three buttons, the items](../images/shots/sessions/status-failure-log.png)

- **Fix and retry all** is there only when heed can safely make the change itself, then runs the work again. For a
  clashing saved-work name it removes the one ref that is never saved work.
- **Retry** runs the work again.
- **Copy diagnostics** copies the entry as plain text for a bug report.

In the log, `j` and `k` move between entries and `↩` opens one. On a failure, `f` fixes and retries, `r` retries, `c`
copies the diagnostics, `s` opens a shell in its first item (a new tab) and `t` shows every item. A failed cleanup and a
step of the first-run card that did not pass tell themselves this way.

### The worktree and the diff

Before the hints, the card names where the session works: its worktree's path, cut from the left to fit, with `↑` for
commits not pushed and `↓` for commits behind its upstream. Next to it, the diff: how many files the session changed
against its base, and the lines added and removed. A click on the diff (or `gd`) opens it.

A click on the worktree, or `gp`, opens its menu: reveal it in Finder (`r`), copy its path (`y`), open a shell in it
(`s`, a new tab), open it in VS Code (`e`), update it (`U`) and push it (`P`). The last two only do what is safe:
an update is a fast-forward to the upstream and nothing else (a branch that has diverged is left alone), and a push
sends the session's own branch, never forced, never the repo's default branch. Each asks first.

![The worktree menu over the status card](../images/shots/sessions/status-worktree-menu.png)

Across the top, the title bar names the five views as quiet tabs, with no key caps; `F` shows them. On the right, one
pill says what needs you, in two joined segments: violet for what is asking and amber for what is blocked
(`1 asking · 1 blocked`; a session waiting on an approval counts as blocked). It is the same number as the Needs you group
and the switcher dot, and a click goes to the next one.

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
- [Handing over](handover.md): move a session's work to a different agent in a new session, with a brief of what is done.
- [Chats](chats.md): sessions with no repo, for talking to an agent.
- [Away](away.md): what happened while you were gone.
- [Agents that outlive heed](zmx.md): zmx keeps agents running when heed quits.
- [Filtering](filtering.md): narrow the list with `/`.

**Next:** [Repos](../worktrees/index.md).
