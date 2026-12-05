---
navigation_title: Keyboard
description: "How keys work in Heed: modes, sequences, counts and the hint panel."
---

# Keyboard

Every action in heed is a key or two, and the mouse works everywhere too.

![Keys: F shows the key of every action on screen](../images/shots/landing/keys.png)

Everything in Heed is a key or two away, in [modes](../concepts/modes.md) like vim's. In NORMAL every key is a command;
in INSERT your keys go to the focused terminal.

## Sequences

Many commands are two keys: `g` then a letter for views (`gb` Browse), `⌃w` then a letter for panes (`⌃w v` split).
Press the first key and wait: a panel at the bottom lists every key that can follow, and what it does.

![After g: every key that can follow, and what it does](../images/shots/keyboard/leader.png)

The status card says it waits for the next key. `⎋` drops a sequence you started. A number before a command repeats it (`3j`), as in vim.

## How the keys are laid out

Single keys are kept for what you do many times an hour; anything rarer is two keys, grouped by its first:

| Keys | |
|---|---|
| `j` `k` `h` `l` `G` `/` `F` | Move, filter, show keys and jump |
| `⌃d` `⌃u`, `{` `}` | Half a page; the previous or next group (a sidebar group, a repo, a day) |
| `↩` `o` `i` `v` `x` `m` | Open, start work, type into the agent, select, done with it, pin |
| `r` | Refresh the view you are in |
| `g…` | Go somewhere: views (`gb` Browse), overlays (`go`, `gd`), tabs (`gt`), the browser (`gB`, `gl`), the repo on GitHub (`gR`), the running run (`gv`) |
| `z…` | Toggles: `zz` park, `zi` inspector, `zs` sidebar, `zl` the left rail of Insights, Goals, Browse or Recall; the pilot's `zw` watch, `zg` green, `zm` merge, `zp` pause, `z?` why, `zx` stop the run |
| `'…` | Jump to a pin (`'1`–`'9`), or back (`''`) |
| `]…` `[…` | Next or previous of a kind: `]p` PR, `]f` file |
| `⌃w…` | Panes and tabs (`⌃w c` closes the tab) |
| `dd` | Remove (it asks first) |

A key means the same thing in every view where it means anything: `x` closes a session and dismisses a feedback item; `o` always starts work, picking the repo under the cursor on the Worktrees tab.

## Views have their own keys

Some keys only mean something in one view: `s` starts a session in Browse, `dd` removes a worktree on the Worktrees tab. Those
come first there; elsewhere the same key is free or means something else. Key caps are not drawn beside every button:
`F` shows the keys of everything on screen, and `?` shows every command, its key where you are or its `:name` when it
has none. The status card at the bottom keeps the mode, what you are looking at, and two hints.

## In this section

- [Views](views.md): switching between heed's views.
- [Hints](hints.md): `F` shows every key on screen and a label on every row to jump to.
- [The command line](command-line.md): run any command by name.
- [Selecting rows](visual.md): select several rows, then act on all of them.
- [Mac shortcuts](mac-shortcuts.md): the standard Mac shortcuts, and why they always work.
- [The menu bar and the mouse](mouse.md): every item is a command, with its key beside it.
- [Customizing keys](customizing.md): change bindings in `config.toml`, per mode and per view.
- [Every key](reference.md): every command and its default keys, generated from the code.

## The keyboard help

`?` (or `⌘/` anywhere) opens the keyboard help: a tab per mode (FILTER, ASK, RUN and ZOOM too), each in its colour, and a search field (`/`) that finds a
command by what it does or by its key. The keys of the view you are in come first, then Move, Views, Panes and tabs and
Modes, and what the glyphs mean, including the autopilot bolt and the pointer. It is drawn from your live keymap, so a
key you rebound shows as you bound it. Click a row to run it; `t` starts the lesson for the view.

![The keyboard help, on NORMAL](../images/shots/keyboard/help.png)
