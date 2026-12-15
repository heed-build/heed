---
description: "Long-running work: goals that sessions, chats and PRs belong to, each with a GOAL.md every agent on it reads first."
---

# Goals

A goal holds work that outlives one session, and heed splits it across your agents. A goal is a feature, a migration or a cleanup. Sessions, chats and their PRs belong to
it, and its `GOAL.md` says what the goal is, what it is not, when it is done, what is still open and what was decided.
`gG` (or `:goals`) opens Goals.

![Goals: the goals on the left, the one under the cursor on the right](../images/shots/goals/goals.png)

## A new goal, step by step

`n` in Goals makes a goal and walks it through the new-goal wizard in three stages: talk the plan through, say what done
looks like, set [how it gets done](go.md). [Your first goal](first-goal.md) walks through it. Once it went, the goal opens on
[its page](#a-running-goals-page): the lead's chat and a rail of what is at work. A goal made another way (`:goal.new` with a title, or from a session) opens on a page that
offers to plan it, and `:goal.wizard` walks it through the wizard whenever you like.

heed says what to do next from what is true of the goal, never from a click:

1. **Sharpen it** (`w`). A model suggests what the goal is and what it is not; each suggestion waits in `GOAL.md` for
   your yes (`y`) or no (`n`). Done once you have answered them, or when `GOAL.md` already says what the goal is
   and is not.
2. **Say when it is done** (`e` edits `GOAL.md`). Done once **Done when** has a line. These lines are what evidence
   checks off and what the confidence ring counts.
3. **Add the work** (`:goal.plan` asks the planner). Done once the goal has an item.
4. **Choose the quality bars** (`:goal.bars.accept`). heed works out bars from `GOAL.md`, but the step waits for you:
   done once you said they are right or pinned one (`:goal.bar`). If heed moves them after that, it asks you to look
   again.
5. **Mirror it to GitHub** (`M`), optional: it is listed but never the next step.
6. **Start the work** (`:swarm.start`, which opens the wizard). Done once a session, chat or run is on the goal, or it
   has a run.

The goal's row in the list says its next step too.

## A running goal's page

A goal that is running opens on its **Lead** page. The header holds the page's three pages as one group of buttons, **Lead**,
**Board** and **Plan**, each with its key; the state sits at the right (`running · 3 agents · 7h`) with an amber
`N need you` chip when something waits, which takes you to the card. The title is under them, whole. There is no
breadcrumb and no tab strip: GOAL.md, Personas, Evaluations and Unassigned are commands (`E` `P` `X` `U`), and `E`
again comes back.

- **Lead** (`L`) is the [lead's chat](running/lead.md) with the goal's rail beside it: Working on, the Plan card (hover
  for the whole outline), How close and the goal's pull requests, and the dock with Add a task, Change pace, `GOAL.md`
  and Pause.
- **Board** (`B`) is who does what: each agent a lane against time, a now line, parts filling as they work, and the
  parts listed as Working, Planned and Done under it.
- **Plan** (`S`) is the plan by phase with the lead's questions, its versions and the steering log
  ([Swarms](running/index.md)).

A goal that stalled, failed, is paused or is done says so on the Lead page, in the lead's place, and offers what fits:
retry the part that stopped, restart the lead, resume, open the summary, close the goal.

How close the goal is sits in the rail: the ring, each quality bar against its score and each done-when line with its
evidence; the reviewers behind the bars are [Reviewers](reviewers.md), a command now (`:review.recheck`,
`:reviewer.spawn`) and not a pane.

## The list

The list is the rail on the left, built like the Sessions list: a filter field with `+` (a new goal) and the fold
button, one bar of controls, then the goals in groups by state.

![The list in all eight states: the groups, each goal's state, parts done and confidence](../images/shots/goals/rail.png)

A goal's state is one of eight, worked out from what is true of it, never set by hand, and drawn in the glyph column:

| State | Glyph | When |
|---|---|---|
| **Needs you** | A pulsing amber dot | A question, a limit, a plan change or a PR to merge waits for you |
| **Running** | The working glyph | Its agents are at work |
| **Planning** | A dashed ring | The wizard has not started the work yet |
| **Stalled** | An amber triangle | Nothing moved for an hour while work remains |
| **Failed** | A red cross | It stopped, or its lead was lost, with the done-when unmet |
| **Paused** | Two bars | You paused it |
| **Done** | A green check | Every done-when line is met |
| **Archived** | A box | You archived it |

Each row is the title, one line that says why (`a question`, `quiet 74 min`, `3 parts left`), the parts done of all and
the confidence ring: how many done-when criteria are met and how close the reviewers are to the quality bars
([Quality bars](quality.md)). The ring is empty until something scored the goal. Hover a row for the glance, which opens
beside the list: the parts as a bar, what waits, the repo and the last activity.

The bar under the filter field has four cells; a click takes the next value of one (`zG` `zO` `zF` `zR` do the same by
key), and a cell off its default is tinted. **Group** is Status, Repo or None; **Sort** is Recent, Progress or Name;
**Filter** is All, Needs you or Running. The last cell switches between quiet rows (two lines) and dense rows (one).
`za` folds the group under the cursor to its count; `/` filters by text.

## A goal with no plan yet

A goal that has not been planned shows its one next step: **Plan it**, with a sentence on what planning does, and beside it what `GOAL.md` says. What the goal could have and has not yet (sessions on it, item sources, a GitHub mirror) is one line each, with the action that adds it; a line becomes a panel once there is something to put in it.

![A goal with no plan: plan it, and what GOAL.md says](../images/shots/goals/noplan.png)

## Deleting a goal

Deleting is the second step after archiving, and it cannot be undone. On a goal that is not archived, `D` says to archive it first. On an archived goal, `D` (also **Delete for good…** in the right-click menu, the Goals menu, and `:goal.delete`) asks first, naming the goal and what goes with it:

- Sessions, chats and PRs that were on the goal come off it and stay as unassigned work.
- `GOAL.md` with every version, the plan items and their evidence, the item sources, the swarm runs with their plan versions and the mirror's state are deleted, with the goal's folder.
- GitHub issues the mirror made are never deleted: heed does not delete on GitHub. The dialog names the issue and its sub-issues; close them there if you want them gone.

![An archived goal offers deleting it](../images/shots/goals/archived.png)

![The confirmation that D asks](../images/shots/goals/delete.png)

![The list, dense: one line a goal](../images/shots/goals/rail-dense.png)

![One group folded to a count](../images/shots/goals/rail-folded.png)

The fold button at the top shuts the rail to its glyph column, with a `!` on a goal that needs you, stalled or failed.

![The rail shut to its glyphs](../images/shots/goals/rail-shut.png)

| Key | |
|---|---|
| `j` `k` | Move through the goals |
| `⇥` | Move to what is on the goal, and back |
| `↩` | What is on the goal; on a session or chat, go there |
| `n` | New goal: a title and what it is |
| `E` | The goal's `GOAL.md` and its versions; again, the goal's page |
| `e` | Edit `GOAL.md` in place |
| `a` | Archive the goal; on an archived one, bring it back |
| `D` | Delete an archived goal for good, after a dialog that lists what goes ([Deleting a goal](#deleting-a-goal)) |
| `x` | Take the session or chat under the cursor off the goal |
| `L` `B` `S` | The running goal's Lead, Board and Plan; `B` and `S` again, the Lead ([Swarms](running/index.md)) |
| `w` | Ask a model to sharpen the goal; what it suggests waits in `GOAL.md` |
| `y` | Yes to the item source heed proposes for the goal ([Item sources](sources.md)) |
| `r` | Re-check: every reviewer the goal needs looks again |
| `P` | Who the goal needs ([Personas](../personas/goal-panels.md)); again, the goal's page |
| `X` | Stranger walks of the goal, their friction logs and scores ([Evaluations](evaluations.md)); again, the goal's page |
| `M` | Mirror the goal to GitHub for colleagues to follow; again, stop ([GitHub mirror](github.md)) |
| `T` | The goal's TL;DR: where it stands, what is settled and what is still open ([Your first goal](first-goal.md#tldr)) |
| `U` | Unassigned: how heed put new work on goals, and its asks ([How work finds its goal](attach.md)) |

The capitals that open a goal's pages, `E` `L` `B` `S` `P` `X` `U`, and `T` for the TL;DR, work the same from every page of Goals, and no
page uses one for anything else. On the Lead page the lowercase keys are its own: `a` adds a task, `s` changes the
pace, `p` pauses or resumes, `i` types to the lead, `1`...`9` answer a question. In Personas, Evaluations, Unassigned and the
Plan, a lowercase key acts on the thing under the cursor and means the same wherever it applies: `s` starts a session on
it, `c` a chat about it, `e` edits it, `x` drops it, `a` adds one (in a goal's plan), `r` does it again, and `y` and
`n` answer a change waiting for you.

The lowercase keys that act on the goal (`a` `x` `e` `w` `u` `r` `y`) work only on the list and in `GOAL.md`. Every
other page means its own thing by them or what they mean outside Goals, and never archives, detaches or edits the goal.

Everything here also takes the mouse: a click picks a goal, a double-click opens it, and a right-click offers what
the keys do.

## GOAL.md

![GOAL.md and its versions](../images/shots/goals/doc.png)

`GOAL.md` is a plain file in `~/Library/Application Support/Heed/goals/<goal>/`, next to `links.json` (what is on the
goal). Its sections are **Goal**, **Not the goal**, **Done when** (`- [x] criterion (evidence: …)`), **Open
questions** and **Decisions** (`- decision (source: …)`); sections of your own are kept as you wrote them.

A section that is missing or thin does not show blank: it shows the question it should answer, in a dashed box with
`w` and `e` beside it, and a done-when line nothing could check ("it feels better") is marked vague. An unfinished goal
looks unfinished.

![A new goal's GOAL.md](../images/shots/goals/doc-unfinished.png)

`e` edits it in place; `⎋` or `⌘S` saves it. Every save is a new version, listed on the right with what changed and
the lines it took out and put in. A click on **restore** (or `:goal.restore 2`) makes an older version current again,
as a new version, so nothing is lost. The work writes into `GOAL.md` too; see
[What the work suggests](items.md#what-the-work-suggests).

## Putting work on a goal

- On a session or chat: right-click › **Put on a goal…**, or `:goal.attach` and the goal (`⇥` completes). A session
  is on one goal at a time; attaching it to another moves it.
- **New goal from this session…** (right-click, or `:goal.new` in Sessions) starts the dialog with the session's title
  and prompt, and puts the session on the new goal.
- `:goal.detach`, or **Take off** in the inspector, takes it off.
- Most of the time you do none of this: heed puts new work on its goal itself, and asks with one key when it is
  unsure. See [How work finds its goal](attach.md).

![New goal from a session](../images/shots/goals/new.png)

A session on a goal carries the goal's name on its row, and the inspector shows the goal between the worktree and the
links. `'g` jumps from a session to its goal.

![A session's goal on its row](../images/shots/goals/session-chip.png)

![The goal in the inspector](../images/shots/goals/inspector.png)

## From a session

A session can grow past what it set out to do. heed notices when it has opened two PRs or more, works in a second repo
(its own or a PR's), or its agent says it found work it did not start ("that's a change in docs-website", "a separate
PR", "out of scope"). It does not interrupt you with a line about it: the work is yours to call a goal.

`gP` (or right-click › **Make it a goal…**, or Autopilot's Goals capability, which attaches work to goals on its own) shows what
the goal would be: its statement from the session's prompt, the session's merged PRs counted as its first parts, done, and what the
agent found, as planned parts. The session stays on the goal as its first part; nothing restarts.

![Make it a goal: the statement, the merged PR counted as the first part, what the agent found, and the buttons Open the plan step, Not now and Cancel](../images/shots/sessions/make-it-a-goal.png)

| Key | |
|---|---|
| `↩` or `⌘↩` | Ask the agent for a handoff, then make the goal and open its plan step |
| `s` | While it waits for the handoff: start without it |
| `x` | Not now: the popover goes for this session (`gP` still works) |
| `⎋` | Close (while it waits: cancel, nothing is made) |

### The handoff

The session's first prompt is as old as the session, and the plan step would start from it alone. So `↩` first asks the
session's agent for a **handoff**: a short markdown note with fixed headings, **Work** (what it is and its goal),
**Done** (with the PRs), **Decisions** (and why), **Open** (open or found and not started), **Risks** and **Next**
(the parts it would do next). The popover shows who heed is waiting for and the agent's live state:

![Make it a goal, waiting: Asking claude for a handoff, claude is working, gives up after 3 min, with Start without it and Cancel](../images/shots/sessions/make-it-a-goal-waiting.png)

heed asks the way it asks for anything else ([Messages to agents](../agents/messages.md)): through the agent's inbox
where it has one (Claude's), which holds the ask until the agent reads it, else typed into its pane, and then only
while the agent is idle or done and you are not typing there. A session you are typing in, or one that is working
with no inbox, is never typed into: the ask waits, and the popover says why. The agent hands the handoff back with
`heed goal handoff`, its markdown on standard input; heed reads it only while it is waiting and only from that
session's own pane. A handoff heed cannot read (no `Work` heading, nothing beside it) is refused with why, and the
agent can write it again.

Then the goal is made as before, from the handoff: its **Work** is the goal's statement, what it left **Open** is
what was found (planned parts), and the whole handoff is kept in `GOAL.md` as a **Handoff** section, so every agent
on the goal reads it. The plan step starts from it: a card above the conversation shows it, `e` opens `GOAL.md` to
edit it (the planner reads what you save on its next turn), and the [TL;DR](first-goal.md) says the goal started from
a handoff and how much was done and open.

![The Plan stage on a goal made with a handoff: its card above the planner's first question](../images/shots/goals/wizard-plan-handoff.png)

It never holds the goal up for long. Without a handoff the goal is made from the session's prompt, exactly as it
always was, with a note saying why:

- `s` (**Start without it**): you do not want to wait.
- Nothing came in `handoff_timeout` seconds (180): the note says the agent did not hand off in time, and what its last
  unreadable try was.
- The session has no agent pane running, its agent has exited, or it runs on another host: heed does not ask and says why.
- `handoff_timeout = 0`: heed never asks.

```toml
[goals]
handoff_timeout = 180
```

A chat, a session already on a goal and one you said not now for never show the line. A task that looks big before it
starts gets the same offer in [Start work](../start-work/sizing.md).

## Agents read the goal

When a session or chat on a goal starts or resumes, its agent is told which goal the work belongs to, to read the
goal's `GOAL.md` first and to keep to its **Not the goal** list, and how to keep the goal itself with `heed goal`:
claude through heed's `heed-goal` skill (a plugin loaded for the session only), codex through its developer
instructions. See [Agents keep the goal](cli.md). Turn it off with `tell_agents = false` under `[goals]` in
config.toml, or in Settings › Goals.

```toml
[goals]
tell_agents = true
```

## In this section

- [Your first goal](first-goal.md): the new-goal wizard, from the plan to what done looks like.
- [Getting it done](go.md): the sliders, the agent distribution and starting the work.
- [The Board](split.md): each agent a lane against time, the parts live while it builds.
- [Items](items.md): where items come from, and the stages evidence fills.
- [Item sources](sources.md): items from a GitHub query, one per PR or issue.
- [How work finds its goal](attach.md): sessions and chats put on their goal by themselves.
- [Quality bars](quality.md): how good each part must be, and when a goal is done.
- [Reviewers](reviewers.md): agents that score a goal's work without editing it.
- [Evaluations](evaluations.md): evaluators walk a goal's task as a stranger would.
- [Agents keep the goal](cli.md): `heed goal` for agents, and a goal's lead.
- [GitHub mirror](github.md): a goal followed on GitHub, one issue per item.
- [Lanes and runs (reference)](running/index.md): the machinery behind a goal worked by several agents.
- [Personas](../personas/index.md): the experts a goal's panel seats, and the personas that look in on sessions.

**Next:** [Personas](../personas/index.md).
