---
description: Switching between Heed's views.
---

# Views

Heed has five views, named along the top: Sessions, Browse, Goals, Recall and Insights. Every view key starts with `g`, and `F` shows the keys on the tabs.

![The title bar: the views with their keys](../images/shots/keyboard/view-tabs.png)

| Key | View |
|---|---|
| `gs` | [Sessions](../sessions/index.md); `gN` goes to the [asks that are not sessions](../sessions/sidebar.md#needs-you) |
| `gF` | [Browse](../github/browse.md#for-you)'s For you: what waits on you, what is new |
| `gb` | [Browse](../github/browse.md): the issues and PRs of an org or a repo, searched on GitHub, and each repo's [Worktrees](../worktrees/index.md) (`⇥`) |
| `gG` | [Goals](../goals/index.md) |
| `gr` | [Recall](../recall/index.md): ask your history, and browse what heed remembered |
| `gw` | [Autopilot](../autopilot/index.md), a tab of the repo Browse is on (the matrix of every repo on All checkouts): Can do `C`, Where `W`, Running now `N`, Stalled `T`, Done `D` |
| `gh` | [Insights](../insights/index.md), on its [dashboard](../insights/dashboard.md) |

Clicking a view's name works too, and `:browse`, `:watch` (Autopilot) and the rest switch by name. The middle of the title bar
shows what you are looking at: the session's branch and PR, or the item under the cursor. On narrow windows the view
keys are hidden first, never the names.

In Insights, `D`, `L`, `M`, `U` and `T` show its [dashboard](../insights/dashboard.md), [ledger](../insights/ledger.md),
[Mindmap](../insights/mindmap.md), [standups](../insights/standup.md) and the agents'
[OpenTelemetry](../insights/opentelemetry.md) from any of them, and the same key again
[History](../insights/history.md); the Insights tab stays lit, and the tab strip under it says which one shows.
`view.history`, the name `gh` had before, still opens Insights.

Some views have no key and no name along the top, and are reached by name:

- `:prs`: the [Pull requests](../github/pull-requests.md) view.
- `:log`: the [call log](../reference/call-log.md) of every command and GitHub call Heed made. It is Calls, a tab of
  Insights (`C` inside Insights opens it too).
- `:trace`: a session's [trace](../insights/opentelemetry.md#a-sessions-trace) from its agent's own OpenTelemetry,
  also `t` on a session in Sessions; `t` or `⎋` goes back.

`⎋` closes an overlay or a reader, but never changes the view: views are places of their own.
