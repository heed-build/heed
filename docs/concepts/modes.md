---
description: NORMAL, INSERT, VISUAL, COMMAND and HINT, the three names NORMAL takes (FILTER, ASK, ZOOM), and who gets your keys in each.
---

# Modes

Like vim, Heed has modes. The status card at the bottom always shows which one you are in, as a coloured pill.

| Mode | Your keys go to | Enter | Leave |
|---|---|---|---|
| **NORMAL** | Heed: every key is a command | (the default) | |
| **INSERT** | The focused terminal | `i`, or click a pane | `⇧⎋` or `⌃\` |
| **VISUAL** | Selecting rows to act on | `v` | `⎋` |
| **COMMAND** | The command line | `:` | `⎋`, or `↩` to run |
| **HINT** | Jump labels and every action's key | `F` (or `f`) | type a label or a key, or `⎋` |
| **FILTER** | The `/` line, narrowing the list | `/` | `↩` keeps the filter, `⎋` clears it |
| **ASK** | Answering an agent's or a swarm's question in place | `gN`, or `j` `k` onto an ask in Needs you | `⎋` goes back to the sessions |
| **ZOOM** | One pane or one thread filling the window | `⌃w z`, or open a PR or an issue to read | `⌃w z` again; `⎋` closes a thread |

![NORMAL in the status bar](../images/shots/concepts/mode-normal.png)

![INSERT](../images/shots/concepts/mode-insert.png)

![VISUAL](../images/shots/concepts/mode-visual.png)

![COMMAND](../images/shots/concepts/mode-command.png)

![HINT](../images/shots/concepts/mode-hint.png)

![FILTER](../images/shots/concepts/mode-filter.png)

![ASK](../images/shots/concepts/mode-ask.png)

![ZOOM](../images/shots/concepts/mode-zoom.png)

FILTER, ASK and ZOOM are NORMAL with a name: the same keys work, and the pill says what they are about to do. In ASK a
number picks one of the question's options, `i` types an answer, `c` asks the controller and `y` `n` answer a yes or no;
the asked card takes a pink ring. In ZOOM the status card reads `⌃w z back` (or `⎋ back` in a thread). Start typing into an
agent (`i`) and the pill is INSERT again; ASK and ZOOM name only what NORMAL is doing. The keyboard help (`?`) has a tab for
each, and Settings › Keys shows all eight pills.

In NORMAL no key ever reaches a terminal, so nothing you type there can end up in an agent by accident. The standard
Mac shortcuts (`⌘W`, `⌘Q`, `⌘H`, `⌘M`) work in every mode; see [Mac shortcuts](../keyboard/mac-shortcuts.md).
