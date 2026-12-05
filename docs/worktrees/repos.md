---
description: The rail and the repo's header in Browse, adding or cloning a repo, where Heed finds repos, their order and colours.
---

# Repos

## The rail and the repo's header

Repos live in [Browse](../github/browse.md)'s rail, under **Repos**: your orgs and, under each, the repos you have
checked out, each with how many issues and PRs it holds. An amber ◆ beside a repo says a session there needs you. The
glyph-only **+** on the header is [Add or clone](#add-or-clone), and the foot of the rail says where heed looks for
repos (`r` rescans).

A rescan keeps what is on screen and commits only what changed. It reads the open sessions' worktrees first, then the repos
you are looking at, then the rest, with about one git process per core at a time; hosts are asked beside it, so a slow
host never delays the local ones. `r` again starts it over.

Pick a repo and two rows head its lists. On the first, the tabs **Issues & PRs** and **Worktrees** (`⇥` switches); under
them the repo's tile and name, and at the right how it stands, as one group of quiet items each led by a glyph:

![A repo's header: its tabs, main against origin, merging and green, the hosts, and its actions](../images/shots/worktrees/repo-header.png)

- **main against origin**: `main ✓` when the main checkout is level with its upstream and clean, `main ↓3` when it is
  three commits behind, `↑` for commits ahead and `*` for uncommitted changes. This is what the last scan read, as of
  your last `git fetch` there: Heed does not fetch for it. A repo without a GitHub remote says **no remote**.
- **merging and green**: where get it merged and get it green stand: **not set up** while both are undecided, **merging ⚠**
  when its setting does not work on GitHub. See [Setting up a repo](../autopilot/repo-setup.md).
- **also @host**: the [hosts](../hosts/index.md) that have the repo too.

On the right are its actions as glyphs, each with its key in the tooltip: refresh (`r`: asks GitHub on Issues & PRs,
rescans on Worktrees), the repo on GitHub (`gR`), its folder in Finder (`⌘O`) and **Set up** (`M`), which opens the
set-up flow as a dialog.

## Add or clone

`a` on the Worktrees tab, the **+** on the rail's Repos header (or `+` in Browse), or `:repo.add` opens one dialog for every way a
repo gets here:

![Add or clone: your GitHub repos and your orgs', newest push first, each saying where it already is](../images/shots/worktrees/add-repo.png)

- **The field** takes `owner/name`, a GitHub URL or a path. Words narrow the lists below, on the repo's name or its
  description. An `owner/name` or URL no list has is looked up with a read-only `gh repo view`, as Start work's
  [repo search](../start-work/repos.md#a-repo-heed-does-not-know) does. A path switches to the folder tab.
- **The tabs**: **Your GitHub** is your repos and every org's together, then a tab per org, then **A folder on this
  Mac**. The lists come from `gh repo list` (read only), newest push first; Heed keeps the last answer and asks again
  when the dialog opens, at most every 15 minutes, off the main thread. `⇥` and `⇧⇥` move between tabs.
  With many orgs the chips stay on one line each and fill at most two rows: the orgs with the most repos first, the
  rest behind a **+N more** chip. Click it or press `⌃o` for a list you can type into to find an org (`↓` `↑` move,
  `↩` chooses, `⎋` closes the list before it closes the dialog). The org you choose gets its chip in the rows, and `⇥`
  walks every org, shown or not, in the order of the chips.
- **Here** says where each repo already is: its folder on this Mac, **@host only** (it is on a host, not here), or
  **clone**. Archived repos are dimmed.
- `⌃n` `⌃p` (or `↓` `↑`) move, and `space` picks several.

![An org's tab: its repos alone](../images/shots/worktrees/add-repo-org.png)

![Sixteen orgs: two rows of chips, the rest behind +9 more](../images/shots/worktrees/add-repo-many-orgs.png)

![The +9 more list, ready to filter](../images/shots/worktrees/add-repo-many-orgs-menu.png)

![acme/an typed, two repos picked](../images/shots/worktrees/add-repo-picked.png)

Under the list, **Get it ready** holds three switches, on by default: trust the folder for Claude Code, trust the repo's
mise config (only what it asks for: `[env]` and hooks), and install its tools now (`mise install`, once, in the main
checkout). `⌃1` `⌃2` `⌃3` turn each off. They run once the repo is here, and a session started meanwhile waits for them.
Turn them off and the first session asks instead, in its [getting-ready card](toolchain.md#the-first-session). The
repo's [Toolchain page](toolchain.md#the-repos-page) shows where each stands.

![Get it ready: the three switches under the list](../images/shots/toolchain/add-repo.png)

The footer picks the root to clone into (one of `repo_roots`, `⌃r` cycles them) and what happens after (`⌃t`). `⌘↩`
(or `↩`) clones each picked repo that is not on this Mac with `gh repo clone` into the root, adds the ones that are, then
goes to the first in the rail and does the **then**:

- **set it up** (the default): [Repo setup](../autopilot/repo-setup.md) for get it merged and get it green.
- **start work**: Start work, with the repo picked.
- **just add it**: nothing more.

The default is a setting, **Settings › Worktrees › After adding a repo**, or in `config.toml`:

```toml
[worktrees]
after_add = "setup"      # setup | start_work | add
```

A repo no list has, typed as `owner/name`, clones the same way once GitHub has answered:

![A repo no list has: looked up on GitHub](../images/shots/worktrees/add-repo-typed.png)

On the folder tab, the field completes folders with `⇥` (`⌃w` goes up one), and says whether a git checkout is there.
`⌘↩` adds it in place; a folder outside `repo_roots` is kept in `repo_paths`.

![A folder on this Mac: a checkout found at the path](../images/shots/worktrees/add-repo-folder.png)

`:repo.add <path>` adds the repo at a path without the dialog.

## Where repos come from

Heed scans `repo_roots` (two levels deep) for git repositories, and lists every worktree added to them.

```toml
[worktrees]
repo_roots = ["~/Projects", "~/code"]
repo_paths = []          # repos outside the roots, added by path
```

When it finds none, the Worktrees tab says where it looked and offers the next step: add or clone a repo, add the folder your repos
are in (Settings › Worktrees), import a worktree by its path (its repo comes with it, into `repo_paths`), or scan again.

![No repos found yet: where heed looked, and the ways on](../images/shots/worktrees/repos-empty.png)

## Order and colours

- **Order.** Repos with the most worktrees come first, then by name; All checkouts groups the worktrees in the same order, and
  Start work ranks those repos higher too.
- **Colours.** Every org has a colour, and its repos inherit it. Set them in Settings (`⌘,`) or in `config.toml`:

```toml
[orgs.acme]
color = "teal"      # teal, pink, lime, orange, periwinkle, sky

[repos."acme/docs-toolkit"]
color = "orange"
```

Org avatars are fetched once and cached; repos without a GitHub remote get a letter tile.
