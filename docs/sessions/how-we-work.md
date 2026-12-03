---
description: How we work here, the notes heed keeps per repo from what you keep doing, and where agents read them.
---

# How we work here

When you do the same thing in several sessions of one repo, heed writes it down as a note for that repo. A note is
one sentence of context for an agent, such as how you answer a question agents keep asking, a point you make in
reviews, or a prompt you keep typing. Notes are not permissions: they never allow or block anything.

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
