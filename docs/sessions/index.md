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

The status bar has no box of its own: it is text and keycaps on the canvas under the sections, in two columns. On the
left, the mode as a coloured pill (NORMAL, INSERT, VISUAL, COMMAND, HINT, FILTER; each has its own colour), the session's
two-letter key (`F` then the letters jumps to it), and a stepper, `k 3 of 14 j`: where the cursor is in the list. The
stepper shows only while the list has the focus, so not in INSERT (the terminal has it) and not in COMMAND. In NORMAL
the stepper's ends are the `j` and `k` keys; in the other modes that show it they are chevron buttons, because `j` and
`k` are typed there. A short hairline sets the next group apart: where the session works, as `@mac`, the repo, the
worktree folder and the PR number, then another hairline and the sync button. The names (repo, worktree) are set larger
than the rest. On the right, the diff, then, flush to the edge, the keys that matter in this mode, each with its keycap
always showing and the whole line at half strength (`F keys`, `? help` in NORMAL), and the position for views that have
more to say about it. A state that owns its keys, such as a confirmation, a picker or a VISUAL selection, shows its own
line there instead, at full strength.

The run control, the message history and the command line are not in the bar. Run is in the title bar's slot (see
below); the message log is `gm` and the command line is `:`, and both are in the title bar's `⋯` menu when the strip is
narrow enough to have one.

When the window narrows the bar gives way in one fixed order, cheapest to lose first: the diff's file count and its
proportion bar, the PR number, "of 14" becoming "/14", the folder name, the repo name, the message text, the hints' words
and then the hints, the stepper's keys, the dirty dot, the sync button, the folder name again, the PR, the diff, the
crumb and the stepper, and last the update's dot: it is the one thing in the bar that asks you to do something, so
it goes after everything else, and its word `update` goes before everything else. Under 720 pt, where the bar is the
quiet line, the dot stands beside the mode pill instead. See [Updates](../configuration/updates.md).

![The status bar: the mode, the session key and stepper, where the session works, the sync button, and on the right the diff and the hints](../images/shots/sessions/anatomy-status-bar.png)

### Messages

Whatever heed says to you (a key that is not bound, a config problem, a failed sync) shows as a pill beside the diff,
and is kept in the message history. `gm` opens it (and so does Messages in the title bar's `⋯` menu). The `⋯` wears a
dot when there are messages you have not seen in the log, coloured by the worst of them: amber for a warning, red for an
error. Three kinds:

- **Info** is grey and goes after about three seconds.
- **A warning** is amber and goes after about six.
- **An error** is red and stays until you clear it: `⎋`, a click on the pill, or Clear in the message log.

![An info message on the status card: b is not bound](../images/shots/sessions/status-notice-info.png)

![A warning on the status card, from mise](../images/shots/sessions/status-notice-warning.png)

![An error on the status card](../images/shots/sessions/status-notice-error.png)

Once a message goes, it stays in the log until you clear it.

![The status bar, quiet, after a message](../images/shots/sessions/status-counts.png)

While another mode owns the bar (HINT, COMMAND and the `/` line), a message waits, and shows after.

![HINT owns the bar: the message waits](../images/shots/sessions/status-notice-waiting.png)

Press `gm` to open the message log, a modal in the middle of the window: this session's messages,
newest first, each with where it came from and how long ago. `⇥` switches between All, Errors and Warnings, `y` copies every message, `x` clears the log and
the dot, and `⎋` closes it. With nothing said yet the log says so.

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

The crumb on the left names where the session works: `@mac` for a session on a host, the repo, then the worktree's folder
and the PR number. The branch is shown only when the worktree is no longer on the branch it was made for (and for a
repo's main checkout, which has no folder of its own). The sync is its own quiet button beside it: its glyph is tinted
by how far the worktree is from its upstream (blue for commits to push, amber for commits to pull), a dot says there are
changes not yet committed, and its tooltip gives the numbers (`ahead 2, behind 0, 3 files changed`). The diff sits in a sunken well at the start of the right column: a git-diff glyph, a bar with the share of added lines,
`+12.4k −980`, and a file glyph with how many files changed; there are no words, and its tooltip says them. With nothing
changed the well is gone. A click on it (or `gd`) opens the diff.

A click on the crumb, or `gp`, opens the worktree menu (the sync button, or `gz`, opens the same menu on update or push): reveal it in Finder (`r`), copy its path (`y`), open a shell in it
(`s`, a new tab), open it in VS Code (`e`), update it (`U`) and push it (`P`). The last two only do what is safe:
an update is a fast-forward to the upstream and nothing else (a branch that has diverged is left alone), and a push
sends the session's own branch, never forced, never the repo's default branch. Each asks first.

![The worktree menu over the status card](../images/shots/sessions/status-worktree-menu.png)

Across the top, the title bar names the five views as quiet tabs, with no key caps; `F` shows them. On the right, one
pill says what needs you, in two joined segments: violet for what is asking and amber for what is blocked
(`1 asking · 1 blocked`; a session waiting on an approval counts as blocked). It is the same number as the Needs you group
and the switcher dot, and a click goes to the next one.

In the middle of the title bar is one slot with the main action of the view you are on: the Run button in Sessions (for a
session in a worktree), a refresh in Browse that also says how long ago it synced (`synced 2m`), New goal in Goals and
New ask in Recall. Insights and Settings have none, and the bar does not move for it. The slot sits on the window's
centre and slides along the free space when the tabs and the pill differ in width. Below 1180 points it keeps only its
glyph, and when there is no room at all it moves into the `⋯` menu with Zen and the pin. That menu also lists Messages
(`gm`) and Commands (`:`), which have no button of their own; their keys work everywhere. The `⋯` wears the worst dot of
what it holds: red for a failed run or an error, blue for a run going, amber for a warning.

![The title bar: the five views, and the one pill for what is waiting on you](../images/shots/sessions/anatomy-title-bar.png)

## In this section

- [The sidebar](sidebar.md): every session, grouped by what it needs from you.
- [Moving around](moving-around.md): `j` and `k`, counts, pins and the jump to the next session that needs you.
- [Typing into agents](typing-into-agents.md): INSERT mode, and getting the keyboard back.
- [Panes and tabs](panes-and-tabs.md): split, move, zoom and close panes and tabs.
- [Agent plans](agent-plans.md): the steps an agent set itself, in a pane beside its terminal.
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
