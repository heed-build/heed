---
description: Selecting several rows, then acting on all of them.
---

# Selecting

`v` starts VISUAL: move to extend the selection from where you started, `space` to add or drop single rows, then act
on all of them at once.

![Three worktrees selected on the Worktrees tab](../images/shots/keyboard/visual.png)

| Key | |
|---|---|
| `j` `k` `gg` `G` | Extend the selection |
| `space` | Add or drop the row under the cursor |
| `d` | Remove the selected (asks first) |
| `m` | Pin the selected |
| `y` | Copy their paths |
| `o` | Open them (on Worktrees: their sessions, importing those without one) |
| `⎋` | Back to NORMAL |

In Browse, `space` picks items without VISUAL, for
[starting a session](../start-work/from-github.md) from several at once.

## On the Sessions list

`v` on a session starts with that row picked. Rows tint amber and show a check where the state glyph sits, in the
quiet and the dense list alike, and the segmented bar under the filter becomes a bar: how many are selected, then Pin,
Delete, a divider and a Done button (an x) that only leaves select mode. `j` and `k` extend from where you started; `space` or a click picks a row or drops it. To pick rows
that are not next to each other, press `space` on the first to drop it, move, and `space` on each.

| Key | |
|---|---|
| `m` | Pin the selected, or unpin them when all are pinned |
| `zz` | Park them, or bring them back when all are parked |
| `x` | Close them: one question for all, then each goes to History with its worktree kept |
| the trash button | Delete them: one question for all, in the words `dd` uses on one, then each goes to History and its worktrees are removed |
| `⎋` or the x button | Leave; no action, no question |

Park and Close are keys only here. Closing and deleting ask first, as they do for one session, and cancelling keeps the selection. The selection follows sessions,
not rows: when the list rebuilds, picked sessions stay picked, and one that is gone, folded away or filtered out is
dropped. The row card does not open while you select.
