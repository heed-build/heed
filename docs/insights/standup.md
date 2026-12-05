---
description: Your own standup questions, answered on the days you choose, one report per org, ready to copy.
---

# Standup

`U` in Insights (or `:standup`, `history.standup`) shows standup reports: your own questions answered from what the
[Mindmap](mindmap.md) and the [ledger](ledger.md) hold. There is one report per Mindmap, so each org gets its own,
and so does your personal work; nothing from one ever shows in another's.

![Standup: the reports by date on the left, the one under the cursor in full](../images/shots/history/standup.png)

![The reports by date: Tuesday 13 Oct with 3 answers and Monday 12 Oct with 1 answer](../images/shots/history/standup-list.png)

![One report: the three questions with their answers, and the keys y, Y, t and S](../images/shots/history/standup-detail.png)

## When reports are written

Standup is off until you turn it on. Each report costs one cheap [model call](../agents/model-calls.md) per question, for every Mindmap that had work since the last report.

```toml
[standup]
enabled = true
days = ["mon", "tue", "wed", "thu", "fri"]
at = "08:40"
# range_days = 1        # unset: since the last report
questions = [
  "What did I finish since the last standup?",
  "What am I working on next?",
  "What is blocked or waiting on someone?",
]
```

An org can ask its own questions, and your personal work too:

```toml
[orgs.acme]
standup_questions = ["What did I ship?", "What needs review?"]

[standup]
personal_questions = ["What did I learn?"]
```

When a report is ready, heed posts a notification (outside [quiet hours](../outside-the-window/notifications.md)); Open goes to the report. When the Mac slept or heed was quit past a report's time, heed writes the missed report once, when heed next looks. `S` writes one now for
the org shown.

## Keys

| Key | |
|---|---|
| `j` `k` | The next or previous report |
| `[o` `]o` | The previous or next org's reports |
| `t` | Only one question's answers, the next, or all again |
| `y` | Copy the answer shown (every answer when no question is picked), as markdown; `:standup.copy plain` as plain text |
| `Y` | Copy the whole report |
| `S` | Write a report now |

The report has an actions dock at its foot with **Copy answer**, **Copy report**, **One question** and **Write now**: the keys above.
