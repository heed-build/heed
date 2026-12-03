# heed calm: build brief (owner approved the design 2026-12-03: "Love it, make it real!")

The design is `~/Projects/heed-plans/calm/index.html` (guide, patterns and 12 boards; open the PNGs in `shots2/` with the Read tool,
and read `calm.css`, `calm.js`, `calm2.js` for exact markup, colours, radii, spacing). It shows intent, not a pixel spec: heed's Theme,
its fixtures and `AGENTS.md` win on details. Sample names are heed's fixture names. Compare against the boards with the docs shot renderer.

## What the owner decided (beyond the page)
- Key caps are hidden in normal chrome; **F** shows them (hint mode reveals jump labels AND every action's key). Menus and tooltips still show keys.
- Make it green / Get it merged buttons show a glyph for whether heed will autopilot it: a bolt when heed does it on its own for the repo
  (`green = auto`, `merge = heed` / auto-merge), a hand when it will not (`ask` or `off`). **Clicking always triggers, now.** The button never
  asks twice; hover says which setting and where to change it. Buttons appear only when they make sense (spec on the page, PR section).
- Sessions grouping/sorting are visible controls; PRs sit in a sunken well with a check bar and a review row; the dashboard keeps its graphs;
  a single tab hides the tab bar; `+` sits next to the tabs, split controls right-aligned; list views and filtering use one pattern.
- Browse is the merged Repos and Browse (`gb`); Attention is gone; Setup is still a modal. Do not reintroduce them.

## Phases (each its own PR, merged on green before the next depends on it)
1. **Foundation and chrome** (`feature/calm-foundation`): tokens (canvas, section, raised, selected, hairline, text 4 steps, radii 16/12/8/6, gaps),
   shared components (section card, sunken well, row, group header, glyphs, chip, segmented control, field, button set), the new top bar (five tabs,
   no key caps, one needs-you pill), the status card (mode pill + context + at most two hints), key caps hidden by default and revealed by F
   (central switch in `KeyCap`/`KeyHint`, about 350 uses in 63 files, so one change), hint mode extended so F shows labels and keys, windows laid
   out as rounded sections on a darker canvas with 10 px gaps and no dividers, and `design/calm/` (a copy of the page) plus docs. No view is
   redesigned yet beyond inheriting the chrome.
2. After 1 lands, in parallel: **2A sessions** (sidebar controls and group headers, simplified rows, inspector with the PR well, check bar, review
   row and the two buttons with the autopilot glyph, new `*.now` commands where missing), **2B tabs and panes**, **2C filtering and list views**
   (filter field with tokens and facets; History, Ledger, Mindmap rows), **2D views** (Browse, Worktrees, Goals, Autopilot, Insights dashboard with
   the graphs: line vs previous period, heat map, sparklines, bars).
3. Mode pills FILTER, ASK, ZOOM as named modes; light-mode pass; polish from the owner's feedback.

## Ground rules (heed AGENTS.md wins)
- Domain in HeedCore with tests, thin app layer, no IO on the main actor, keys only via `Commands.all` / `DefaultKeys` / `AppModel.perform`.
- A visual change keeps behaviour identical unless this brief says otherwise. Keep every command and key working; hiding a key cap never removes the key.
- GitHub only via `gh`. `mise run fmt|lint|test` before committing; `mise run check` after touching `Sources/HeedApp`; `mise run text-check`.
- Shots only from the docs shot renderer (`HEED_SHOTS_ONLY=<dir>/ mise run shots`). NEVER run the Heed app binary without `HEED_SHOTS` set. Never
  resume real agent sessions. `gh` only for push/PR/checks/rerun.
- Docs change in the same PR; regenerate the shots your change touches. Never mention any other project of the owner anywhere (code, docs, tests, commits, PR text); heed is its own thing.
- Worktrees: `git worktree add ~/code/wt/heed/<name> -b <branch> origin/main`, `ln -s ~/Projects/heed/Vendor <wt>/Vendor`. Branches `feature/…`.
  Signed commits; never `--no-verify`. Co-author trailer `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`; PR bodies end with
  `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
- Do NOT merge. Wait for CI (`build` AND `test`; rerun failed jobs on a runner-capacity failure) and report: PR URL, what you verified and how,
  what is untested, what you deliberately left, and side by side shot paths against the design boards.

## Added 2026-12-03 (owner: Settings stays a window, not a modal; draw keyboard-native + quick settings)
- Settings is its own window (`⌘,`), not a modal. It becomes keyboard-native: mode pill and status card, `/` search in FILTER mode, `j k` between rows,
  `h l` to change segmented controls, `⏎`/`space` to toggle, `F` shows keys, `⎋` closes; the focused row has the quiet ring. Search results show their
  path and keep live controls. Boards: settings-general, settings-autopilot, settings-keys, settings-focus, settings-search.
- Quick settings: Make it green / Get it merged are SPLIT buttons (main part runs now, caret opens a popover with just that setting: level with its
  glyph, applies to, max rounds, "More in Settings"). Same idea for Sessions Group/Sort and a repo's level in Autopilot. Board: quick-settings.
- Keyboard help (`?`) dialog, leader panel (after g, z, ⌃w, '), command line: boards help, leader, command. These belong to phase 1 (hint/F) and phase 3 (modes).

## Added 2026-12-03 (owner): permission asks and Start work
- REMOVE the permission-ask banner (top of a session) and the Make it a goal banner (bottom), and the "bigger than one session" size line in Start work.
  A permission ask is answered in the agent's own prompt in the terminal. The blocked session's row lights up instead: blocked glyph becomes a raised hand
  (amber), the row tints and glows softly (asking keeps its violet question mark and tints violet), the phrase says what it wants, the age says how long
  it has waited, and the pane header carries the hand. The needs-you pill, Needs you group, menu bar and notifications are unchanged.
  Make it a goal stays as a command (`G` / `goal.promote`), in the context menu, and via Autopilot's Goals capability; `⌘G` in Start work still starts a goal.
- The "manual" autopilot glyph (was a hand) becomes a pointer cursor so it never clashes with the raised hand; the bolt stays for autopilot.
- Start work dialog redrawn in the calm style (boards start-work and start-work-repo): all fields kept (prompt with link and attachment chips, kind, repo
  guesses with reason line, worktree, agent + model + effort, options, command in a sunken well), INSERT / NORMAL mode pill, three hints at the foot.

## Phase 1 landed (PR #336, 75b3860a): what exists now
`Theme` tokens (canvas, section, raised, raised2, hairline, fg4, radii 16/12/8/6, 10 px gap); `Sources/HeedApp/Theme/Calm.swift` (section card, sunken well,
row, `CalmGroupHeader`, `CalmChip`, segmented control, field, button set incl. blue and green, mode pill, needs-you pill); `KeyVisibility` read by `KeyCap`/`KeyHint`
(main chrome shows keys only in HINT; overlays, command line, tutor and other windows show them always); HINT on `F`/`f` shows jump labels and every action's key,
an uppercase label jumps and acts, `hint.insert` is unbound by default; top bar with five capsule tabs and one needs-you pill; status card (mode pill, crumb, at most two
hints); `StatusCard`, `NeedsYouPill`, `HintTyping` in HeedCore. Every non-Sessions view is currently one section holding the old view: phase 2 redesigns them.
Known leftovers to fix in phase 2: key caps drawn as plain text outside `KeyCap` (Insights tab bar `TabLabel`, Browse rail), position text `1/7` should read `1 of 7`,
hint labels overlapping terminal text, unused hint helpers in HeedCore (`GoalHints`), `design/calm/` copy needs refreshing from `~/Projects/heed-plans/calm/` (later rounds
added Settings, keyboard help, permission asks, Start work boards; copy index.html, calm.css, calm.js, calm2.js..calm5.js, BUILD.md).
