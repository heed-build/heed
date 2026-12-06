---
description: Which pull requests a session tracks, and how to add one.
---

# Tracking PRs

A session tracks the PRs that are part of its work. A tracked PR shows in the session's sidebar row ("2 PR"), the
[inspector](../sessions/inspector.md), [Autopilot's Now](../autopilot/index.md#running-now-and-stalled) and the
[diff](../diff/reviewing.md#review-threads), where its review threads are. The session's timeline says why heed tracks each one.

A tracked PR is also what [get it green and get it merged](../autopilot/green-and-merged.md) act on. A
[chat](../sessions/chats.md) has no repo, so it tracks no PRs.

Every sync, heed fetches your open PRs. A tracked PR that is not in that list, because someone else opened it, heed fetches on its own, so the session keeps showing it.

## How a session picks them up

- **Its branches.** A PR opened from one of the session's branches, in one of its repos. The session follows its
  worktrees from branch to branch: merge the first PR, `git switch -c next` in the same worktree, and a PR from `next`
  is the session's too (the timeline says "now on next").
- **What its agent opened.** When the agent opens a PR (`gh pr create`, or a GitHub MCP `create_pull_request`), its
  hooks tell Heed at once, in any repo, so a companion change elsewhere is tracked without a sync. Only an opened PR
  counts: one the agent reads or links to is not. See [Hooks](../agents/hooks.md).
- **What links back.** A PR that mentions one the session tracks (GitHub's cross-reference), when it is yours, open,
  and newer than the session. Someone else's PR that mentions it is listed in the PR [reader](reading.md#pull-requests) under *Also mentions it*,
  with the `:pr.track` to add it.
- **By hand.** `gU`, or `heed pr add <url>` from inside a pane. See [The heed CLI](../reference/cli.md).

## One PR, one session

A PR is tracked by one session at a time, and its checks, review and threads are one record kept for the PR, so it reads
the same wherever it shows. Two sessions on one worktree (one resumed, imported or started on the PR's branch) both
match its branch, and a session that tracks one PR of a stack takes the others that mention it. Neither duplicates a card:

- The session whose worktree is **on the PR's branch now** tracks it. Failing that, the session that already tracks it
  keeps it, and then the most recently active one.
- The others stop tracking it, and the timeline says which session has it ("PR r#7 is tracked by …"). No rule adds it back.
- A PR that mentions one the session tracks is not taken when another session tracks it or is on its branch. The
  [reader](reading.md#pull-requests) lists it under *Also mentions it*.
- Doing it by hand moves it: `gU` or `heed pr add` in a session, or the agent that opened the PR, makes that session the
  tracker, and the one that had it lets go.

![The session's Pull requests in the inspector: each tracked PR with its checks and review](../images/shots/sessions/inspector-prs.png)

| Key | |
|---|---|
| `gU` | Track a pull request by URL (or `:pr.track <url>`) |
| `:pr.untrack [url]` | Stop tracking one: the open PR, or the session's only one. No rule adds it back |
| `gS` | From a pull request, jump to its session |

![The command line with :track and a PR's URL typed](../images/shots/github/track-command.png)
