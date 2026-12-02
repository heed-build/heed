---
description: Switching between Heed's views.
---

# Views

Heed has six views, named along the top with their keys. Every view key starts with `g`.

![The title bar: the views with their keys](../images/shots/keyboard/view-tabs.png)

| Key | View |
|---|---|
| `gs` | [Sessions](../sessions/index.md); `gN` goes to [Needs you's asks](../sessions/sidebar.md#needs-you) in it |
| `gm` | [Attention](../github/attention.md) |
| `gG` | [Goals](../goals/index.md) |
| `gi` | [Attention](../github/attention.md), on Issues |
| `gp` | [Attention](../github/attention.md), on My PRs |
| `gb` | Browse: the issues and PRs of an org or a repo, searched on GitHub |
| `gw` | [Autopilot](../autopilot/index.md): Can do `C`, Where `W`, Now `N`, Done `D` |
| `gr` | [Repos](../worktrees/index.md) |
| `gh` | [Insights](../insights/index.md), on its [dashboard](../insights/dashboard.md) |

Clicking a view's name works too, and `:attention`, `:watch` and the rest switch by name. The middle of the title bar
shows what you are looking at: the session's branch and PR, or the item under the cursor. On narrow windows the view
keys are hidden first, never the names.

In Insights, `D`, `L`, `M`, `U` and `T` show its [dashboard](../insights/dashboard.md), [ledger](../insights/ledger.md),
[Mindmap](../insights/mindmap.md), [standups](../insights/standup.md) and the agents'
[OpenTelemetry](../insights/opentelemetry.md) from any of them, and the same key again
[History](../insights/history.md); the Insights tab stays lit, and the tab strip under it says which one shows.
`view.history`, the name `gh` had before, still opens Insights.

Some views have no key and no name along the top, and are reached by name:

- `:prs`: the [Pull requests](../github/pull-requests.md) view, which Attention gathers into its My PRs tab.
  `:inbox` and `:issues` open [Attention](../github/attention.md#tabs) on Everything and on its issues, where the Inbox
  and Issues views were.
- `:log`: the [call log](../reference/call-log.md) of every command and GitHub call Heed made. It is Calls, a tab of
  Insights (`C` inside Insights opens it too).
- `:trace`: a session's [trace](../insights/opentelemetry.md#a-sessions-trace) from its agent's own OpenTelemetry,
  also `t` on a session in Sessions; `t` or `⎋` goes back.

`⎋` closes an overlay or a reader, but never changes the view: views are places of their own.
