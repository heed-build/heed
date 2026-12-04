---
description: How we work here, the notes heed keeps per repo from what you keep doing, and where agents read them.
---

# How we work here

When you do the same thing in several sessions of one repo, heed writes it down as a note for that repo. A note is
one sentence of context for an agent, such as how you answer a question agents keep asking, a point you make in
reviews, or a prompt you keep typing. Notes are not permissions: they never allow or block anything.

## The repo's How we work tab

Browse has a fourth tab on a repo, after Issues & PRs, Worktrees and Autopilot (`⇥` goes round the tabs and reaches it, so does `:notes`).

![How we work in a repo: the setting, the notes, what is noticed, and what agents read](../images/shots/sessions/how-we-work.png)

- The top row sets whether heed adds notes by itself, and after how many sessions (`+` and `-`, `t` turns it off).
- Each note says when heed added it and why, or that you wrote it, who reads it (all agents or Claude only), and has a
  switch. Switched off, a note stays on the page and no agent reads it (`space`). `e` or `↩` edits it, `a` writes a
  new one, `dd` removes it.
- Under the notes, "Noticed, not added yet" lists what heed has seen and how close it is to the number. `A` (or
  `↩`) adds one now.
- On the right, exactly what agents read, and how each kind of agent gets it.

![A note's sheet: the sentence, where it is read, who reads it, where it came from](../images/shots/sessions/how-we-work-edit.png)

The sheet opens with the sentence in INSERT, so you type at once: `⎋` stops typing, `↩` saves and closes. Then `e` reads
the note in every agent and `c` in Claude only, `+` lists the org's other repos (`1` to `9` read the note in each), and
`x` removes it.

### When heed adds one

Heed says so in the right rail of the session it saw it in: a card, "Added to how we work here", with the note and how
many sessions it was seen in. There is nothing to approve. `ze` edits it, `zu` takes it back, `zN` hides the card, and
`zn` opens the repo's tab. The card stays for two days or until you hide it.

![The right rail's card for a note heed added](../images/shots/sessions/how-we-work-added.png)

## What counts

Only your own actions create a note: your answers to an agent's questions, the comments you write in reviews, and the
prompts you type. Text other people wrote, in a pull request, an issue or a comment, never does. Heed adds a note once
it has seen the same thing in 3 different sessions of the repo.

`[notes] after_sessions` changes the number, from 2 to 20. `[notes] auto_add = false` stops heed adding notes by
itself: it keeps count of what it noticed, and you add the ones you want. Both are in Settings under Worktrees, How we
work here.

Removing a note removes it for good: heed does not add the same pattern again.

## Where agents read them

Nothing goes into the repo. Heed keeps the notes in its own folder, `~/Library/Application Support/Heed/notes`.

- **Claude** reads `CLAUDE.local.md` in each worktree. Heed adds it to the repo's `.git/info/exclude`, so git never
  sees it. When the repo has an `AGENTS.md` and no `CLAUDE.md`, a file heed creates starts with `@AGENTS.md`, because a
  local file otherwise stops Claude reading `AGENTS.md`. Heed rewrites only the block between its own marker lines;
  anything else you keep in the file stays. A `CLAUDE.local.md` that git tracks is left alone.
- **Other agents** are told the notes meant for every agent in their instructions when a session starts.

A note can be for every agent or for Claude only. A Claude-only note is not sent to the others.

Heed writes the file when a session's worktree is made, and again in every worktree of a session in the repo when you
change a note. Worktrees made some other way (a Browse run's, a swarm worker's) are not covered yet. Agents that run
on a host are not covered either: delivery is for this Mac.

Heed hears what you type and answer from the agent's own hooks. What heed itself typed to an agent (a continue, a
handoff, a helper's message) is never taken for yours.
