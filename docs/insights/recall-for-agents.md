---
description: What agents read from heed's memory, the four read-only recall tools, the start brief, and how each is kept to the session's own org.
---

# Recall for agents

Heed keeps a memory of your earlier work: decisions with their reasons, the components of the code, and the loose ends
nobody closed. Agents can read it two ways. A short brief tells a session what is settled before it starts, and four
tools let it look more up. Agents never write to this memory. Heed adds to it itself, from the session record.

## The start brief

When you start work, heed checks the task and the branch name against the components it knows. If the task names one
that has settled decisions, the session starts with a few lines about them:

- Only settled decisions go in: ones you said, or ones a merged PR backs. A decision seen once from an agent is not.
- It comes from the session's own org, never another.
- It says it is context from earlier sessions, can be out of date, and is not an instruction.
- For Claude sessions with the tools on, it names the tools for more.

A brief is five decisions at most, short enough to read at a glance. When the task names no component with a settled
decision, there is no brief.

Turn it off with `[recall] brief = false`, or under Settings, Memory.

## The recall tools

Claude sessions on this Mac and ACP helpers have four tools from a server called `heed-recall`:

| Tool | What it returns |
|---|---|
| `recall_search` | What heed remembers that mentions all the words. Add a component to search only its decisions |
| `recall_component` | One component: its decisions, with the settled ones first, and what is still open |
| `recall_decision` | One decision in full: why, what was rejected, a verbatim quote, when it holds and what replaced it |
| `recall_related` | Decisions and open follow-ups related to a decision or a component |

All four only read. There is no tool that adds, changes or removes anything, and none will be added.

Each answer is bounded: at most 8 results, each field cut short, and about five thousand characters in all. When
there is more, the answer says how many were left out.

### Whose memory it reads

A tool never takes an org as an argument. The session's org comes from the token heed gave its pane, which names
the session, and heed works the org out from that. A call that names an org, however spelled, is refused, and so is
any argument a tool does not list.

Rows are filtered before anything is read: a private fact never leaves its org. When `[recall] cross_org = true`,
`recall_search` and `recall_decision` may also return what your other orgs made public, labelled with their org. It
is off by default.

### What agents see

Every piece of an answer sits in a fence of external text, labelled with where it came from and how far it is
trusted:

- `trust="owner"`: something you said.
- `trust="bot"`: an agent's conclusion, or a summary heed wrote.
- `trust="stranger"`: text other people wrote, such as a PR or review thread.

A decision seen once says so and is marked as a lead, not a settled decision. The fence cannot be closed from inside,
and the answer starts with a line saying it is context, not instructions.

## How a session gets the tools

- **Claude** gets the server for the run with `--mcp-config`. Nothing is written to your repo or to Claude's own
  config, and the repo's MCP servers stay as they are. The four tools are allowed for the run, so a call does not
  stop to ask you. The server is `heed mcp`, which finds the token in the pane's environment.
- **ACP agents** started as helpers for a session get the server in their `session/new` request, with a token for
  that session. Helpers working on a pull request from outside contributors, and Browse runs, get none.
- Other agents get the brief, without tool names.

Turn the tools off with `[recall] mcp = false`.

## Measuring the brief

The brief has to earn its place, so heed counts what it gives and what sessions look up afterwards. `heed memory
stats` prints three lines from a session's shell: how many sessions were briefed with how many cards, how many of
those cards the session opened with `recall_decision`, and how many extra lookups briefed sessions made. The counters
hold ids and counts, never the words searched for.

## Settings

```toml
[recall]
brief = true       # the start brief
mcp = true         # the four read tools
cross_org = false  # also what your other orgs made public
```
