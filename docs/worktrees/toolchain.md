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

## Work from an external contributor

A session started in Browse from an item that [heed does not trust](../github/browse.md#external-contributors) (a
stranger's issue or pull request, a fork's, an unlisted bot's) gets none of this. Trust, tools, packages and the repo's own
`setup` commands are all **skipped**, `.worktreeinclude` files are not copied, and the agent starts at once, told that
nothing was installed and not to install. A strip over its pane lists each step as *Skipped: from an external
contributor*:

![Each step skipped, with Run anyway… and Close](../images/shots/worktrees/toolchain-external-skipped.png)

**Run anyway…** (`a`) asks first (*This runs the repository's install and setup commands on code written by @x.
Continue?*), and the default is skipped. Yes runs the steps as above, in the same session, and copies the
`.worktreeinclude` files; the agent is not told again, so say so if it matters. This is per session: it does not change
what heed remembers about the repo's trust, and the next session started from external work is skipped again.

### Wherever the work comes from

The rule is not Browse's alone. Whatever starts a session, [one check](../github/browse.md#external-contributors) decides
whether its work is an external contributor's, and the setup above is skipped the same way: from Browse, from the PR
reader's `S`, from a link in the Start work prompt (the form says so before you start), from a goal's worker on an
external task, and from the Evaluations friction fix. An author heed cannot read counts as external.

heed keeps where a session started with it (the row in the rail says `external`, and its inspector says so). A
**reopened** session whose worktree is made again is not set up either, the timeline says why, and its task list does not
read `mise tasks` or `make` (reading them runs the repo's own files). A session with no such record behaves as it always
did.

A session that comes back as **reopened** (`R` in History) from external work gets the same strip over its resumed
agent, with the steps skipped and **Run anyway…** to choose; a session of your own work gets none, as before.

**Tasks are off for it.** Run a task (`!`), the Run control in the title bar, `g!` and the pinned task tabs would each run
a command the repository defines, so for a session that started from external work they are off, with the reason: the
title bar's control reads *Run · held back* (hover for why), `!` says it in the status line, and a pinned task does not open
as a tab in the new session. Open the folder in your own terminal if you have read the scripts.

**Skipped** here means everything heed's bootstrap would run in the worktree: trusting the config, installing tools,
installing packages, the repo's own `setup` commands, copying `.worktreeinclude` files, and the two task lists that
evaluate the repo (`mise tasks ls`, `make -pRrq`). Reading `package.json` scripts, a Justfile or a Taskfile only reads
text, and is unchanged.

heed's Start work worktree is made from the repo's default branch, not from the pull request's head, so its own setup
would run the maintainers' code. It is skipped all the same: the agent in the session is about to bring the pull
request in (`gh pr checkout`, a fetch), and installing for it first is how a contributor's code gets run. See
[From GitHub](../start-work/from-github.md#what-heed-checks-out-for-a-pull-request).

## A repo that is not cloned yet

Start work on a repo that is not on this Mac does not wait for a clone in the dialog. The session opens at once, in a
folder that exists (the clone's own folder, once it is made, else the nearest one above it), and the same card begins
with the steps in front of the ones above:

| Step | What it does |
|---|---|
| **Clone** `org/name` into `~/Projects` | `gh repo clone`, so gh's own protocol and sign-in apply. The percentage is git's own progress; its lines are behind **Show output**. A checkout of that repo already at the destination is simply adopted ("already here"); anything else there is refused, never written into. |
| **Worktree** `branch` | Made as soon as its own clone is there. |
| Trust, Install tools, Packages | As above, read from the checkout once it is cloned, so they appear after the clone. |

The agent is not started until the worktree exists, and the pane's folder moves there. Several uncloned repos in one
session each get their own Clone step, two running at a time; a repo's worktree waits for its own clone and for no other.
When a clone is done the repo joins Repos and Browse's checkouts, exactly as an [Add or clone](repos.md#add-or-clone)
does; the `[worktrees] after_add` follow-up is not run for it, because the session's own steps are the setup.

![A clone under way: 43%, the worktree and the agent waiting](../images/shots/worktrees/clone-step-running.png)

A clone that fails (not found, no access, a login gh refuses, no network, a full disk, a folder in the way) turns amber
with the reason in plain words, **Retry**, **Change folder…** (`e`: clone into another folder) and **Cancel session**
(`C`: the session goes, and so does the clone folder heed made for it). The rest of the session carries on meanwhile, and the
failure also lands in the message log.

![A failed clone: amber, with Retry, Change folder and Cancel session](../images/shots/worktrees/clone-step-failed.png)

Closing or deleting the session while it clones, or quitting heed, stops git (and what git started) and removes the
partial folder. Heed only ever removes a folder it made for the clone: one that was there before the clone started is
left (an empty one is emptied of what the clone put in it), and so is a repo that finished cloning.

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
