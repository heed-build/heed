---
navigation_title: Worktrees
description: Browse's Worktrees tab, every worktree of a repo (or of every repo), and how they come and go.
---

# Worktrees

Every task gets its own worktree, and the **Worktrees** tab of [Browse](../github/browse.md) lists them. `gb` opens
Browse, and `⇥` (or a click on the tab) switches a repo between **Issues & PRs** and **Worktrees**. The rail on the left
picks what the table lists: a repo shows its own worktrees, an org shows its repos', and **All checkouts** shows every
one, grouped by repo. A slim row over the table has the repo's tabs, how it stands and its actions (see [Repos](repos.md)).
Cleanup is pinned at the foot, so a long list scrolls under it. Above the list sits the [shared filter](../sessions/filtering.md) (`repo`, `host`, `dirty`, `sync`, `pr`, `idle`).

![Worktrees: the rail, the repo's header, its worktrees and cleanup at the foot](../images/shots/worktrees/repos.png)

`j` `k` move through the worktrees, and a click on the rail picks the repo or org.

![All checkouts, grouped by repo](../images/shots/worktrees/repos-all.png)

Each worktree row shows its branch with its path small below (and its host, when it is on one), the session working
there with its agent and state, its changes (ahead, behind, uncommitted files), its pull request, and when you last
touched it. A worktree with no session says so, and `↩` [imports](importing.md) it right there.

| Key | |
|---|---|
| `⇥` | Back to the repo's Issues & PRs |
| `j` `k` | Move through the worktrees |
| `]o` `[o` | Next and previous scope in the rail |
| `a` | [Add or clone](repos.md#add-or-clone) a repo |
| `↩` | Open the worktree's session, or [import](importing.md) it when it has none |
| `s` | Open a shell in the worktree, in a new tab |
| `R` | Show the worktree in Finder |
| `dd` | [Remove](removing.md) it |

The same four are the dock at the foot of the list, for the worktree under the cursor: **Open session**, **Open shell** and
**Reveal** in one row, and **Remove** in red under a line of its own. The repo's own checkout is never removed, so its
Remove shows a lock.
| `o` | Start work in the repo under the cursor |
| `dd` | [Remove](removing.md) the worktree (asks first) |
| `v` | Select rows, then `d` remove, `y` copy paths, `o` open or import |
| `M` | [Set up](../autopilot/repo-setup.md) get it merged and get it green for the repo |
| `S` | The repo's detected [setup](setup.md): approve, edit or never |
| `gR` `⌘O` | The repo on GitHub; its folder in Finder |
| `gC` | [Clean up worktrees](cleanup.md) now (asks first) |
| `r` | Rescan for repos |
| `{` `}` | Previous / next repo in the table |
| `/` | [Filter](../sessions/filtering.md) by repo, branch, path or agent |

A filter matches the part of a path below its root (the worktree root or a repo root from `[worktrees]`, else your home
folder), so `code` does not match every worktree under `~/code`. What matched is marked in the branch and the path.

![Worktrees filtered by fix: the matches marked in branch and path](../images/shots/worktrees/repos-filtered.png)

## In this section

- [Repos and their cards](repos.md): add or clone a repo, and where heed finds repos.
- [Setup](setup.md): what a new worktree gets before its agent starts.
- [Importing](importing.md): bring worktrees made outside heed in as sessions.
- [Removing](removing.md): remove a worktree by hand, and what heed never removes.
- [Cleanup](cleanup.md): remove worktrees nobody has touched for a while.

**Next:** [Diff](../diff/index.md).
