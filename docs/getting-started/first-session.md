---
description: A first session from start to finish, from a sentence to a merged pull request.
---

# Your first session

This walks through one task from start to finish. Each step links to the page that covers it in full.

## 1. Describe the task

Press `o` and describe what you want done. Heed guesses the repo from your words and recent sessions, names a branch
from the first word (`Fix …` becomes `fix/…`), and shows the command it will run. `⌘↩` starts it.

![The Start work dialog with a prompt typed, docs-toolkit guessed, and the branch named fix/broken-anchors-redirect-pages](../images/shots/getting-started/first-session-1-start.png)

Heed makes a git worktree for the branch, opens a session for it, and starts the agent on your prompt.
More in [Start work](../start-work/index.md).

## 2. The agent works

The session's agent runs in a real terminal. Its state, here **working**, comes from the agent itself through hooks,
and sorts the session in the sidebar.

![A working session's panes: the agent's output in the left pane, marked working, and a shell beside it](../images/shots/getting-started/first-session-2-working.png)

## 3. It needs you

When an agent wants permission or asks a question, its session moves up under **Needs you**, and the Dock and the
menu bar show how many are waiting. `ga` jumps to the next one.

![A blocked session: the agent asks permission to run dotnet publish](../images/shots/getting-started/first-session-3-blocked.png)

## 4. Answer it

Press `i` to type into the agent: the pane taking your keys gets a white border. Answer, then `⇧⎋` to give the
keyboard back to Heed. More in [Typing into agents](../sessions/typing-into-agents.md).

![The agent pane taking your keys, outlined white, with a shell beside it](../images/shots/getting-started/first-session-4-insert.png)

## 5. Review feedback goes back to the agent

When the agent opens a pull request, the session tracks it. Its review threads show in the diff (`go`), each under
the line it is about: pick the ones the agent should answer and they go back to it when it is idle. More in
[Review threads](../diff/reviewing.md#review-threads);
[Autopilot](../autopilot/index.md) (`gw`) shows what heed can do with them on its own, and where that is on.

![The PR in the diff: the first review thread under its line, with Send to the agent and Skip](../images/shots/getting-started/first-session-5-feedback.png)

## 6. Done

When the PR is merged, the session moves to History, in Insights (`gh`, then `H`), with its outcome. Its prompt, its
story and its agent session stay there, ready to reopen. More in [Insights](../insights/index.md).

![History: closed sessions grouped by day, each with its PR, agent, time and outcome](../images/shots/getting-started/first-session-6-history.png)

**Next:** let heed take the routine steps. [Autopilot](../autopilot/index.md) gets PRs green and merges them by your
rules. A [goal](../goals/index.md) holds work that takes more than one session.
