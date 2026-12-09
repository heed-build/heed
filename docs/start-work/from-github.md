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

## From someone heed does not trust

The pull request or issue may be an [external contributor's](../github/browse.md#external-contributors): someone who
cannot write to the repo, a pull request from a fork, an author heed cannot read. Wherever it comes from (Browse, the PR
reader, a link in the prompt), the new session runs none of heed's setup, and the form says so before you start:

![The Start work form under a prompt that links a first-time contributor's pull request](../images/shots/start-work/external-linked.png)

The notice follows the links in the prompt as you type. Once the session runs, the card over its agent lists what was
skipped, with **Run anyway…** (it asks first). A link heed has not read the author of yet is read when you start, for a few
seconds at most; if GitHub does not answer it counts as external.

### What heed checks out for a pull request

A Start work session is made from the repo's **default branch** (or the base you chose), in a new worktree on a new
branch. heed does not check out the pull request's head: the prompt names the pull request, and the agent brings it in
itself (`gh pr checkout`, a fetch of `refs/pull/<n>/head`). So:

- For an external pull request, heed never puts the contributor's head in a worktree it sets up. Its own setup is skipped
  all the same, because the agent is about to bring the head in, and what heed installed first would be installed for it.
- heed cannot police the agent in your own session. The prompt carries heed's notes about external work, and nothing was
  installed, but the agent can still run whatever you let it. A run in Browse is different: its agent is held to Chat and
  refused the commands that run repo code.
- A session that has the contributor's branch checked out, and is closed, would make a worktree from that branch when you
  reopen it. heed remembers where the session started and does not run the setup then either.

## Onto a running session

- `gU` tracks a PR by URL in the current session. See [Tracking PRs](../github/tracking-prs.md).
- `gI` links an issue to the current session: type its URL, or copy it first. `:issue.remove` takes it off again.
