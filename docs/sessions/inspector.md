---
description: "The inspector: what the selected session is about, its PRs and issues, and what was learned and left open around it."
---

# The inspector

The inspector, on the right of the Sessions view, shows the selected session's surroundings. The top part scrolls; the
parts at the bottom stay put, each kept small, and each shows only when it has something to say.

![The inspector: summary and goal, PRs and issues, then loose ends, agent events and the worktree at the bottom](../images/shots/sessions/inspector.png)

At the top, scrolling:

- **Summary**: its [ledger](../insights/ledger.md) entry in four parts. **What** comes first, the result in a sentence;
  **Why** is the reason; **Affects** shows the components the work touched as chips, with the repos they are in; **How**,
  the approach, is folded behind *Show how*. When the ledger has more than one version of it, `‹ v3 · PR merged ›` in the
  header steps through them (older versions show what they said then). An entry written before the structured summary
  shows its old summary until it is next written; with no entry yet, what its agent said last. Under it, the
  [Mindmap](../insights/mindmap.md) campaign its work sits in
  and that campaign's stage, a quiet line of the session's repos, kind of work, size and unpushed commits (what its sidebar
  row leaves out), and its goal as a pill (click it to go there; right-click to move it to another goal or
  take it off).
- **Pull requests**, open first, then merged, then closed, each newest first. A merged or closed one shrinks to its
  number and title. An open one has a row for each part of its way through:
  - **checks**: the bar, one segment a check, and the one that failed;
  - **review**: the state in words (approved in green, changes requested in amber), its open threads (`2 threads`, or
    `no threads`), how many comments they hold, and the reviewers' avatars (initials until they load), each ringed by
    their latest verdict;
  - **the agent**: only while something heed sent it is open: what it is doing about it, and heed's rounds for this PR
    as dots, lit as each is used;
  - **heed**: its background runs on the PR as small blocks, oldest first (green pushed, grey no change, red timed out
    or failed, blue running; click one to open it).

  The cards sit in a well sunk into the section. Under each open card shows the button that makes sense now, and only
  that one:

  | Button | Shows when | Click |
  |---|---|---|
  | **Make it green** | a check failed, review threads are open, or changes were requested, and heed is not on it | sends everything new on the PR to the agent now |
  | **Get it merged** | every check passed, it is approved or needs no review, no thread is open and it can merge | merges it now (`gh pr merge`) |
  | **Request review** | it is a draft, or nobody was asked to review it and there is nothing else to do | asks the repo's reviewers |
  | progress and **Stop** | heed (a helper or a run) works on it | stops that work |

  A merged PR dims to its title and has no button. **Make it green** and **Get it merged** are split buttons: the main part
  always does it now and never asks a second time. Its glyph says whether heed would do it by itself for the repo: a bolt when
  `green = auto` (or `merge = auto` or `heed`), a pointer when it waits for you (`ask` or `off`); hover says which setting. The
  caret opens the **quick settings** under the card: the level with the same glyphs, whether it applies to this repo or all of
  them, the max rounds, and **More in Settings**. `⎋` closes it.

A session with **four or more** PRs shows only what needs you as full cards: one that fails a check, one with changes
requested or review threads open (a PR with nothing yet to know is a full card too, with its retry). A green,
approved, running or waiting one is a line: its number, its title and a word (`approved`, `green`, `running`,
`draft`, `waiting for review`). Merged and closed ones fold into a count (`3 merged`) that opens on a click. The header
counts them: `7  1 failing · 1 review · 2 green · 3 merged`.

![A session with seven PRs: the failing one and the one in review are full cards, two green ones are a line each, three merged ones are a count; below, the Helpers card](../images/shots/sessions/many-pulls.png)

![The inspector's Pull requests section: three PR cards in a well, the open one with its check bar, its review row and Make it green, the merged one dimmed to its title](../images/shots/sessions/inspector-prs.png)

![The quick settings under Make it green: level, applies to, max rounds](../images/shots/sessions/quick-settings.png)

  **Open threads** beside Make it green opens the [PR overlay](../github/review-feedback.md), where you pick which items
  go to the agent.
- **Issues**, open first.
- **Helpers**, one card for every helper: a row each with its name, a count and one button, and nothing else (the
  detail waits in the helper's pane). **Second opinions** shows when personas may look at the session (it is the
  persona panel's offer, so `[personas] offers = "never"` leaves it out) and **Ask** (`gL`) asks them; with a verdict
  the button reads **Open** and the count is the concerns. **Loose ends** counts what is left on the work, says how
  many are over a week old, and **Tackle** (`ge`) opens the [loose-ends pane](loose-ends.md). `⋯` on the card has
  **Never here** for each helper, in this session, and **Show it again** for the ones you hid. The card is absent when
  nothing is left and no persona may look.

![The Helpers card: Second opinions with the Skeptic and the Purist and its Ask button, Loose ends 4 with two over a week old and Tackle](../images/shots/sessions/helpers-card.png)

At the bottom, anchored:

- **Learned decisions**: what was decided in the session's campaign and still stands, pinned ones first. Three lines
  show; the rest scroll. Hover one for all of it.
- **Overlapping sessions**: other open sessions changing the same files in the same repo, with those files. Click one
  to go to it.
- **Agent events**: the latest state the agent reported, on one line, with how many subagents it has running. Click
  the header for the rest: the agent's model and what it used, as far as its [hooks](../agents/hooks.md#model-and-usage)
  tell (`claude · model-a · 12.3k in / 4.1k out · ≈$0.42 · ctx 38%`), its subagents, and the latest states, newest
  first.
- **The worktree**: its path with `↑` (commits not pushed), `↓` (behind) and `~` (files not committed). Click to copy
  the path; right-click to open a shell in a pane beside the agent or in a new tab.

## Links

**Click a link** to open it on GitHub. `go` opens the session's PR in the [PR overlay](../github/review-feedback.md),
and the [issue reader](../github/reading.md#issues) is a key away in Browse. A **right-click** on a PR card offers
the pilot's commands for that PR alone ([right-click](../keyboard/mouse.md)).

A session's issues come from three places:

- its prompt's closing words: `Fixes #12`, `Closes org/repo#3`, `Resolves <issue URL>`. Start work from
  [Browse](../github/browse.md) writes these for you;
- the issues its PRs close, as GitHub reports them;
- `heed issue add <url>` from the agent, or `gI` (`:issue.add <url>`; the copied URL when you give none).
  `:issue.remove` takes one off.

![The inspector's Issues section: docs-website#88, Old links to moved pages](../images/shots/sessions/inspector-issues.png)

A PR with a [run](../autopilot/green-and-merged.md#runs) working on it says so on its card: the agent and model, the round, how long,
and the key to its tab (`gv`), with the last line of the run's screen under it. Click the box to go to the tab.

![A PR card with a get it green run working on it](../images/shots/sessions/run-card.png)

With no PR and no issue yet, the inspector says what comes next. A pushed branch offers **Open a PR on GitHub**, the
compare page for the branch.

### Opening them in the browser

| Key | |
|---|---|
| `gB` | One link opens it. Several open a picker: `1`–`9` opens one, `j` `k` `↩` too, `a` opens all, `⎋` closes. None opens the repo. |
| `gl` | The same picker, even with one link |
| `gR` | The repo on GitHub (a session in several repos asks which) |

![gB on a session with three PRs and two issues](../images/shots/sessions/links-picker.png)

In the other views `gB` opens the item under the cursor and `gR` its repo.

## Runs

A session's get it green and get it merged runs are the blocks on each PR card's heed row. Click one to read it: the
agent and the model it was asked to use (and the one it actually ran), how long it took, how it went, its tokens and
`≈` cost, its branches and its last screen. A running one opens its tab.

`zi` collapses and expands the inspector. It also gives way first when the window is narrow.
