# heed, calm

The approved design for heed's calmer look: rounded sections on a darker canvas, a quiet top bar, a status card with a
mode pill, key caps that `F` reveals, and every main view redrawn with the same fourteen components. It is a style guide
and mockups (intent, not a pixel spec); heed's `Theme`, its fixtures and `AGENTS.md` win on details.

- `index.html`: open it in a browser. The guide (why, direction, modes and F, tokens, components, patterns) and the
  boards. `calm.css` and `calm.js` to `calm5.js` are its styles and board markup, and hold the exact colours, radii and
  spacing the app's tokens were taken from.
- `BUILD.md`: what the owner decided beyond the page, and the phases the work ships in.

Phase 1 (foundation and chrome) and phase 2B (tabs and panes, the keyboard help, the leader panel and command line,
Start work) are built; phase 1 is: tokens (`Theme`), the shared components (`Sources/HeedApp/Theme/Calm.swift`),
the top bar, the status card, key caps behind one switch (`KeyVisibility`), HINT showing labels and keys, and the
section layout. The later phases redraw the views.
