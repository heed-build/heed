---
description: Settings, the view of the main window that edits config.toml, section by section.
---

# Settings

`⌘,` or the cog at the right of the title bar opens Settings. It is a view of the main window, not a window of its own:
it fills the space of the view you were in, with the search across the top, the tree on the left and the page's
entries, as wide as the window, on the right. While it shows, the cog is blue and none of the view tabs (Sessions,
Browse, Goals, Recall, Insights) is lit. `⎋` (when no search is open), the cog again, or any view's key goes back to
the view you were in, as you left it. It edits `config.toml` in place, keeping its comments; anything you change in the file shows up
here, and the other way round. Key bindings live only in the file.

![Settings: General](../images/shots/configuration/settings.png)

## The tree

The tree on the left is a list: five groups, their pages, and under the page shown its sections. Click a page to show it, a
section to scroll to it; the section at the top of the page is the one marked. Click a group to fold it. With the
tree focused, ↑ and ↓ move, ← folds (or goes up a level) and → unfolds (or goes down one). What is folded stays
folded when you quit and reopen heed.

![The Settings sidebar with Agents, GitHub and Machine folded: a folded group keeps its count, and the page shown lists its sections](../images/shots/configuration/settings-tree.png)

`● 3` beside a page says three of its settings differ from heed's defaults; groups add their pages up, folded or not.
A red `!` says `config.toml` has a value there heed refused.

| Group | Page | Holds |
|---|---|---|
| **Heed** | **General** | The default agent, resume on launch, the continue prompt, shell split, [persistent panes](../sessions/zmx.md), the menu bar item and the Dock state |
| | **Notifications** | [Notifications](../outside-the-window/notifications.md) when a session needs you (asking, blocked, the grace, the reminder), quiet hours, once for both, and heed's own [nudges](whats-new.md): what's new after an update, and how often it points at settings worth a look |
| | **Updates** | Whether heed checks for [updates](updates.md), and whether it asks before installing |
| **Agents** | **Agents** | Each agent's own settings, in two tabs (see below) |
| | **Personas** | The [persona library](../personas/index.md): heed's own and yours, on or off, where each applies and what it joins; Add a persona from your repos |
| | **Model calls** | Where heed's [model calls and decisions](inference.md) stand and one click to set them up, the switch for every model call, which agent takes them, a **Test**, the limits (timeout, at once, back off, daily calls and dollars), whether the inspector shows a cost and your prices, and the reminder on launch |
| | **Decisions & Hunch** | The decider and its **Test**, [finding new work's goal](../goals/attach.md) with its two thresholds and `attach.rules`, [Hunch](local-learning.md) (its model, what it keeps, learning from your corrections, how often the Mindmap placed work right) and [screen snapshots](../agents/screen-snapshots.md) |
| **Work** | **Worktrees** | Where worktrees go, the repo roots, offering to trust repos for agents, what happens after [adding a repo](../worktrees/repos.md#add-or-clone), branch prefixes, Start work's [smart guesses](../start-work/repos.md#smart-guesses), the [cleanup](../worktrees/cleanup.md) settings, and how long [saved work](../worktrees/removing.md#saved-first) is kept |
| | **Goals** | Telling agents their goal, [reviewers](../goals/reviewers.md) running on their own, items spawned, and the [GitHub mirror](../goals/github.md) |
| | **Insights** | When the [ledger](../insights/ledger.md) writes a summary and what it includes, While you were away, the [Mindmap](../insights/mindmap.md), session memory, [standups](../insights/standup.md), and how long the [call log](../reference/call-log.md) keeps each kind of call |
| **GitHub** | **GitHub** | The poll interval and the issues default |
| | **Autopilot** | The defaults every PR starts from, on four tabs: Get it green (with watching), Get it merged, Reviews, Instructions |
| | **Orgs & repos** | Per org and per repo, over five tabs (see below) |
| **Machine** | **Hosts** | Every [host](../hosts/index.md) in `[hosts.<name>]` as `config.toml` has it |
| | **Tools** | Where heed found git, gh and the rest, zmx's and Tailscale's checks, and where to look instead |
| | **Keys** | The INSERT escape chord, the two [global shortcuts](../outside-the-window/global-shortcuts.md) (typed or recorded, checked before they are written), and every binding as it stands |

Each setting is on one page only. `:settings.open <page>` opens one (`general`, `notifications`, `updates`, `agents`,
`model-calls`, `decisions`, `worktrees`, `goals`, `history`, `github`, `pilot`, `orgs`, `hosts`, `tools`,
`keys`); the names of the sections Settings had before still work (`colors`, `repos`, `cleanup`, `inference`, `llm`,
`modes`, `rules`, `ssh`) and open the page their settings are on now.

Some of what the table lists is [advanced](#show-advanced-and-only-modified) (the notification grace, model calls'
timeout, at once and back off, the attach thresholds, the call log's retention, tool paths, an agent's command line
flags, several of Get it merged's): it is on its page, but hidden until Show advanced is on or you set it.
[Search](#search) finds it either way.

## Rows

Each section is a card of rows: what the setting is and does on the left, its control on the right. Settings that only
mean something while another is on sit indented under it, and hide while it is off (unless you set one: nothing set is
ever out of sight).

![Notifications, Sessions: Blocked and Grace changed, each with an amber bar, its default and ↺](../images/shots/configuration/modified.png)

A setting changed from heed's default has an amber bar, says what the default is, and ↺ puts it back (removes the key
from `config.toml`); ↺ is dim on a setting at its default. A value `config.toml` has that heed refused has a red bar,
the reason and a line it would take; heed uses its default meanwhile, and ↺ removes the value. Problems that belong to
no setting (a syntax error, a key heed no longer reads) show at the top of Settings, as well as in the status bar.

![Notifications, Quiet hours: the refused value with a red bar, the reason and the line heed would take](../images/shots/configuration/modified-refused.png)

## The keyboard

Settings has the same status card as the main window: a mode pill, where you are, and at most two hints. In NORMAL the keys are `j` and `k` (the quiet ring moves between rows; `gg` and `G` go to the first and last), `h` and `l` (change a choice or step a number), `space` or `↩` (switch a switch, or take a choice's next option), `/` (search, in FILTER mode: `↩` opens the match on its page, `⎋` clears), `F` (show the keys, as in the main window) and `⎋` (leave the search, or go back to the view you were in). They are the `settings` key scope, so `[keys.settings]` in config.toml rebinds them. Search results show their path (`Heed › General › Sessions`) and keep live controls.

A page's dot in the tree (amber, with a count) means it has settings still worth deciding (the gaps Configure… lists) or a value config.toml has that heed refused; the count is blue under Only modified. A changed row has a blue dot and a reset arrow; a repo or org that sets a value itself has a violet chip.

## Show advanced and Only modified

Two switches sit at the foot of the tree, and stay as they are when you quit and reopen heed.

**Show advanced** is off at first: tuning most people never touch (timeouts, limits, retention, tool paths, command
lines) is hidden, and a card that hides some says how many at its foot, `2 advanced hidden · Show`; **Show** turns the
switch on, for every page. An advanced setting you changed, or one `config.toml` has a value heed refused for, always
shows: nothing set or broken is out of sight. The tree's counts include hidden settings.

![Model calls, Limits, with Show advanced off: the timeout, which is changed, shows, and the card says how many it hides](../images/shots/configuration/settings-advanced.png)

**Only modified** keeps what differs from heed's defaults, and what heed refused. The tree keeps the groups, pages and
sections with a change; each page only its changed rows, with the default to compare and ↺; Agents and Orgs & repos
only the agents, orgs and repos with one; and each tab strip (Agents, Autopilot, Orgs & repos) only the tabs that hold one.
The page's line says how many, and **Reset all** puts all of them back: it asks first, lists the keys, then removes
them from `config.toml`, as each row's ↺ would. With nothing changed anywhere, the page says so. Show advanced has no
say while Only modified is on: every change shows, advanced or not.

![The tree under Only modified: it keeps Notifications, Agents, Model calls and Autopilot with their counts, and the refused Quiet hours](../images/shots/configuration/settings-modified.png)

`:settings.advanced` and `:settings.modified` flip the switches from anywhere (and open Settings to show it).

## Search

The field at the top of the tree searches every setting at once: ⌘F puts the keyboard there while Settings is in
front, and `:settings.find <words>` opens Settings with the words typed. Every word has to match a setting's own
text: its name, its description, or its key as `config.toml` writes it (`grace_seconds`, `notifications.grace_seconds`,
`llm.timeout_seconds`, `[orgs.<org>] watch`). Case does not matter. Where a setting lives counts only when nothing
matches that way, or when you name the place outright: `model` finds what mentions models, not every setting on Model
calls; `model calls`, `limits` or `pilot` list that page or section whole.

![Searching for "model": the tree keeps the pages with matches and counts them](../images/shots/configuration/settings-search.png)

While the field has words, the tree keeps the pages with matches, each with how many; their groups are open (the
folds come back as they were when the field is empty). The pane says how many settings match and lists them as their
own pages draw them, so you can change one there: the same controls, the amber bar of a changed one, its default and
↺. Each card is headed by where it is, `Model calls › Limits`, or for an agent, org or repo `Agents › claude ›
Sessions › Starting`. The page with the best match (in a name, then in a key) comes first. A match on its key shows the key; an advanced setting is
found whether Show advanced is on or not, and is tagged `advanced`.

An agent's setting is listed for each agent that changes it, else for the default agent; an org or repo setting for
each org or repo that overrides it, else for the first org Orgs & repos lists. A host setting with no host yet is
listed with nowhere to set it.

↑ and ↓ move through the matches, ↩ opens the one you are on (the first, before you move) on its page: the search
clears, the page opens on its tab and its agent, org or repo, and the row is scrolled to and flashes. Clicking a card's
heading does the same for its first row. An advanced row opened this way turns Show advanced on, so it is there. ⎋
clears the field. With **Only modified** on, search finds only what differs from heed's defaults (or that heed
refused); when that leaves nothing, the pane says so and offers to turn Only modified off.

## Configure…

**Configure…** at the top of the tree goes through the settings still worth deciding, with their count as a badge
(`13 gaps`). It starts from an optional profile (Hands on, Autopilot, Focus, Minimal), lists the gaps, and shows the
keys it will write before **Apply** writes them. See [Configure…](configure.md).

## What's new and nudges

After an update heed shows once what is new since the version you last opened, with the new settings' rows. Every
three days at most it points at the high-impact settings still at their defaults, and between those nudges the title
bar shows **N settings worth a look**. Both only show at a safe moment, never while you type or over a dialog, and
never bring heed to the front. Settings › Notifications › Nudges sets how often, or turns them off. See
[What's new and nudges](whats-new.md).

## Appearance

**General › Appearance** (`[ui] appearance` in `config.toml`) is `system`, `light` or `dark`. `system`, the default, follows macOS and
changes with it, so heed turns light at sunrise if your Mac does. Heed remembers the last choice, so the next launch draws in it
before it has read the file. Terminal panes follow the appearance too; **Always dark terminals** (`[ui] dark_terminal`) keeps
them dark when heed is light, as most terminal programs expect.

In light, a pane uses a palette made for a white background (defined once, in `TerminalPalette`): red `#cf222e`, green `#1a7f37`,
yellow `#9a6700`, blue `#0969da`, magenta `#8250df`, cyan `#1b7c83`, each with a more vivid bright variant. Every one of them keeps at
least 4.5:1 contrast on the pane, and faint text 3:1. Programs that print their own 24-bit colours are drawn as they asked.

Heed is **frosted** in both appearances: the window lets your desktop show through its canvas, and the navigation rails (Sessions,
Browse, Goals, Recall) are real Liquid Glass islands floating over it. The islands you read and work in (the lists, the reader, the
terminal section) stay solid, and so does every row: glass is only for the chrome. The title bar's view tabs and the Settings cog are
glass too, and the selected tab slides from one view to the next as a single piece of glass. Recall's composer is glass that travels
from the middle of the page to the dock when you ask. A page that scrolls under its header (Browse, a goal's pages) fades out softly
at the header's edge rather than being cut by a line. With **Reduce Motion** on, nothing slides: the tab and the composer crossfade.
A selected row is pressed into the surface (a sunken well), in both themes and whether or not the list has the keyboard. While the keyboard is on the list, the accent blue marks the row's key cap or number.
There is one light theme: the `[ui] light_style` setting of earlier versions (`frosted` or `classic`) is gone, and a config that
still names it loads as before.

**Zen field** (`[zen] appearance`) is `auto`, `dark` or `light`. Zen is a flat black or white field; `auto` follows the window, and `dark` or `light` forces one whatever the window is, with its ink, lines and terminal colours. See [Zen](../zen/index.md#appearance).

**Frosted tint over the desktop** (`[ui] frosted_tint`) is `auto`, `light`, `dark` or `solid`, and governs both appearances. `solid` turns the glass off: the window stops showing the desktop and draws the solid surfaces Reduce Transparency gives. `auto` and `light`
use the light tint. Heed cannot see the desktop behind its window, so `dark` is for a dark or saturated wallpaper: it adds more of
the tint under the text so it keeps its contrast. If you turn on **Reduce Transparency** or **Increase Contrast** in macOS, every
glass surface becomes solid, with firmer edges and darker text, and the window stops showing the desktop; heed follows both while it
runs. Text colours are the one thing that may need a relaunch to catch up. Small grey text on glass is never fainter than the secondary
text colour.

Light mode is the same layout, not a second design. Sections are white cards on a canvas a step darker, lifted by a soft shadow
where dark mode uses an inset edge; the sunken well is a light inset; a row that waits for you tints amber or violet with a soft
edge. The state colours keep their hues, darkened until they read as text on white, and each still sits beside its glyph, so
colour is never the only signal.

![The main window in light mode](../images/shots/light/home/sessions.png)

The colours are held to contrast floors by tests, in both appearances, and the frosted light colours on the thinnest glass over a grey desktop. Body and secondary text are at least 4.5:1 on a
section, a raised fill and a selected row. The state colours, as text beside a glyph, are at least 3:1 on those, and the text on a
mode pill, a button or a key cap is at least 4.5:1. The faintest step, used for ages, counts and folded chevrons, is 3:1 in light: it is
what you read when you look for it and never the only place a fact is. Dark mode is unchanged.

## Agents

The list has **Every agent**, what the agents share (the default agent on General, model calls and their limits on
Model calls), then each agent with what it is and how many of its settings are changed:

| Mark | Means |
|---|---|
| `✓` | Ready: installed, logged in, its hooks passed per run |
| `○` | Not installed (dimmed) |
| `!` | Broken, and why: logged out, its own command not found, its last test failed |

![The agent list: claude changes three settings and codex one, cursor and gemini are not installed, pi and opencode are logged out](../images/shots/configuration/agents.png)

For the selected agent, its status line (`installed · logged in · full hooks · 3 modified`) and two tabs, each with its
count. **Sessions**: its command, prompt delivery, the [model and effort](../agents/models.md) its sessions start on,
plan and resume arguments, its command line flags, profiles and screen patterns, and its hooks. **Model calls**: its
part in heed's [model calls](../agents/model-calls.md): whether it takes part, its login, its model, and a **Test**.
⌘1 and ⌘2 turn to a tab, and the tab stays as it is for every agent. `:settings.open agents codex model-calls` opens
codex on its Model calls tab.

## Personas

The [persona library](../personas/index.md): every persona heed asks for a view, its last seven verdicts, on or off.
The one under the cursor shows on the right with its evidence and what it joins; `t` tries it on a recent merged PR,
`e` edits its file, `a` adds one from your repos. It holds no `config.toml` settings: the library is files in
`~/Library/Application Support/Heed/personas/`, so search and Only modified pass it by.

![Settings › Personas: the library on the left, one row per persona with its on/off switch](../images/shots/settings/personas-list.png)

## Autopilot

The defaults every PR starts from, on the same tabs Orgs & repos has: **Get it green** (watching, whether and how get
it green runs, the agents and models of its runs and of merge-conflict runs), **Get it merged** (whether and how PRs
merge, what heed waits for, merging by hand), **Reviews** and **Instructions**. `:settings.open pilot merged` opens it
on a tab; the link at its foot leads to the same tab of Orgs & repos.

## Orgs & repos

The same two panes as Agents: every org and repo heed knows, from the repo list and from `config.toml` (ones you have
not cloned here say so). A marked one, `● 3`, overrides three settings.

![The Orgs & repos list: each org and repo with the count of settings it overrides, and ones not cloned here say so](../images/shots/configuration/orgs-repos.png)

For the selected org or repo, each setting shows the value that applies and where it comes from: `default` (heed's,
or `[pilot]`), `org` or `repo`. Overridden rows are marked. Changing a value writes the override
(`[orgs.acme] reviewers = ["copilot"]`, `[repos."acme/docs-toolkit"] quiet_minutes = 15`); ↺ removes it, and
the value falls back to the org's, then the default.

### Tabs

The settings are split over five tabs, and each tab says how many overrides it holds at the selected org or repo
(`General ● 2`), so you can see where they are without opening each one. Click a tab, or press ⌘1 to ⌘5. The tab stays
as it is when you pick another org or repo, and when you quit and reopen heed.

| Tab | What it holds |
|---|---|
| **General** | Color, the setup new worktrees run, the goal tracker and mirroring, watching PRs, and a repo's tasks (shown here, edited in the file) |
| **Get it green** | Whether get it green runs, when it stops, where its runs go, and the agents, models and efforts for its runs and for merge conflicts |
| **Get it merged** | Whether and how PRs merge, what heed waits for before it merges (quiet time, gate checks, hold labels), and merging by hand (merge now, force merge) |
| **Reviews** | Reviewers asked on each PR, AI reviewers whose review counts as an approval, self-review, and what Copilot is asked to fix |
| **Instructions** | Extra instructions for get it green, self-review, Start work and summaries, and signing off with a summary |

![Orgs & repos, Get it green: each row says where its value comes from, default or repo](../images/shots/configuration/orgs-repos-green.png)

![Orgs & repos, Get it merged: what heed merges, waits for and does by hand](../images/shots/configuration/orgs-repos-merged.png)

![Orgs & repos, Reviews: the reviewers asked, and what Copilot is asked to fix](../images/shots/configuration/orgs-repos-reviews.png)

![Orgs & repos, Instructions: the extra instructions for each kind of run](../images/shots/configuration/orgs-repos-instructions.png)

`:settings.open colors <tab>` opens the page on a tab (`general`, `green`, `merged`, `reviews`, `instructions`), and
the links that lead here land on the right one: `:setup.edit` and the link under Goals › GitHub mirror on General, the
link at the foot of Autopilot on the tab it was on.

**Goals**, on General, holds the [goal tracker](../goals/github.md#the-tracker) a new goal from work in this org or
repo mirrors to (`goals_tracker`), and whether it mirrors from the start (`goals_mirror`); their defaults are
Goals › GitHub mirror's tracker and **Mirror new goals**. Emptying the tracker field removes the override.

### Only modified

With [Only modified](#show-advanced-and-only-modified) on, the list keeps the orgs and repos that override something
(or have a value heed refused), the tabs only those holding an override at the selected one, and each tab only its
overridden rows:

![Only modified: the list keeps the orgs and repos that override something](../images/shots/configuration/orgs-repos-only-modified.png)

An override a repo inherits from its org is not one of its own: it shows on the org.

### Narrow windows

In a narrow window the list cuts long repo names in the middle (hover for the whole name), the tabs use short names
(Green, Merged, Prompts) and take two lines, and each setting puts its control under its label rather than beside
it:

![Orgs & repos at the Settings window's minimum size](../images/shots/configuration/orgs-repos-min.png)

## Hosts

![Settings › Hosts, @devbox: its settings, as config.toml has them](../images/shots/configuration/settings-hosts.png)

Hosts are added and checked in `gH`, which reads `~/.ssh/config` and your tailnet; this page lists what
`config.toml` says about each, and which values are the defaults. Change one in the file (**Edit in config.toml**).

Each key set there is marked like any other setting, and ↺ removes it.
