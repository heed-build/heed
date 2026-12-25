---
navigation_title: Zen and window sizes
description: "heed at every window size, a narrow window docked beside another app, and quiet chrome for one thing at a time."
---

# Zen and window sizes

heed draws itself for the room it has. Drag the window narrower and the layout follows: there is no setting. Two keys
add to that. One docks the window beside another app. The other quiets everything but the thing you are working on.

## The window sizes

The width of the window picks one of five layouts. The window can be as small as 220 by 44 points.

| Size | Width | What you get |
|---|---|---|
| Full | 1180 and up | The three columns: list, terminal, right rail (Summary, Pull requests, the dock). |
| Medium | 760 to 1179 | The list and the focus. The right rail is hidden. In [Browse](../github/browse.md) the rail folds away and the reader sits beside the list. |
| Side | 400 to 759 | One column. The queue is a strip of four rows over the focus. The view tabs are one menu. In Goals the list is one menu. |
| Slim | 320 to 399 | The queue is one row and a pager of dots. |
| Mini | under 320 wide, or under 380 high | A card for the one session that needs you. `⎋` collapses the window to a pill. |

A window that is Medium or wider and under 600 high is Compact. It keeps its width's layout, whose bars are one row
already.

A boundary has 24 points of play. A window crossing 760 upward changes at 772, and downward at 748, so a drag that
rests on the line does not flicker between two layouts. The layouts swap in 120 ms, instantly with Reduce Motion on.

Resizing never loses anything. The selected session, the scroll position, the terminal and a half-typed message are
the same objects at every size. Only the layout around them changes. The terminal is not recreated. It receives its new
size.

## The bottom bar

From Medium down the bar under the windows is quiet.

- The status strip (the mode, the crumb, the hints) shows at Medium and Full. Below Medium it is hidden, and it comes
  back while the mode is not NORMAL or a message, a confirmation or a filter needs the line.
- There is no "needs you" bar. A blocked agent is never out of reach: the needs-you pill in the title strip (click it,
  or press `ga`, for the next session that needs you; `gy` answers the approvals and `gN` the goals' questions) and
  the amber line say so, whatever the size.

`F` shows the keys of what is in front of you at any size.

## The compact session list

At Side and Slim the sessions are a short list over the session: the state glyph, the title, then at the right the
session's repo (its tile and name) and its two-letter id. The agent's few words (`asked a question`, `Bash`) sit under
the title. The list scrolls with the mouse wheel or the trackpad, and follows `j` and `k`. A line under it says where
the cursor is (`2 of 15`); the row of dots it replaces could not say that for fifteen sessions. In a narrow window the
repo gives way before the title does: its name is cut, then only the tile stays, then nothing; the id and the state
never go.

![The compact session list at Side width](../images/shots/zen/compact-list.png)

## Zen: dock beside another app

Three keys, three different things (all in View, Zen, and the command line):

| Key | Command | What it does |
| --- | --- | --- |
| `zZ` | `zen.toggle` | Moves the window to the right edge of its screen at 480 points wide and the screen's whole visible height, and pins it above other apps. Again: the old frame comes back and what Zen pinned is unpinned. |
| `zQ` | `zen.quiet` | Quiet chrome (below). The window's frame never changes. |
| `zH` | `window.pin` | Floats the window above other apps, or stops. The pin in the title strip does the same. |

`zZ` reads the window's real frame, not a memory of it. A window already at the right edge (docked by hand) goes back
to a roomy centred frame instead of "moving" to where it is, and a window moved off the edge docks again. Every press
says what happened in the status line (`zen: docked to the right edge, pinned`, `zen: back to the window's old size`,
`zen: no window to dock`); it is never silent. The pin in the title strip shows at Side and narrower, and whenever the
window is pinned. A pin you set yourself stays when you leave Zen.

## Quiet: chrome out of the way

`zQ` (`zen.quiet`) changes what is drawn, never the window's frame. In quiet:

- One column, centred, about 760 points wide.
- A one-line header names the item, with its state and the count of what needs you.
- The title strip, the lists and the status strip are hidden. Nothing appears by itself.
- The pointer on the top edge shows the title strip. On the left edge it shows the queue. `j` and `k` show the queue
  for a moment. `F` shows the keys.
- `zQ` leaves. `⎋` does not: in a session pane `⎋` belongs to the agent.

Quiet works at any size. In macOS's own full screen (the green button, or `⌃⌘F`) it is a window with nothing else in it.
heed has no full screen of its own.

## Terminal text size

`⌘=`, `⌘-` and `⌘0` (`terminal.larger`, `terminal.smaller`, `terminal.reset`) step the terminal text between 12, 15 and
18 points. This is a real font size, so the text stays sharp, and the terminal's rows and columns change with it. It
applies to every terminal and is remembered. In quiet the text starts at 15 points unless you chose a size, and the
column is 900 points wide (760 at 12, 1040 at 18).

## When something needs you

In the narrow sizes and in quiet, a glyph and the count of what needs you sit in the title strip (in the header in
quiet), and a 2 point amber line runs along the top of the window. The line breathes once when something new needs you,
and is still with Reduce Motion on. It makes no sound, takes no focus and opens no dialog. Quiet hours, the menu bar item,
the Dock badge and notifications are unchanged.

## Glass

Frosted light draws glass only while the window is unpinned, Medium or larger and not quiet. A pinned window, Slim,
Mini and quiet draw the solid surfaces that Reduce Transparency draws, because glass over whatever sits behind a small
floating window is hard to read. Reduce Transparency and `frosted_tint = "solid"` still apply.

## Not verified on a Mac yet

- Whether the pin keeps the window over another app's full-screen Space, and in Stage Manager and Split View.
- Whether the pointer at the top edge in macOS full screen shows heed's title strip or the system's menu bar first.
- Whether Ghostty takes the pointer at the left and top edges, so the edge strips reveal.
- How each agent's own interface wraps at about 40 columns, the width of a Slim terminal.
- The `⌘=` family on a keyboard where `=` needs a modifier: `⌘+` is bound as well.
