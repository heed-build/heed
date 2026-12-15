---
description: Where Heed keeps its configuration, cache and other files.
---

# Files and locations

| Path | |
|---|---|
| `~/.config/heed/config.toml` | Configuration (or under `$XDG_CONFIG_HOME`) |
| `~/Library/Application Support/Heed/domain.json` | Sessions, worktrees, repos and layouts, cached for a fast start. Small, and written when one of them changes (an agent's next tool call at most once a minute). `domain.previous.json` is the last launch's copy; a cache that does not read is set aside as `domain.unreadable-<time>.json` |
| `~/Library/Application Support/Heed/domain.background.json` | The last GitHub sync, the pull request details and feedback read from it, the pilot's log, merge queue runs and saved work. Most of the bytes, so it is written at most every two minutes and at quit. A file that does not read is set aside as `domain.background.unreadable-<time>.json` and the next sync fills it again |
| `~/Library/Application Support/Heed/heed.sqlite` | The event log (what happened to each session: states, PRs, worktrees, its timeline, its notifications), history (closed sessions), the [ledger](../insights/ledger.md) and, in `ledger_versions`, every [version](../insights/ledger.md#versions) of each entry (append-only, all kept), the [Start work outcomes](../agents/screen-snapshots.md#start-work-outcomes) smart guesses learn from and, when you turn them on, [screen snapshots](../agents/screen-snapshots.md). Kept apart from `domain.json`, so a cache that does not read does not hide history |
| `~/Library/Application Support/Heed/goals.sqlite` | [Goals](../goals/index.md): every goal and its `GOAL.md` versions, what is on it, its items and their evidence, reviews, evaluations, the decisions heed made about where work belongs, and the [GitHub mirror](../goals/github.md)'s state. A goal is archived first; only an archived goal can be deleted for good |
| `~/Library/Application Support/Heed/goals/<goal>/GOAL.md` | The goal's current `GOAL.md`, for you and its agents to read; `links.json` beside it lists what is on the goal |
| `~/Library/Application Support/Heed/goals/<goal>/personas` | The goal's [personas](../personas/goal-panels.md), one `<name>.md` each; heed writes a file once, then it is yours |
| `~/Library/Application Support/Heed/goals/attach.rules` | The rules for [where work goes](../goals/attach.md#it-learns-from-you): heed adds a line for each correction, and you can edit it |
| `~/Library/Application Support/Heed/personas` | The shared library of personas (`L` copies one in, `:persona.use` copies one onto a goal) |
| `~/Library/Application Support/Heed/plugin` | heed's claude plugin with the [`heed-goal` skill](../goals/cli.md#the-heed-goal-skill), passed with `--plugin-dir` to claude sessions on a goal; rewritten when Heed updates |
| `~/Library/Application Support/Heed/log.sqlite` | The call log: commands Heed ran and its GitHub calls, with how long each took and how it ended; never environment variables. Pruned per `[log]` |
| `~/Library/Application Support/Heed/telemetry.sqlite` | The agents' own [OpenTelemetry](../insights/opentelemetry.md): spans, prompts and usage samples as the receiver read them. Pruned per `[telemetry]` |
| `~/Library/Application Support/Heed/chats` | The scratch folders of [chats](../sessions/chats.md) started without a folder; with cleanup on, cleanup removes a closed chat's 30 days after it closed |
| `~/Library/Application Support/Heed/ghostty-panes.conf` | The few terminal settings Heed sets for its panes |
| `~/Library/Application Support/Heed/heed.log` | Heed's own log (`heed.log.1` is the one before): launch, quit, sleep and wake, memory pressure, signals, and a line a minute with the memory Heed uses and what it wrote to `domain.json`. Rolls over at 512 KB. The same lines go to the unified log, subsystem `build.heed.app` |
| `~/Library/Application Support/Heed/run.json` | Whether the last run quit cleanly. The next launch says in `heed.log` when it did not |
| `~/Library/Application Support/Heed/diagnostics/` | Crash, hang, CPU and disk-write reports macOS hands to Heed (MetricKit), as JSON |
| `~/Library/Application Support/Heed/heed.sock` | The socket hooks report to |
| `~/Library/Application Support/Heed/control.sock` | The [control socket](cli.md#the-control-socket) other apps, scripts and `heed goal` talk to Heed through |
| `~/Library/Application Support/Heed/hooks.spool` | What hooks reported while Heed was not running; read and emptied on launch |
| `~/Library/Application Support/Heed/claude-hooks.json` | The hook settings passed to claude per run |
| `~/Library/Application Support/Heed/heed-pi.js` | The extension passed to pi |
| `~/Library/Application Support/Heed/heed-opencode.js` | The plugin passed to opencode |
| `~/Library/Caches/Heed/avatars` | Org avatars |
| `~/Library/Caches/Heed/ssh` | The sockets of the shared ssh connections to [hosts](../hosts/index.md) |
| `refs/heed/archive/<branch>` | In a repo: the work of a worktree Heed removed, and its uncommitted changes as `<branch>-wip` (see [Removing](../worktrees/removing.md#saved-first)) |
| `heed/review/<goal>-<reviewer>`, `heed/spawn/<goal>/<item>` | In a repo: the branch of a goal's [reviewer](../goals/reviewers.md#how-a-reviewer-runs), removed with its worktree when it ends, and of a [background run](../goals/cli.md#work-and-reviews) on an item, kept for you to open, push or throw away |
| `~/.heed` | On a host: the hook, the agents' hook files, zmx's sessions, `events.log` and chats' scratch folders. Heed writes nowhere else there (see [Sessions on a host](../hosts/sessions.md#sessions-on-a-host)) |
| `<worktree>/.cursor/hooks.json` | cursor's hooks, in worktrees Heed creates; excluded from git |

Heed once kept what Attention showed in `attention.sqlite` (and its `-wal` and `-shm`) beside `domain.json`. Nothing reads
it now, so at launch Heed removes those three files if they are there, once, in the background, and logs one line. It
touches no other file.

Deleting the cache is safe: Heed rebuilds it from git and GitHub. Heed keeps no transcripts, only the agent's last
message in each session; agents keep their own.
