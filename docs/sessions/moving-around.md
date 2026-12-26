---
description: Moving between sessions with j, k, counts, pins and the attention jump.
---

# Moving around

Moving between sessions works like moving in vim.

| Key | Moves to |
|---|---|
| `j` / `k` | The next / previous session (also `↓` / `↑`) |
| `gg` / `G` | The first / last session |
| `3j` | Three sessions down: a count repeats any move |
| `ga` | The next session that needs you (blocked or asking) |
| `''` | The session you were on before |
| `⌃⇥` / `⌃⇧⇥` | Back through the sessions in the order you used them, and the other way: see below |
| `'1` … `'9` | Pinned session 1 to 9 |

![After 2j: the cursor two rows down, the numbers counting from it](../images/shots/sessions/moving.png)

Clicking a session selects it too. [Hints](../keyboard/hints.md) (`f`) jump to any session by its id, or to a pane by label.

`ga` is the key to remember: it always takes you to whoever is waiting, wherever you are.

![After ga: the blocked session, first in line](../images/shots/sessions/attention.png)

## ⌃Tab: the sessions you used last

`⌃⇥` goes to the session you used before this one, from any view and while a terminal has the keys, so two taps of it
toggle between the two you work in. Hold `⌃` and tap `⇥` again to walk further back: a list of the sessions, the last
used first, opens over the window with the one you are on sunken, and letting go of `⌃` goes there. `⌃⇧⇥` walks the other
way (the first press starts at the session you used longest ago), and `⎋` stays where you are. Nothing is selected while
you walk, so the order is not disturbed until you let go.

A session is used when it is the one shown, so the order is the same one the collapsed sidebar rail lists. From INSERT you
land in the session's agent pane, still typing. Terminals do not get `⌃⇥` (programs that read it, such as editors that
switch buffers with it, never see it); the tabs of one session are `gt` / `gT`. The commands are `session.mru.next` and
`session.mru.prev`, they are in the Window menu, and either can be bound to other keys.

In a narrow window (under 760 points) the same order is behind the pill in the title bar: rest the pointer on it and the
sessions you used last are listed under it. See [the session pill](../zen/index.md#the-session-pill).

## Session ids

Sessions are renamed by their summary and move between groups as their state changes, so nothing about a row is a stable
handle. Every session gets a two-letter id that is.

- It sits at the right of the row, under the age, as a quiet chip that is always there, and at the start of the status
  card's crumb for the session under the cursor.
- heed gives it when the session starts and stores it with the session. A rename, a regroup, a reorder and a restart
  never change it. Sessions that were already there when ids arrived got theirs, the oldest first.
- Ids are unique among your sessions. One that belonged to a session closed in the last two weeks is not handed out
  again, so an id you remember does not point at a stranger.
- No id starts with `g`, the first key of every view (`gs`, `gb`, `gG`), so a typed id and a typed view key never mean
  the same thing.

`F` lights every id. Type the first letter and the ids it does not start dim; the second letter jumps there, wherever the
session is in the list, and opens its group if it was folded. `:go ka` does the same from the [command
line](../keyboard/command-line.md).
