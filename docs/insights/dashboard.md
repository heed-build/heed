---
description: "Where Insights opens: what shipped, agent time against the range before, your bests, twelve weeks of agent time, your agents and goals."
---

# Dashboard

`gh` opens Insights here (so do `D` in any Insights view, `:dashboard` and `history.dashboard`). The dashboard sums up the last week against the week before. `r` steps the range to four weeks, then twelve, then back (`:dashboard.range 14` or `2w` for any other). `H` goes to [History](history.md).

![The dashboard: the week in a sentence, four numbers, what shipped, your bests, twelve weeks, your agents and goals](../images/shots/history/dashboard.png)

The sentence at the top says how many PRs merged against the range before. It also gives how long your agents worked, how long they waited on your answers in all, and how many days in a row had a merge.

| Tile | From |
|---|---|
| PRs merged | PRs heed saw merge, with the change against the range before and a line of each day (of each week beyond four weeks) |
| Agent time | The time agents spent **working**, from the states their hooks reported (`≈` where some was read from the screen), and the most working at the same moment |
| Your median answer | From an agent asking (`question.asked`) to your answer, the median of the range |
| Reported cost per merged PR | What the agents of the range's sessions reported spending, over the PRs merged. Only where an agent reported a cost; without one, the tile counts the questions you answered |

![The four numbers: 12 PRs merged, about 44 h of agent time, a median answer of 7 m and the reported cost per merged PR, each with its line](../images/shots/history/dashboard-tiles.png)

**Shipped** shows the PRs merged in the range as cards, edged in their repo's colour. Each card names the agent, the time from the session's start to the merge, and the day. `j` `k` move through the cards, `↩` reads the PR, `gB` opens the PR in the browser, and `R` reopens its session when the session is in History.

![Shipped: the cursor on a card](../images/shots/history/dashboard-shipped.png)

**Your best** keeps what heed's log has seen since it began: the fastest merge, the most sessions open at once, the longest run of days with a merge, and the busiest day. It also says whether anyone waited long for you this range.

![Your best](../images/shots/history/dashboard-bests.png)

**Merged per week** draws the PRs merged in each of the last twelve weeks as a line, against the same twelve weeks before it as a dashed line, whatever the range. Its last point is the latest seven days, so it agrees with the first tile on the week range. Point at a week for both counts.

The **agent time per day** heat map shows twelve weeks, a column per week with Monday at the top, whatever the range. It uses one blue, and a stronger blue means more time. Each day shows its date and time when you point at it. **Your agents** sets what each agent's sessions that ended came to (merged, in green, and abandoned, in red, of those that ended) beside its working time. **Where the time went** splits that time by repo, in one colour, the length being the time. **Goals that moved** lists the [goals](../goals/index.md) that had evidence come in or were done in the range, with their score now. **Next up** says what the goal closest to
done still needs.

![The 12 weeks calendar: a square for each day, a column per week with Monday at the top, and stronger blue for more agent time](../images/shots/history/dashboard-calendar.png)

![Your agents: claude, opencode and codex with their merged against ended PRs and working time, and where the time went by repo](../images/shots/history/dashboard-agents.png)

![Goals that moved this week with their scores, and the next thing the goal closest to done needs](../images/shots/history/dashboard-goals.png)

Everything comes from heed's event log and goals on this Mac; nothing is estimated where nothing was recorded. A new
install starts empty and fills as you work.

![Four weeks](../images/shots/history/dashboard-weeks.png)
