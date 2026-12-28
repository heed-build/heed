---
navigation_title: Zen and window sizes
description: "heed at every window size, a narrow window docked beside another app, and Zen: the same page, flat, with only the essentials."
---

# Zen and window sizes

heed draws itself for the room it has. Drag the window narrower and the layout follows: there is no setting. Two keys
add to that. One docks the window beside another app. The other is Zen: the same page, drawn flat, with nothing
but what you need to see.

## The window sizes

The width of the window picks one of five layouts. The window can be as small as 220 by 44 points.

| Size | Width | What you get |
|---|---|---|
| Full | 1180 and up | The three columns: list, terminal, right rail (Summary, Pull requests, the dock). |
| Medium | 760 to 1179 | The list and the focus. The right rail is a [strip of glyphs](#the-right-rail-in-a-narrow-window) on the right edge. In [Browse](../github/browse.md) the rail folds away and the reader sits beside the list. |
| Side | 400 to 759 | One column. The title bar's [session pill](#the-session-pill) is the current session, and a popover under it lists the others and the views. The right rail is a strip down to 720 and a drawer under it. In Goals the list is one menu. |
| Slim | 320 to 399 | The same pill, narrower. |
| Mini | under 320 wide, or under 380 high | A card for the one session that needs you. `⎋` collapses the window to a pill. |

A window that is Medium or wider and under 600 high is Compact. It keeps its width's layout, whose bars are one row
already.

A boundary has 24 points of play. A window crossing 760 upward changes at 772, and downward at 748, so a drag that
rests on the line does not flicker between two layouts. The layouts swap in 120 ms, instantly with Reduce Motion on.

Resizing never loses anything. The selected session, the scroll position, the terminal and a half-typed message are
the same objects at every size. Only the layout around them changes. The terminal is not recreated. It receives its new
size.

## The right rail in a narrow window

The 320 point right rail (Summary, Pull requests, the dock) needs 1180 points. Under that it does not disappear. It
takes the form that fits, and `zA` (`rail.flyout`) drives it from the keyboard.

- **From 720 to 1179: a strip.** A 44 point strip of glyphs on the right edge: Summary, Pull requests, Issues, Ports
  and Loose ends (a glyph with nothing to say is not drawn), and at the foot Open diff, Second opinion, Tackle loose
  ends and Park. A dot says what is going on: red when a check fails, amber when changes were requested or checks run,
  green when the pull request is fine, and purple on the Summary while the session asks you. The pointer
  resting on a glyph opens its card as a flyout over the terminal, with no click (a click pins it open); moving to
  another glyph switches at once and moving away closes it. The terminal is not resized. `⎋`, a click away or another
  glyph closes it. `zA` moves
  onto the strip, `j` and `k` step between the glyphs (an open flyout follows), `↩` opens one or runs an action and
  `⎋` leaves.
  ![The strip with the Pull requests flyout open](../images/shots/zen/rail-strip.png)
- **Under 720: a drawer.** A 30 point handle above the status bar holds a few chips and no words: a purple `?` with the
  number of sessions that ask you, the pull request glyph with its check state, a flag with the loose ends and the
  ports. A word shows only when exactly one thing needs you (`asks`, `failing`, `changes`), and only the chip that needs
  you is coloured. Every chip has a tooltip with the whole sentence. `zA`, a click on the handle or a drag of its grip
  opens it. Under the handle sits one card, 124 points high, for the session in view: the one thing to do now. Nothing
  in the drawer scrolls. The card picks it by priority: a session that asks you, then a failing check, then changes
  requested, then the loose ends (one at a time), then a pull request that is ready to merge, and when there is
  nothing, a quiet "all clear". The main button fits it: **Answer**, **Make it green** (`zf`, which queues the failed
  checks and the review threads), **Tackle**, **Merge** or **Park**. Beside it, from 480 points, sits a second button
  (Tackle, while loose ends are left), and `⋯` holds the rest: the diff, a second opinion, Park, Tackle and Open on
  GitHub. With several things to do, `‹` and `›` (or `h` and `l`) step through them, and the card says `2 of 5`; `↩`
  runs the main button. There is no Diff button here, because a diff does not fit: `gd` opens the diff over the whole
  window, one file at a time at this width. The drawer rests at three heights: the handle, the card (a real split: the
  terminal gives way and keeps its last lines) and the sheet (over the terminal, which keeps its size; the card with the
  whole queue as one line each under it, and a count for what does not fit). A drag settles on the nearest height
  when you let go, and the terminal resizes only then. `f` in the open drawer toggles the sheet, `zA` or `⎋` closes.
  ![The drawer at the card height, and its handle](../images/shots/zen/rail-drawer.png)
  ![The handle: chips, no words](../images/shots/zen/rail-handle.png)
- The strip and the drawer swap at 720 with the ladder's play: a drag upward changes at 732 and downward at 708.
- `zi` hides the strip and the drawer, and shows them again. At 1180 and wider it still collapses the column to the
  strip.

## The bottom bar

The bar under the windows shows in NORMAL from Slim up, and says as much of the right rail as the window does not.

- The status strip (the mode, the crumb, the hints) shows at Slim and wider. Mini has none. Zen draws its own status
  line instead.
- The right rail's summary is a sunken well in the bar: the pull request with its check state, the review, the ports
  and the loose ends. Beside the strip the bar keeps only the pull request and the loose ends. Under 720, over the drawer's
  handle, the bar is one quiet line: the mode, the session key and `repo / branch` in a dim crumb; the handle says
  the rest. With the rail hidden (`zi`) it keeps all of them (Zen has its own context rail). When the bar
  is short of room the review goes first, then the ports.
- There is no "needs you" bar. A blocked agent is never out of reach: the needs-you pill in the title strip (click it,
  or press `ga`, for the next session that needs you; `gy` answers the approvals and `gN` the goals' questions) and
  the amber line say so, whatever the size.

`F` shows the keys of what is in front of you at any size.

## The session pill

Under 760 points the row of view tabs has no room, and neither has the list of sessions. The title bar has one glass pill
instead: the session you are in, as its state glyph, its title (cut to fit), the repo's tile and its two-letter id. From
560 points a second line says what the agent is doing or waiting for (`asked a question`, `Bash`), in the ask colour when
this session asks. Under 480 the tile goes and the id stays. In another view (Browse, Goals, Settings) the pill names
that view instead, since the session is not what you are looking at.

Rest the pointer on the pill, or click it, and a popover opens under it. At its top are the views (Sessions, Browse,
Goals, Recall, Insights, Settings), the one you are in sunken. Under them are the sessions in the order you used them,
the ones that need you first and in the ask colour, the session you are in sunken, each with its state, its repo tile and
its id. The list holds seven rows; the rest are `+8 more · type to filter`. The popover opens after a moment (120 ms),
stays while the pointer is on it or on the pill, and closes a moment after the pointer leaves (250 ms). A click pins it
until `⎋`, a choice or a click away, and a pinned popover has the keys:

| Key | What it does |
| --- | --- |
| `j` `k`, `↓` `↑`, `⌃n` `⌃p` | Move down and up the list |
| `↩` | Go to the session under the cursor (it starts on the first one that is not the session you are in) |
| `/` or any letter | Filter: the list narrows to the sessions whose title, id, repo or words contain every word you type. From the first letter on, `j` and `k` are letters; the arrows still move, `⌫` takes a letter back and, at the last one, leaves the filter |
| `⎋` | Close |

From NORMAL, `/` (`session.filter`) opens the popover ready to type, since there is no sidebar to filter. A choice
switches session and closes the popover; from another view it switches to Sessions.

You never need the popover. `⌃⇥` goes to the session you used before this one (hold `⌃` and tap `⇥` to walk further back),
`ga` goes to the next session that needs you, `''` goes back, `j` and `k` move through the sessions and the ids that `F`
lights jump to one. A session needing you while the popover is closed is a purple count on the pill: it counts the
*other* sessions that need you, and the pill's own session asking is its own state. The count rings once when it grows.
With one session there is no chevron and no list; the popover still opens for the views.

![The session pill with its popover at 560 points](../images/shots/zen/session-pill.png)

## Zen: dock beside another app

Three keys, three different things (all in View, Zen, and the command line):

| Key | Command | What it does |
| --- | --- | --- |
| `zZ` | `zen.toggle` | Moves the window to the right edge of its screen at 480 points wide and the screen's whole visible height, and pins it above other apps. Again: the old frame comes back and what Zen pinned is unpinned. |
| `zQ` | `zen.quiet` | Zen, the flat page (below). The window's frame never changes. |
| `zH` | `window.pin` | Floats the window above other apps, or stops. The pin in the title strip does the same. |

`zZ` reads the window's real frame, not a memory of it. A window already at the right edge (docked by hand) goes back
to a roomy centred frame instead of "moving" to where it is, and a window moved off the edge docks again. Every press
says what happened in the status line (`zen: docked to the right edge, pinned`, `zen: back to the window's old size`,
`zen: no window to dock`); it is never silent. The pin in the title strip shows at Side and narrower, and whenever the
window is pinned. A pin you set yourself stays when you leave Zen.

The title strip also has a Zen button (the leaf, tooltip `Zen (zQ)`) left of the needs-you pill and the pin. It runs
`zen.quiet` and shows pressed while Zen is on. It has room where the strip does: from 900 points wide (the row of view
tabs fills the strip under that, so there is no button: `zQ`, the View menu and the palette still run it) and, where the
views are one menu, down to 460 points. Under that it folds, with the pin, into one `⋯` menu.

## Zen: the same page, flat

`zQ` (`zen.quiet`) enters Zen and leaves it. `⎋` does not leave: in a session pane `⎋` belongs to the agent. The Zen
button at the right of the title row does the same as `zQ`, and is sunken while Zen is on. Zen never changes the
window's frame.

Zen is the page you already have: the sessions on the left, the terminal in the middle, the context on the right and a
status line under them. All of it is on screen all the time, and nothing waits for a click, a hover or a key to
appear. What changes is how it is drawn.

![Zen at 1440 points wide: the sessions, the terminal, the context and the status line on one flat field](../images/shots/zen/flat.png)

The whole window is one flat colour: pure black in the dark appearance, pure white in the light one, following
`[ui] appearance` (or `[zen] appearance`, [below](#appearance)). The terminal's background is the same colour, so it has no edge. There is no glass, island or shadow, only a hairline between the columns, one font, two text tones, and colour for state alone: purple when something
asks you, red for a failing check, blue for what is moving, green for INSERT.

| Shown | Never shown |
|---|---|
| **Sessions**: one line each, a state glyph and a short title; the one in view sunken; the ones that need you in the ask colour; at most eight, then `+4 more`, a button that opens the list to every session (the column scrolls, to the one in view) and reads `show fewer` to close it again; heed remembers which | Repo groups, notes, pills, counts, filters, a bottom bar |
| **Terminal**: your agent or shell, with its cursor. In a split every pane has a header, all the same height | Pane headers when a tab has one pane, borders, focus rings, glass, shadows |
| **Context** for the session in view: the first sentence of its Summary; its pull requests as `#44 ✗ 3/5`, worst first, at most three, then `+2`; the plan as `3/9 Cache the lo…` (blue while it moves, purple while it waits for you); `⚑ 2 loose ends`; then two folded lines, `▸ 96 closed` (merged and closed pull requests) and `▸ 3 issues` (the issues linked to the session), each opening to at most five lines and `+N` | Headings, dock buttons, ports (cards come only on [wide windows](#wide-windows-room-for-cards)) |
| **Status line**: the mode (NORMAL, INSERT, COMMAND, always), the session's key, `repo / branch`, the Run control (▶ with `Run` or the last task's name, and ⌄, when the session has a worktree to run in), and at the right at most one thing: `? asks`, a failing check (`✗ lint`) or a message. The row lines up with the columns above it, not the window's edges | Hints, sync, the stepper, the diff well |

A session's lines wear the same state glyphs as the sidebar, and a glyph on its own always has a spoken sentence for
VoiceOver (`Fix the loop, asks you a question, the session in view`). Reduce Motion stops the working glyph's
movement and nothing else.

### Appearance

By default Zen follows the window: black in dark, white in light. **Settings › General › Appearance › Zen field**
(`[zen] appearance = "auto" | "dark" | "light"`) forces one: `dark` is a black field with light ink, `light` a white
field with dark ink, whatever the window is. While Zen is on, everything in it takes the forced scheme together: the
field, the two text tones, the hairlines and card outlines, the status line and mode pill, the title row and its Zen
button, the rails, the popovers and flyouts opened from Zen, and the terminal, which gets that scheme's colours (the
dark palette on black, the light palette on white, even in a window of the other kind). Leaving Zen puts the window's
own appearance back exactly; the setting never changes `[ui] appearance`. It changes live while Zen is on, and
`:zen.appearance` steps through auto, dark and light and saves the choice. An unknown value is reported in the status
bar and counts as `auto`. System tooltips keep following macOS.

### Clickable, never required

Every line of the context column is a button, and none is needed: the keys do all of it. A click on the summary opens
the timeline (`rail.timeline`); on a pull request, opens it on GitHub, and a right-click gives the Inspector's menu for
it; on the plan, shows or hides the plan pane (`pane.plan`, `<C-w>p`); on the loose ends, opens them (`ge`); on `+2`, the
popout of every pull request or issue. The pointer shows a sunken wash and the pointing hand; the lines are reachable
with the keyboard and read by VoiceOver. The `▸ 96 closed` and `▸ 3 issues` lines open and fold in place, and heed
remembers which are open for each session.

### Splits in Zen

Zen draws no border and no focus ring. Every pane's header is the same height, whichever pane has the focus, so moving
between split panes moves nothing; the focused pane is the one whose header is at full strength, the others' dimmer.
The Run control (`g!` runs the last task again, `!` picks one) sits in the status line at the right edge of the columns: ▶ and the word `Run`, or the last task's name, with its
state and time (running, passed, failed) as the title bar's does. With no task yet it still opens the picker. The
terminal is a plain rectangle on the field, with no rounded corner.

### Wide windows: room for cards

The terminal is a column of 120 characters (heed measures the real width of a character, so the column is 120 of
them whatever the font and its size). The rails take the room that is left, and the whole group (sessions, terminal,
context) is centred.

| Width | Rails (each) | What they draw |
|---|---|---|
| 1336 and up | 220 growing to 300 points | Cards |
| 1180 to 1335 | 144 growing to 220 points | Lines, with wider titles and the session's two-letter id |
| 900 to 1179 | 140 points | Lines |

In a split, each pane gets its own column of 120 characters: two panes side by side make the terminal column
twice as wide (three, three times), the window's room goes to the panes before it goes to empty field, and the
rails keep at least 140 points. When the window cannot give every pane 120 characters, the panes narrow together (to
60 characters, where heed folds a split into a pane and strips). A stack counts as one.

From about 1490 points with one pane the rails stop growing at 300 points and the terminal stays a column, so the rest of the width
is the same empty field on both outer sides: the rails move in from the edges of the window and sit beside the
terminal. The hairlines go with them, the field stays flat to the window's edges.

In the card form (a hairline outline, 10 point corners, no shadow and no fill):

- **Sessions**: a card each, the state glyph and the title (two lines at most), a line of what the session is doing or
  asks (`asked a question`, `running tests`), its repo's tile and two-letter id. The one in view is sunken, the ones
  that need you are outlined in the ask colour. At most six, in the order you used them (unlike the collapsed rail, which is by creation, so the
  one in view is first), then `+4`, in the ask colour when one of those needs you. In the line form the order is the
  sidebar's.
- **Context**: the Summary (up to four lines); a card for each pull request, with a thin line of its checks (green
  passed, red failed, blue still running) and `27/28 · build failing · no review`; the plan with its progress line,
  the current step and `next:` the one after; the loose ends with the first three as one line each; then `› 2 linked
  issues` and `› 96 merged`, folded. A fact heed does not know yet is left out of its card, never fetched for it.

Every card is a button, as every line is: a click does what the line's click does, the pointer shows the same
sunken wash and the pointing hand, and VoiceOver reads the whole card.

### When the window narrows

The rails give way in a fixed order. The terminal keeps what they leave.

| Width | Sessions | Context |
|---|---|---|
| 1180 and up | Grow as above | Grow as above |
| 900 to 1179 | A column, 140 points | A column, 140 points |
| 800 to 899 | A column, 120 points | Gone: what matters becomes chips in the status line |
| Under 800 | One row at the top: the session in view and `2 of 12` | Chips in the status line |

The chips are the three facts of the context column that matter, and only the ones that are true: `? 1` (a session
asks you), `⑂✗` (a pull request has a failing check) and `⚑ 2` (loose ends). The sessions column is the sidebar's order,
folded groups included.

In a view other than Sessions, Zen has no columns: the view fills the window and the status line stays.

## Terminal text size

`⌘=`, `⌘-` and `⌘0` (`terminal.larger`, `terminal.smaller`, `terminal.reset`) step the terminal text between 12, 15 and
18 points. This is a real font size, so the text stays sharp, and the terminal's rows and columns change with it. It
applies to every terminal and is remembered. Zen keeps the size you chose.

## When something needs you

In the narrow sizes the count of what needs you sits in the title strip (under 760 points on the session pill, as the other
sessions that need you; wider, in the needs-you pill), and a 2 point amber line runs
along the top of the window. In Zen the sessions that need you are in the ask colour, and the status line says it. The line breathes once when something new needs you,
and is still with Reduce Motion on. It makes no sound, takes no focus and opens no dialog. Quiet hours, the menu bar item,
the Dock badge and notifications are unchanged.

## Glass

Frosted light draws glass only while the window is unpinned, Medium or larger and not in Zen. A pinned window, Slim,
Mini and Zen draw the solid surfaces that Reduce Transparency draws, because glass over whatever sits behind a small
floating window is hard to read. Reduce Transparency and `frosted_tint = "solid"` still apply.

## Not verified on a Mac yet

- Whether the pin keeps the window over another app's full-screen Space, and in Stage Manager and Split View.
- Whether the pointer at the top edge in macOS full screen shows heed's title strip or the system's menu bar first.
- The real terminal's ANSI colours on Zen's pure black and pure white fields: the dark palette is Ghostty's own 16 and
  was not checked for contrast on black.
- How each agent's own interface wraps at about 40 columns, the width of a Slim terminal.
- The `⌘=` family on a keyboard where `=` needs a modifier: `⌘+` is bound as well.
