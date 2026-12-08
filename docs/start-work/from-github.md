---
description: Start a session from a PR or an issue, or add one to a running session.
---

# From GitHub

A PR or an issue can start a session in a few places. Each one fills Start work with a prompt, and you read the prompt
before anything starts.

## In Browse

[Browse](../github/browse.md) (`gb`) searches the issues and PRs of an org or a repo. Pick items with
`space` and press `s` to start one session for all of them (in every repo they are in), `S` for one session per repo, or `G` for a goal. On one
item, `F` Fix, `I` Implement, `C` Chat and `R` Review run an agent in a temporary worktree without going through Start
work, and `s` keeps the run as a session.

## In the readers

The [issue reader](../github/reading.md#issues) has the same `s` and `a`. The [PR reader](../github/reading.md#pull-requests)
has `S`, which starts a new session that continues the PR: the prompt names the PR and lists its review threads and
checks that are not resolved yet.

## By pasting a link

A PR or issue URL in the Start work prompt shows as a chip with its title. heed names the branch from that title, and
the new session tracks the PRs and lists the issues. See [Start work](index.md).

## Onto a running session

- `gU` tracks a PR by URL in the current session. See [Tracking PRs](../github/tracking-prs.md).
- `gI` links an issue to the current session: type its URL, or copy it first. `:issue.remove` takes it off again.
