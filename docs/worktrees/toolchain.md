---
description: What heed does to get a repo's worktrees ready for an agent, namely trust once, install tools once, install packages in each worktree, and the card that shows it.
---

# Toolchain

A new worktree is not ready for an agent until the repo's tools exist and its dependencies are installed. Heed does that
in three steps, in the order they have to happen, and splits them by what is shared:

| Step | Where | How often | Why |
|---|---|---|---|
| **Trust** the config | the repo's main checkout | once per repo | mise's documentation says trusting a config in the main checkout also trusts the same path in its worktrees |
| **Install tools** (`mise install`) | the main checkout | once per repo | mise keeps tools in one shared directory, so every worktree has them |
| **Install packages** (`pnpm install`, `dotnet restore`) | each new worktree | every worktree | dependencies such as `node_modules` are not shared |

Nothing here needs configuring. Heed reads the repo's main checkout, and what it finds sets the steps: a mise config
adds trust and tools, a lockfile or solution adds the package install.

## The first session

The first agent in a worktree waits behind one calm card in its pane: the steps and their state, no terminal output.
Later worktrees of the repo skip what is done.

![Getting a worktree ready: each step with its state](../images/shots/toolchain/first-run.png)

The command and its output are behind **Show output**. The agent starts when the steps end.

**A failed step never blocks the agent.** The agent starts anyway and is told which step did not run (the command and
how it ended, never the output), so it can say so instead of failing on a missing package. A strip stays over the top of
its pane, never over the agent, saying what went wrong in plain words (`No internet connection. Packages need the
network.`, a command not found, permission denied, a refused login, a full disk) with the first meaningful line, **Show
output** for the rest, **Retry**, and **Continue without packages** to close it. After an offline failure heed retries
once, quietly, when the network returns. `r` retries, `s` shows the output, `⎋` closes the strip.

**Nothing waits for ever.** **Start now** (`↩`; `n` does the same) skips what is left and starts the agent, told what did
not run. After 30 seconds without a step starting or ending the card says it is taking a while, and after 90 seconds the
agent starts by itself. Repos with `install_per_worktree` on no longer get a setup proposal to review: the card installs
what it detects.

![A failed step: amber, with Show output and Retry; the agent starts anyway](../images/shots/toolchain/failed.png)

A repo that did not come through Add or clone, or whose mise config later adds `[env]` or hooks, asks for trust as the
first step instead:

![Trust this repo's setup: the same words as Add repo's switches](../images/shots/toolchain/trust-first-run.png)

`y` (or `↩`) trusts and goes on; `n` continues without, with your own tools instead of the repo's, and the agent is told
the config was left untrusted. A repo you continue without is not asked again until its config changes what it sets.
`[worktrees] offer_trust = false` stops heed asking and trusting for you.

A session on a [host](../hosts/index.md), a chat, and a worktree made again for a reopened session keep the older way: the
repo's setup commands run in the pane before the agent. The card is for sessions on this Mac.

## The repo's page

`T` on the Worktrees tab (the wrench in the repo's header, `:repo.toolchain`) opens the repo's Toolchain page, and again
leaves it. It lists what heed found, the three steps with their state, and the repo's tasks by source:

![A repo's Toolchain page: found, the steps, the tasks](../images/shots/toolchain/repo-page.png)

The package install has the one switch there, **Settings › Worktrees › Install packages in each new worktree**:

```toml
[worktrees]
install_per_worktree = true   # false: no detected package install in new worktrees
```

A repo's own `setup` list (see [Setting up new worktrees](setup.md)) always runs, as the card's last step, whatever the
switch says: those are commands you wrote.

## What mise does here

These were checked against a real mise (2026.9), because its documentation does not say:

- `mise trust --show` exits 0 and prints `<dir>: trusted` or `<dir>: untrusted`; in paranoid mode it names the config
  file instead.
- A command that loads an untrusted config with `[env]` (`mise env`, `mise exec`) exits 1 with "not trusted"; `mise
  install` on it does not fail, it ignores the config and installs nothing.
- `MISE_YES=1` does trust a config, and keeps it trusted afterwards. Heed never sets it: trust is only what you answered.
- Trusting the main checkout covers its existing and new worktrees. With `MISE_PARANOID=1` it does not, so heed checks
  each new worktree and trusts its own path too when it must.
