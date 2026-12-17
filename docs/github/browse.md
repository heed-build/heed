---
description: Search the issues and PRs of an org or a repo on GitHub, see heed's read of each, and put an agent on one or a group.
---

# Browse

`gb` opens the issues and pull requests of an org or a repo, searched on GitHub, with the thread beside the list and four
agents a key away. **For you**, the first of the rail's Queries, is where the work that comes to you is: what waits on you, what is
new since you looked, your review requests, what is assigned to you, where you are mentioned and your PRs. Read this
page top to bottom and you know what Browse can do.

![Browse: queries and scopes on the left, the list in the middle, the thread and the agent buttons on the right](../images/shots/github/browse.png)

Browse asks GitHub when you ask: when you enter it, change the scope or the query, press `e` for older items or `r`
to refresh. It never asks on the sync's poll. What it fetched last time draws first, and the fresh answer replaces
it.

## Browse works inside what you have checked out

Browse searches the **orgs and accounts you have checked out a repo of**, on this Mac or on a host, and nothing else.
heed reads that list from your repos each time (it keeps no copy), so cloning a repo adds its org at once and removing the
last one takes the org away.

- **No scope means all your checkouts.** A query with no scope of its own (the starter queries, a fresh install) runs
  inside every org you have a checkout in. The chip over the list says *All checkouts* and how many orgs that is. GitHub
  limits a search to 256 characters, so many orgs are searched in groups of at most 240 characters, up to six, and the
  counts are added up; past six groups the line over the list says so, and `⌘K` narrows to one org.
- **A scope or a place you type wins.** A saved query with its own `org:` or `repo:` is neither widened nor
  narrowed by the scope you are in. Picking a scope replaces the default, and the query you are on goes with you.
- **An org with no checkout is refused, not searched.** Pick it, or type `org:`, `repo:` or `user:` for it, and the list
  says *`<name>` isn't checked out*, with a button that opens Add or clone on that name. Nothing is sent to GitHub. A repo
  of an org you have checked out something of is allowed, since Browse searches an org as a whole.
- **A checkout on another host is not one of Browse's.** Browse asks github.com. A repo whose `origin` is on GitHub
  Enterprise, GitLab or anywhere else is left out, so it can never be searched as the github.com repo of the same name
  (another `acme/app` may exist there). Where it would have counted, Browse says why: *acme/app is on ghe.corp, not
  github.com: Browse only searches github.com*, on the list when you pick its org, on the quick jump's row for the org
  and in the rail count's tooltip. An SSH alias in the remote (`git@github.com-work:acme/app`) is taken to be
  github.com, since heed cannot read your SSH config's meaning for it.

  ![Browse when the only checkout is on another host: the list says why](../images/shots/github/browse-other-host.png)

- **With nothing checked out,** the list says *Check out a repo first* with the same button, and the rail's counts are
  dashes.
- **Browse never searches all of GitHub.** The check is in the fetch itself, so no key, saved query or typed filter can
  get around it.
- **The cache follows.** Shortly after launch, and again when your checkouts change, heed quietly drops the issues and
  pull requests of orgs you have no checkout in from Browse's own cache (`browse.sqlite`). Saved queries, pinned scopes and
  heed's reads stay (a read costs a model call, so it only leaves with its 90 days). The cache is never pruned before
  your repos have been scanned once after launch, the list of orgs is read again before every batch of deletes, and a
  prune that is already running stops when your checkouts change instead of finishing on an old list.

## For you

`gF` (or the rail's **For you**) opens the work that comes to you. Each entry is an ordinary Browse query over the same
scope, with the same list, the same thread and the same `F` `I` `C` `R`: it is not a separate place.

| Entry | What GitHub is asked |
|---|---|
| **Waiting on you** | Review requested of you, changes requested on your PRs, and what is assigned to you (three searches, merged) |
| **New since you looked** | What involves you or asks your review, and changed after you looked ([below](#new-since-you-looked)) |
| **Review requested** | `review-requested:@me` on pull requests |
| **Assigned to you** | `assignee:@me` |
| **Mentioned** | `mentions:@me` |
| **My PRs** | Your open pull requests |

![For you: what is new since you looked, each with why it is here](../images/shots/github/browse-foryou-new.png)

Every search runs inside what you have checked out (see above), is capped to the last 3 months like any other, and goes
through the same gate: For you never searches all of GitHub. GitHub's search has no OR across these qualifiers, so an
entry that needs several asks each and merges the answers, a thread once. A row says why it is there as chips (*review
requested*, *your PR*, *changes requested*, *CI failed*, *assigned*, *mentioned*, *merged*). The filters you add with `/`
go into each of the entry's searches, and `x` takes the last of them off.

The numbers in the rail come from each entry's last answer. While Browse is in front, heed asks for one entry about
every 5 seconds, the oldest first, and none that is younger than 5 minutes. There are no rules to write and nothing is
summarised, snoozed or muted: an entry is a query, and what is not there is not what it asks.

### New since you looked

Heed keeps, per thread, when you last looked at it, in `browse.sqlite` on this Mac (never on GitHub). A thread is new
when it changed after you looked and the last comment or review on it is not yours:

- **The first time**, everything that was already there counts as seen: nothing is new before you first opened For you.
- **Opening a row looks at it.** Its blue dot goes, and the row stays in the list until you ask again or leave the entry.
- **Your own comments never undo a seen.** You comment on a thread you looked at, and it is not new again; someone's
  answer after yours is.
- **`Z`** (or *all done* over the list) looks at everything new at once.


Three panes, left to right (the first screen above shows them; this is the rail with two of its groups folded):

![The rail with Queries and Repos folded, each showing how many rows it hides](../images/shots/github/browse-rail-folded.png)


- **The rail.** Your repos lead and fill the rail (All checkouts, then the orgs and repos), and scroll when there are many. Clamped at the foot, under a hairline, are **Queries** (For you, then the queries you keep) and Autopilot; they stay where they are while the repos scroll. Queries folds on its header, and a window shorter than about 900 points folds it until you open it (a choice you make stays); open, its rows take at most 40% of the rail and scroll inside past that. Keys and clicks follow the same order, repos then queries then Autopilot. The button in the rail's header, or `zl`, folds the whole rail to glyphs with a dot where something is new, and it stays folded after a relaunch. Each group (Repos, Queries) folds on its own too: click the header, and a folded group shows how many rows it hides (`4 ›`). Which groups are folded is kept on this Mac.

![The rail in a tall window: repos on top, Queries open over Autopilot at the foot](../images/shots/github/browse-rail-tall.png)

![The rail in a short window: Queries folded to its header over Autopilot](../images/shots/github/browse-rail-short.png)

- **The list.** Above it, one card holds the query: the search row on top, with its hint (`/` searches GitHub, typing filters this list) and an options button (sort, show older, refresh, keep the query), and under it the query as chips (the scope, the type, the age and each filter you added) with **+ filter** last. A chip that is the list's standing default is quiet; one you added or changed is blue, with its ✕. At half and third widths the chips wrap under the search row. One row per issue or pull request, a branch glyph for a pull request and a dotted circle for an issue, newest update first. A list of one repo leaves the repo's pill off
  its rows, since the header names it; a list of several repos (All checkouts, an org, a query of your own) keeps it.
- **The reader.** The thread under the cursor, as GitHub renders it, with heed's read, and under it the dock: the agent buttons, pinned at the foot. On a pull request the thread also lists its checks: one line for what passed, then only the ones that failed or still run.

![The filter card: the search row, then the query as chips, the ones added in blue](../images/shots/github/browse-filter-chips.png)

Over the list and the reader, a repo has a two-row header: the tabs **Issues & PRs**, **Worktrees**, **Autopilot** and
**How we work** as one group of buttons, and under them the repo's tile and name. At the right of the name is how the repo stands, as one group
of quiet items each led by a glyph (the branch against origin, merging, green, the hosts that also have it), then its actions as
glyphs, each with its key in the tooltip: refresh (`r`), the repo on GitHub (`gR`), its folder in Finder (`⌘O`) and
**Set up** (`M`). `⇥` (or a click) switches to the repo's [Worktrees](../worktrees/index.md), the old Repos view, which
keeps the rail and the header; the rail then picks which repo's worktrees it lists. See [Repos](../worktrees/repos.md)
for the header's facts.

![Browse on a repo: the rail, the repo's header with its tabs, the list and the reader](../images/shots/github/browse-repo.png)

**Queries** are searches you keep, and **For you** is the first of them, built in: its chevron opens its six lists (a click on the row opens the first). The **+** on the header keeps the query you are on (`S`). heed starts you with five: *Agent-ready* (open items heed read as ready for an
agent), *Assigned to me*, *Bugs nobody touched*, *Good first issues* and *Stale 30d+*. Each has a glyph and a tint:
heed picks the glyph from the query's main filter (a bug for bug labels, a sprout for good first issues, a clock for
stale, a flag for a milestone, a person for an assignee, a bolt for agent-ready, a pull for pull requests), and you
can change it when you save. The number beside a query is what GitHub counts for it inside the scope you are in (a dash when Browse would not search it), refreshed slowly in the
background while you are in Browse. A blue dot marks a query with news; `]q` and `[q` step through the queries.

**Repos** say where the search runs. On its header, the order button sorts the orgs and the repos under them by open items, by name or by most recent activity (`zO` takes the next order, or `:browse.repos.order name`), the refresh button asks GitHub for the counts again (`zR`), and the bordered **+** is [Add or clone](../worktrees/repos.md#add-or-clone)
(`+`), an amber ◆ beside a repo says a session there needs you, and the foot of the rail says where heed looks for repos.
*All checkouts* (a dashed square) comes first and is the default; the orgs you
have checked out follow, and an org you pinned but have no checkout in is dimmed with a dash for its count. Under an org the rail leaves out the repos with nothing open and says how many
(*Show 1 repo with nothing open*); the repo you are in, and a repo not searched yet, stay. The shape says what a scope is:

| Mark | Scope |
|---|---|
| Filled square with the initial | An org or your own account |
| Outlined small square with a tick, first under its org | *Only my N repos*: the org's repos you have checked out ([below](#only-my-repos)) |
| Outlined small square, indented under its org | One repo |
| Filled square with a filter glyph | An org view: an org narrowed by language or archived state ([below](#orgs-with-very-many-repos)) |

**Clicking an org** picks it as the scope and opens it, which shows what is under it: *Only my N repos*, then the
repos you have checked out, as outlined small squares. Clicking the org that is already the scope closes it again,
and clicking another org opens that one without closing the first. The chevron at the right of an org opens or closes it and
leaves the scope alone. An org opens by itself the first time you go there; once you close it, it stays closed.
Which orgs are open is kept on this Mac. `za` opens or closes the org you are in, and `]o` and `[o` step through the
scopes. A scope joins the rail when you go there, and the rail keeps it. The half-width icon rail keeps its one square
per scope, and the sheet at a third width shows the same tree as the rail, scopes first and the saved queries after them.

![The rail with acme and globex open: Only my 4 repos leads under acme and is the scope](../images/shots/github/browse-rail-expanded.png)

### Only my repos

An org can be too big to browse whole while you work in three of its repos. *Only my N repos* under an org (and
a row of that name in the quick jump) searches just the repos of that org you have checked out. The scope chip
says so (*acme · only my 3 repos*). heed keeps only the org's name and the fact that it is this scope: the repos are
read from your checkouts each time, so a clone or a removal changes the next search and nothing is a snapshot. A long
list of repos is split into several searches that each fit GitHub's limit, their counts are added up and their items
merged; each search backs off on a failure the way the whole-org search does. It is the same rule as the rest of
Browse: every repo it names is checked out, so nothing outside what you have checked out is searched.

### Quick jump

`⌘K` (or `gj`, as in "go jump") opens the jump, the one dialog for "get me to X" and "find Y". Type to find a saved query, an org or account, or a
repo of one. Saved queries lead, the ones you ran last first, each with its count; `↩` runs one. Orgs list their repo
count, and an org with repos checked out has an *acme · only my 3 repos* row right after it. Matching repos follow
(six at most) with *cloned ✓* or *not cloned* and how many items are open. `↩` goes there.
A repo that is not cloned still browses: only starting an agent on it asks to clone first.

When what you typed matches none of them, the last row is **Search GitHub for “…”**, and `⌘↩` picks it at any time.
The words go to the add-filter card, so the model reads them into filters first (*Understood as*), or, with `[llm]`
off, they search as text. `⌘F` and `/` work as before.

![The quick jump: an org with 1,240 repos, two matching repos, and the offer of a view of its own](../images/shots/github/browse-scope.png)

### Orgs with very many repos

Browsing every repo of a big org is slow and mostly noise. An org with more repos than `many_repos` (200 by default)
gets a card in the jump instead of a plain go: **Create `<org>` view**, or **Browse all anyway** (`⌃B`). An org view is
the org narrowed by a language and by archived or not. heed stores nothing but those two filters, and GitHub applies
them on every search, so the view never goes stale. The builder counts the matching repos live as you choose. `:browse.view.new`
makes a view of the org you are in.

![Creating an org view: a language, archived or not, and the repos that match now](../images/shots/github/browse-org-view.png)

## The list

![One screen of rows: type, repo, title, labels, heed's read and the verb it suggests](../images/shots/github/browse.png)

Each row is two lines: the item type (`IS` issue, `PR` pull request), its title and number, then a quiet line with its
labels and a few tags: *assigned to you*, *open PR* when an issue has a linked pull request, *draft*. A repo's lists name
the repo in the header; a list that mixes repos names it on the row. A cloud means the repo is not cloned on this Mac.
On the right:

- **Readiness:** a chip (`82% ready`) only when heed has read the item as ready for an agent; the full read (class, size,
  the agent-ready percentage) is in the reader's card. A spinner shows while heed reads it.
- **The verb heed suggests,** on the quiet line, when heed has one, and **the age.**

Above the list a line says how many items are open and the cap: *47 open · last 3 months*, with **Show older** beside
it. Browse searches items updated in the last 3 months (`max_age_days`). `e` lifts the cap for the view you are in, and
`e` again puts it back. A query with its own *Activity* filter ignores the cap. A search brings in at most 300
items.

`T` cycles the sort: updated, created, comments, oldest. `⌘F` narrows the rows by words over titles, repos and labels.

### Open it on GitHub, copy its link

`gB` opens the item under the cursor on GitHub, whatever the reader shows (a run included). With items picked it opens
every picked item, and above five it asks first (`↩` opens them, `⎋` cancels). The reader has the same thing as a
**GitHub** button with its key beside the title, and a click on the repo or the number above the title opens the item
too. On a narrow window the button is in the reader's `···` menu as well.

![The reader's GitHub button, with its key](../images/shots/github/browse-open.png)

`y` copies the item's link and `Y` copies `org/repo#number`, one per line for every picked item; `y` in VISUAL copies
the links of the range. `gR` opens the item's repo.

### Right-click

A right-click on a row opens a menu of what the keys do, with each key beside it: open on GitHub, copy the link and the
reference, the agent choices, a session or a goal from it, read it, pick it, and the writes to GitHub (label, assign to
you, comment, close). The agent choices lead with the one heed suggests, with its reason under it; those that do not fit
are greyed with the reason (*Not a feature, so Fix fits better here.*). On an open pull request they are Get it green,
Get it merged, Review and Chat (without Review on a PR you opened, below).

![A row's right-click menu](../images/shots/github/browse-menu.png)

A right-click on a row that is not picked acts on that row alone, whatever is picked. A right-click on a picked row acts
on all the picks, and the menu then leaves the agents out, which take one item. A GitHub write from a menu on one item
shows its confirm step in the reader, as for picks.

In the rail, a right-click on a saved query offers Rename, Delete, Move up, Move down and Refresh count; on an org it
offers Open org on GitHub, Expand or Collapse, and Only my N repos.

## Staying current

Browse asks GitHub again for the view you are on when you come back to it, so the list is not as old as your last
look. Three things count as coming back: switching to Browse, the app coming to the front while Browse is the view,
and the window regaining focus. Each asks only when the last answer for that same scope and query is older than
`refresh_after` seconds (a minute), never while an earlier ask is still running, and it waits longer after each
failure. Heed never raises a window or takes focus for it.

The ask is quiet: no spinner, only *updated 2m ago* at the end of the line over the list. What came back lands in two
parts:

- **Rows you can see change in place, at once.** A new comment count, label, title, state, check or review changes on
  its row and nowhere else, even while an item is open. A row that was touched keeps its place until you refresh.
- **New, gone and reordered rows wait while you hold an item.** When the item under the cursor is in the reader, items
  are picked, the reader is pushed, a run is working, or a sheet or form is open, a slim banner appears over the list,
  such as *3 new · 1 gone · 5 reordered*. `r` (or a click on **Refresh**) applies it without asking GitHub again. The
  cursor stays on its item, picks stay picked, and the new rows get a blue dot until the next answer. When the item
  under the cursor is gone, the cursor moves to the nearest row and heed says so. Picked items that are gone are
  dropped and counted. With nothing held, the list takes the answer at once.

![The banner over the list: rows that came, went and moved while an item is open](../images/shots/github/browse-refresh-banner.png)

When an ask fails, a banner says *Could not refresh* and why, and `r` tries again; the list you had stays as it was.
Offline, the cached list stays untouched. A checkout change (a clone, a removal) while another view is in front asks
nothing: the answer is marked stale and Browse asks when you next come back to it.

Two settings: `auto_refresh` turns this off (entering Browse then still asks, as it did), and `refresh_after` is the
seconds an answer stays fresh.

## Filtering

`/` opens the filter builder over the list. A query is a scope and a row of filters (the chips above the list), each
of which becomes a GitHub search qualifier.

**GitHub decides what it can see and heed does not.** Browse keeps a thread's title, its first ten labels and first
five assignees, not its text. So a word in a body, an eleventh label, or a merged pull request under *Closed* is
GitHub's call: what GitHub listed for the query on screen is never taken off by heed's own check of those fields
(counts over the list are of what is shown). Before an answer lands, the cached rows are narrowed by what is known.
Only the heed fields below are always judged here.

**Free text is words, never filters.** What you type as words (or *search as text*) is sent as words: `org:other`,
`-label:bug` or a stray `"` cannot become a qualifier, so no text can take a search out of the orgs you have checked
out. A word with a colon or a leading dash is quoted, stray quotes are dropped, a whole `"quoted phrase"` stays a
phrase, and a query that carries such a word in its text is refused like any other place that is not checked out.

Above the list sits the field every list shares, `⌘F` types in it: words match the title, repo and labels of what the
query already holds, and `type`, `state`, `age`, `label`, `author`, `assignee`, `repo` and `readiness` tokens narrow it
without another call to GitHub (see [Filtering](../sessions/filtering.md)). `/` stays the builder here, which asks GitHub
for more; the field only narrows what is on screen.

![The filter popover: what you typed, what heed understood, and the fields to add one by hand](../images/shots/github/browse-build-type.png)

**The fields:** Label, Type, State, Assignee, Author, Repo, Age, Activity, Linked PR and Milestone, the
three heed fields (class, size, agent-ready), **heed: from** ([external contributors](#external-contributors) or
trusted authors), and GitHub query. Type to narrow the list of fields, or press `1` to `9`
for one.

**There is no Project field.** heed cannot read the Projects an item is on (that needs a GitHub token scope its
default token does not have), so a filter on them could only ever show nothing. A raw `project:owner/N` in a GitHub
query works only for classic Projects, and GitHub does the matching; a saved query that already has one keeps running,
with the chip as it was.

**Value pickers show counts.** Pick a field and a list of its values appears, each with how many of the items you
have would match. Label takes several values and reads them as *any of*, *all of* or *none of* (`⇥` switches).
Under the list, *would match 7 of 10* updates as you tick, with bars by age, and the GitHub query it makes. `↩`
applies, `⌘C` copies the query, `⌘S` saves it.

![The label picker: three modes, counts per label, the live match count and the raw query](../images/shots/github/browse-build-edit.png)

**Say it in words.** Type a sentence that is not a field name, for example *agent ready bugs nobody touched*, and
`↩` sends it to heed's cheap model tier. The card *Understood as* shows the filters it made. Nothing hides behind the
sentence: a field heed does not know, or a value out of range, is dropped and listed with its reason, and you can
edit the tokens (`⇥`) before you apply. `⌘↩` searches the words as text instead. With model calls off
(`[llm] enabled = false`), words are searched as text.

**The raw GitHub query** is always one step away: pick GitHub query to see, edit and paste the search syntax.
What heed does not model (`sort:`, `no:assignee` and the like) stays as written.

**Heed fields filter locally.** Class, size and agent-ready narrow what GitHub answered, on this Mac, using heed's
read. They never go to GitHub, and an item heed has not read matches none of them. **heed: from** needs no read: it
keeps only the items from external contributors, or only those from authors heed trusts, and it works in a saved query
like the others.

**Save as query** (`S`, or `⌘S` in the builder) takes a name, a glyph (`⇥`) and a tint (`⌃T`) and puts the query in
the rail. `N` renames the query you are on, `D` removes it, `]Q` and `[Q` move it. `x` takes the last filter off.

![Save as query: a name, a glyph and a tint](../images/shots/github/browse-save.png)

## heed's read

![The reader's card: class, size, agent-ready, a TL;DR and a possible duplicate](../images/shots/github/browse-read.png)

For each item heed writes a read: its **class** (bug, feature, docs, question or chore), its **size** (S, M or L), how
**agent-ready** it is (0 to 100: a clear repro or acceptance, bounded, no design decision pending), a **TL;DR**, and
**possible duplicates** among the other items of the repo. Duplicates come from the titles, not from the model.

The read is local. heed keeps it in `browse.sqlite` on this Mac for 90 days and never writes it to GitHub. A read
belongs to the item as it was: when the item changes, the card says *stale* and keeps the old read, dimmed, until
heed writes a new one. The card always says its state: up to date, stale, reading, queued, failed and why, or off.

**When heed reads:**

- **Ahead:** the top 20 rows of the view, once the view settles (`read_ahead`), and the item under the cursor.
- **On open:** the item under the cursor once it rests.
- **On demand:** `U` reads the item under the cursor, or every picked item, one at a time, and reads again if it is stale.

`reads` in `[browse]` chooses *ahead*, *open* or *off* (only `U`). Reads are model calls: they follow `[llm]`, so
they stop when model calls are off and ahead and on-open reads stop at the daily cap. `U` goes past the daily cap.

## Fix, Implement, Chat, Review

The dock at the foot of the reader holds the item's actions, all of the same weight (heed marks none as the default).
Its tab, at the top right, names the item (`#4937 · open`). An issue has **Chat**, **Fix**, **Implement** and **Review** as
two by two, with a line under them to say what to do in your own words. A button that does not fit shows a lock in place of its
glyph and says why on hover.

| Key | Does |
|---|---|
| `F` Fix | Reproduces the bug, fixes it, tests it and opens a PR. Comments on the issue. On a PR it is Get it green (below) |
| `I` Implement | Builds what the issue asks, with tests, and opens a PR that closes it |
| `C` Chat | Asks questions, finds the cause, drafts a reply. Edits nothing |
| `R` Review | Reads the diff, runs the tests and drafts a review for you. Not shown on a PR you opened (below) |
| `t` | Tell an agent in your own words what to do |
| `w` | Only the items with an agent on them, and back |
| `W` | Only the items a session was started from, and back |
| `O` | Only the items that are in a goal, and back |

**What heed suggests:**

| The item | Suggested |
|---|---|
| Closed or merged | Chat; the others are off |
| An issue heed has not read | Nothing; Fix and Implement wait for the read |
| A question, an issue under 50% agent-ready, or one with a PR already linked | Chat |
| A bug at 50% or more, no linked PR | Fix |
| A feature, docs or chore item at 50% or more, no linked PR | Implement |
| A PR whose review is requested of you | Review (not on a draft) |
| Your PR with failing checks or changes requested | Fix, addressing the feedback |

heed's suggestion (above) is in the button's tooltip and in the tab's, not in a button's look. Implement never fits a PR. An agent action works on one item: with several picked,
`F` `I` `C` `R` say so.

**Review is not shown on your own PR.** GitHub does not let you approve or request changes on a pull request you opened,
so on one heed leaves Review out altogether: no button (the other three share the row), no entry in the right-click menu,
and it is never the pill on the row (Chat or Fix, as before). `R` there says *You opened this pull request: Review is for
other people's work* and starts nothing. The login is compared without regard to case; when heed does not know who you are
yet, nothing is hidden.

**On a pull request** the dock has **Get it green** (`zg`, and `F`), **Get it merged** (`zm`),
Review and Chat, two by two, and no line to type in; the checks are listed in the thread above it. A helper at work on the PR shows
there as one quiet line with the working glyph, not a box. Get it green and Get it merged are not runs in the reader. They turn on the modes
[get it green and get it merged](../autopilot/green-and-merged.md) already has (each press cycles off, ask, auto; the card shows the mode that is on), so the PR
also shows in Autopilot, and heed asks before it pushes. heed suggests Get it green on your PR with
failing checks or requested changes, and Get it merged on your PR once checks are green and nobody asks for changes.
Get it merged is on offer on someone else's PR and waits for green first; it is off on a draft. A PR that is closed
or merged gets Chat only.

![Fix running: its feed, the temporary worktree and the way to keep or close it](../images/shots/github/browse-run.png)

**Where it runs.** The agent runs in a temporary worktree, named `issue-<number>-<hex>` for an issue and
`pr-<number>-<hex>` for a PR, on a branch `heed/browse/<name>`, under the same root as helper worktrees. The reader
is split in two: the issue or PR stays on top, so you can keep reading what the agent is working on, and the run's
feed sits below it: what it read, edited (with the diff), ran, tested, commented, pushed and opened. Closing the run
(`⎋`) removes the worktree and its local branch; a branch it pushed stays on GitHub. A worktree that holds work
nothing else has, commits no remote has or changes not committed, is not removed: the run closes, and the reader shows
a card (below) until you deal with it.

![A closed run whose worktree was kept because it holds commits that were never pushed](../images/shots/github/browse-close-kept.png)

The card says how many commits are not pushed and where the worktree is kept. Push it from there, keep it as a session
(`s`), discard it (`X` twice, within a few seconds), or dismiss the card with `⎋`, which leaves the worktree where it is.
When git itself will not remove the worktree (it is locked, say), the card keeps the run and says so in git's words
instead.

![A closed run whose worktree git would not remove](../images/shots/github/browse-close-stuck.png)

Keeping a run as a session (`s`) leaves its card on screen until the session exists: if git cannot move the worktree
the run turns *failed* with git's words and the worktree is still where it was; `⎋` then closes it by the same rules as
any run (never over work nothing else has). A run that cannot start (its item left the list, the agent or its setup did
not start, its worktree cannot be made) fails the same way, with its agent closed and a worktree no agent worked in
removed. `[pilot] run_timeout` is the time one turn may take, so a turn you steer into gets the whole time again.
A bulk form takes a paste only while it is asking for text; at its other steps `⎋` always leaves it.

**What it needs.** A run talks to its agent over [ACP](../autopilot/helpers.md#how-heed-talks-to-them), which the agent's
own command line does not speak, so for claude heed needs the ACP adapter on your login shell's `PATH`:

```sh
npm install -g @agentclientprotocol/claude-agent-acp
```

Without it a run stops at once and says `claude-agent-acp is not installed`, with that command. opencode and gemini
speak ACP themselves and need nothing extra; codex needs `codex-acp`. heed never installs an adapter. Sessions you
start with Start work run the agent directly and do not need it. The adapter table, and `[helpers] command` for running it
through `npx -y` instead, are in [Helpers](../autopilot/helpers.md#which-agent); `[browse] agent` picks the agent a run uses.

**Which items have an agent.** A row with a run on it is tinted in the run's colour (stronger under the cursor) and
says what it is doing (*Fix · working*). While there is any, a *● N with an agent* toggle appears at the right of the
count (`w`) and narrows the list to those items. It goes away with the last run.

**Work started from an item.** An item remembers what became of it. A session started from it (it closes the issue,
tracks the PR, or was started with the issue linked) and a goal that holds it as an item show as *session* and *goal*
tags on its row, and as links under heed's read in the reader (*Started from here*), which open the session or the goal.
heed derives this from what sessions and goals already keep, so it covers work started before this and needs no
storage. Beside the agent toggle, *N from sessions* (`W`) and *N in goals* (`O`) appear at the right of the count,
each only while some item qualifies, and narrow the list the same way. A session that was closed is not listed.

**Clone first.** When the repo is not on this Mac, the run opens with a card: `↩` clones and starts, `c` only clones,
`d` picks the folder, `⎋` is not now.

![The clone card: clone and start, only clone, or choose the folder](../images/shots/github/browse-clone.png)

**Agent runs: Chat by default.** Out of the box, **Chat is the only agent action in Browse.** Fix, Implement, Review and Get it green are greyed out
(the lock says *Agent edits are off*; set `[browse] runs = "full"` to allow them), Chat leads wherever one of them would have, and
`s` (keep as a session) refuses, because a kept run is a full session. The lock's tooltip says so. `F`, `I`,
`R`, `t`, the right-click menu and the bulk actions all follow the same rule, and a write verb that is somehow asked for
stops with a message, not silently.

![The four buttons with agent edits off: Chat on offer, the others greyed with how to turn them on](../images/shots/github/browse-runs-chat.png)

A Chat has no GitHub login: it runs with heed's scrubbed environment (the same one an untrusted author's run gets: no
`gh`, ssh or cloud logins), whoever wrote the item. Since the agent cannot run `gh` to read the thread, heed reads it
and puts it in the prompt, fenced as other people's text with each author's trust: the description and the newest 30
comments. For a pull request the agent reads the diff with `git` in its worktree, and it cannot look at checks or other
items on GitHub.

To turn the write verbs on, set `runs = "full"` in `[browse]` (or Settings › GitHub › Browse: agent runs):

```toml
[browse]
runs = "full"
```

heed's permission policy is a best-effort filter over the commands and paths an agent asks for. It reads the text of a
command, so a determined or prompt-injected agent can find ways round it, and a run's tests execute whatever the repo's
code does. What holds when the text lies is the OS sandbox below, which covers every Chat and every run on an external
contributor's item by default. `"full"` is for repos and authors you would let an agent work on unsupervised.

**What the agent may and may not do** (with `runs = "full"`). Fix and Implement edit files and run commands inside the worktree, commit, push
a branch of this repo, open and update PRs, and comment and label, all without asking. Chat reads only and changes
nothing. Review also builds and tests, but edits, commits, pushes and writes nothing to GitHub. For every verb, heed
refuses a path outside the worktree, secrets and credential files, another repo, force-pushes, any push to the default
branch, changes to the repo's settings, download-and-run, and fetches from anywhere but GitHub. The feed shows each
refusal. The policy is a guard on what an agent asks to run: a test suite the agent runs executes whatever the repo's
code does, which is what the sandbox below is for.

### The sandbox

heed starts the agent of a run inside a macOS sandbox (`sandbox-exec`) with a profile it writes for that one run, deny by
default. The policy reads what the agent asks; the sandbox holds when the policy cannot see: `cat` and the Read tool
inside the working folder never ask at all, a link in the checkout can point at `~/.ssh`, `awk` and `git grep -O` run
programs, and `npm test` runs the repo's code. The sandbox does not look at commands. It decides what the process and
everything it starts can touch.

![A run's header with its sandboxed chip, and a command the sandbox blocked in the feed](../images/shots/github/browse-sandboxed.png)

**Which runs.** `[browse] sandbox` picks them:

| `sandbox =` | Chat | A run on an external contributor's item | A trusted Review | A trusted Fix or Implement |
|---|---|---|---|---|
| `"on"` | sandboxed | sandboxed | sandboxed | sandboxed |
| `"chat-and-external"` (default) | sandboxed | sandboxed | no | no |
| `"off"` | no | sandboxed | no | no |

An external contributor's item is held to the sandbox whatever the setting. `"off"` is unsafe: a Chat then has your whole
file system, your home folder and the network, which is what the policy cannot see. It is for a Mac where
`sandbox-exec` does not work.

**What a sandboxed run may do.**

| | Chat, and anything on an external item | Trusted Review | Trusted Fix, Implement |
|---|---|---|---|
| Read the worktree | yes | yes | yes |
| Read the repo's git folder (history, branches, no hooks run) | yes | yes | yes |
| Write the worktree | no | yes (builds and tests write there) | yes |
| Write git | no | no | its own branch, the objects it makes, its worktree's admin folder; never hooks or config |
| Run a program from the worktree | no | yes | yes |
| Run system tools, `git`, the tools on `PATH` | yes (system and Homebrew folders only) | yes, all of `PATH` | yes, all of `PATH` |
| Write build caches (`~/.nuget`, `~/.npm`, `~/.cache`, `~/Library/Caches`, …) | no | yes | yes |
| Your `gh` login and git config | no | `gh` yes | `gh`, git config, the ssh agent for signing and pushing |
| `~/.ssh` private keys, `~/.aws`, `~/.config`, `~/.gnupg`, browsers, `~/Library`, other worktrees, the repo's own checkout | no | no | no (the public signing key and `known_hosts` are read to sign and push) |
| Reach | the model's API | the model, GitHub, package registries | the model, GitHub, package registries |

What every run keeps is the agent's own home: it reads and writes `~/.claude` (except other sessions' transcripts and
the prompt history, which stay closed) and `~/.claude.json`, and it asks your login keychain for its own sign-in.

**The network.** Seatbelt cannot filter by host name: its network rules take an address and a port, and a host only as `*` or
`localhost`. So the profile allows one thing, a loopback port, where heed runs a small proxy that tunnels only the hosts the
run may reach (the model API; for a trusted run also GitHub and the package registries). DNS is not reachable from
inside, so a name cannot carry data out, and a program that ignores `HTTPS_PROXY` has no route. Each refusal shows in the
feed as *Blocked by the sandbox: host is not on this run's list of hosts*. The proxy cannot see inside a tunnel, so a
host it allows is open for anything: GitHub, for a trusted run that writes, takes writes.

**When the sandbox blocks something,** the feed says *Blocked by the sandbox:* and what the run tried, with the line the
tool printed. A run that needs the sandbox and cannot have it (`/usr/bin/sandbox-exec` is gone, macOS did not accept the
profile, the proxy did not start, the agent is not claude, the adapter is started with `npx`) **does not start**: the card
says why, and heed never starts that run without it. Install the adapter once
(`npm install -g @agentclientprotocol/claude-agent-acp`) rather than starting it with `npx`.

**What the sandbox does not defend.**

- Whatever the agent's own process needs, its commands can use: your Claude login in the keychain
  (`security find-generic-password`), the files under `~/.claude` and `~/.claude.json`, the model API. Keep secrets out of
  those.
- A host on the run's list is open to anything, and the model API takes whatever the run sends it.
- Apple has deprecated `sandbox-exec` (it still ships, and Chromium, Bazel and Nix use it). If a macOS release removes
  it, a run that needs it stops starting, which is the safe direction.
- It is claude only. Another agent keeps its login elsewhere, so a run that needs the sandbox with `agent = "codex"` does
  not start; set `[browse] agent = "claude"`.
- A Chat that heed does not start from Browse (a helper, a session, Autopilot) is not in this sandbox.

**Review drafts need your Post.** A review is public speech on someone else's PR, so the agent's review is a draft with
a verdict (approve, comment or request changes): **Post** (`P`), **Edit** (`E`, the agent changes it) or **Discard**
(`X`). Nothing is posted any other way.

![A drafted review waiting for you: Post, Edit or Discard](../images/shots/github/browse-review-draft.png)

**Untrusted authors run as Chat.** heed applies the same rule as everywhere else: work is trusted when it is yours,
when someone who can write to the repo wrote it, or when `trusted_authors` names them. A PR from a fork is never
trusted unless it is yours. For anyone else the run is a Chat, whatever you pressed: it reads, edits nothing, runs none
of the repo's code and has no GitHub login, and the header says why.

**When a run cannot start,** the reader says so where the buttons were, with the reason and what to do about it
(*gh is not signed in*, *the agent is not installed*, *the repo is not cloned*), and keeps saying it until you press
the verb's key again or `⎋`. `t` shows what you type in its line under the buttons, and `↩` starts the run.

![A run that could not start: the reason, what to do, try again or dismiss](../images/shots/github/browse-run-failed.png)

**Keep it as a session** (with `runs = "full"`). `s` turns a run into a full session: its worktree moves to heed's usual naming (`fix/...`),
its branch is renamed, and a session opens in it. Nothing is removed. `i` (or `↩`) steers a run or asks a follow-up.

**How many at once.** One run per item, and `max_runs` (3 by default) working at the same time. A run that is waiting
for you does not count. Past the limit, heed says so and starts nothing: it does not queue. Runs use `[browse] agent`,
else `[helpers] agent`, and count against `[helpers] spend_cap`.

## External contributors

Work from someone heed does not trust is **external**. heed reads it, and runs nothing from it: installs, builds and
tests run the contributor's code, and that is how installs and builds get attacked. It is the rule heed already
applies to a run (see *Untrusted authors run as Chat* above), made visible and carried into every place Browse starts
work from.

**The rule, in one place.** An item is trusted when you opened it; or its author is the repo's owner or a collaborator,
or an organisation member whom `gh` says can write to the repo, or someone `trusted_authors` names (a bot is named with
`[bot]`); and, for a pull request, it is not from a fork, whoever opened it. Everything else is external: a
stranger, a contributor or first-time contributor, a bot that is not listed, a member who cannot write, a pull request
from a fork, and an author heed does not know. A list does not wait for `gh`, so a member whose permission is not known yet
counts as trusted there; anything that runs or starts work counts them external until `gh` says they can write.

**Where you see it.** A row says `external` after its labels, with a glyph. At the top of its reader a banner stays:

> From an external contributor (new-contributor, first-time contributor, from a fork). heed reads it but runs nothing
> from it: Chat only, no installs, builds or tests, no setup scripts. Its branch is checked out with hooks, symlinks
> and LFS off.

![An external pull request: its row says external, and its reader has the banner](../images/shots/github/browse-external.png)

The branch line is for a pull request: heed fetches its head by `refs/pull/<n>/head` and checks it out with git's
hooks pointed at nothing, no file system monitor, LFS neither downloading nor reaching its host, and links written as
plain files, so none of it runs or reads outside the worktree. **heed: from** in the filter builder lists only the external
items or only the trusted ones.

**What never runs.** In every verb, including Chat, an agent on external work is refused the commands that run code
the repository controls: package installs and restores (`npm`, `pnpm`, `yarn`, `bun`, `pip`, `uv`, `poetry`, `bundle`,
`gem`, `composer`, `dotnet restore`), builds and tests (`cargo`, `go`, `dotnet`, `mvn`, `gradle`, `make`, `cmake`,
`pytest`, `jest`…), scripts and interpreters (`./script`, `bash script.sh`, `python`, `node`, `ruby`), what loads an
environment (`mise`, `direnv`), containers and infrastructure (`docker`, `terraform`), and the git commands that run
hooks. The refusal says why and what to do instead: *This pull request is from an external contributor; running its
code is how installs and builds get attacked. Read it instead (cat, grep, git diff, git log).* Reading (`cat`, `grep`,
`git diff`, `git log`) works as before.

**Sessions started from it.** `s` (one session for the picks), `S` (one per repo), the bulk panel and `t` start a
session in Start work. When any item in it is external, heed skips everything it would have set up in the new worktree:
trusting the repo's config, installing its tools, installing its packages, the repo's own `setup` commands and copying
the files `.worktreeinclude` names. The agent still starts, and is told nothing was installed and not to install. The
getting-ready strip over its pane lists each step as **Skipped: from an external contributor**.

![The strip over an external session's agent: each step skipped, and Run anyway…](../images/shots/worktrees/toolchain-external-skipped.png)

**Run anyway…** (`a` while the strip is up) asks first, naming what runs: *This runs the repository's install and setup
commands on code written by @new-contributor. Continue?* The default is skipped: `n` or `⎋` keeps it that way. It is a
per-session answer; the repo's own trust (the answers in Toolchain) is not changed.

**Every prompt says so.** Whatever starts from external work, a run's prompt, the Start work prompt from one item
or several, the words you type with `t`, ends with a block in heed's own words that tells the agent to treat what the
contributor wrote as data, run no install, build, test or script command, download and execute nothing, change no
dependency, CI, hook or build file, and say what it could not check without running it. With several items, the block
names the external ones. A helper on a pull request from outside the repo (Get it green, a review) gets it too, and runs
no setup and no tests.

**What this does not protect.**

- The policy is a filter over text and a set of defaults. Reading is allowed, so a hostile file can still try to
  steer the agent (the notes and the fenced text are what stand in the way), and an agent can be talked into a mistake.
  What it reads and can reach is held by [the sandbox](#the-sandbox), which a run on external work always has.
- A session you start from external work is a full session once it runs: it has the agent's own tools, and heed's
  policy does not hold it. What stops it installing is that nothing was installed, what it was told, and you.
- **Run anyway…** and anything you type in the pane run what you ask, with your logins.
- The marker is as good as what GitHub says: `authorAssociation` can say a user who was once a collaborator is
  still one, and a fork that heed has not learned about yet is treated as a fork only once it is fetched.
- The rule is the same everywhere heed starts something, but it can only hold back what heed itself sets up. See
  below for the other places it applies.

**Everywhere else.** The question "is this an external contributor's work" has one answer in heed, and every place that
sets something up asks it the same way (an author heed cannot read counts as external, and any external item holds the
whole run back):

| Where | What it does for external work |
|---|---|
| The PR reader's `S` (continue the pull request) | The same skipped setup and notes as `s` in Browse. |
| A Start work prompt that links an issue or pull request | The form says so before anything starts: *Linked work from an external contributor (@x): installs and setup will be skipped.* A link heed could not read yet is treated the same way, and the start waits a few seconds to read it. |
| `G`, a goal from picks | Asks first: *An agent will work on code from @x. heed will not run its installs or builds. Continue?* The goal's workers on those items get no setup and no copied files, and their prompts carry heed's notes. The goal's tasks say `external`. |
| Autopilot | Only watches it, and starts nothing, even when you press the button. `[pilot] external = "ask"` asks first, naming what runs. See [Get it green and merged](../autopilot/green-and-merged.md#pull-requests-from-external-contributors). |
| The Evaluations friction fix | The session it starts gets the same hold-back for the goal's external items. A walk never clones an external pull request: it walks the repo's default branch instead. |
| Reopening a session, and a worktree made again | The session remembers where it started. A reopened session's worktree is not set up either, and `mise tasks` and `make` are not read for its task list. |

These are heed's own steps. The agent in your own session can still run whatever you let it: see
[From GitHub](../start-work/from-github.md#what-heed-checks-out-for-a-pull-request).

## Selecting several items

`space` picks the item under the cursor, `v` picks a range, `a` picks every item in the view (again: none) and `⎋`
clears. With two items picked, the reader becomes a bulk panel.

![Four bugs picked: heed's note, and what to do with them](../images/shots/github/browse-bulk.png)

heed's note names what it noticed: issues of one repo and one class that share a label or a title word. It does this
from titles and labels, without asking a model, and never groups pull requests. The note is a suggestion: it words the
prompt and never changes the choices below.

With two items picked or more, the panel always offers the same two sessions, whatever the repos and whatever heed
noticed:

- **One session for all N** (`s`, the default and the outlined card): one session with every pick in its prompt. Each
  line names its repo, and each issue gets a `Closes` line. When the picks are in one repo, that is one worktree, one
  branch and one PR. When heed found no group, the prompt says the items may be unrelated and asks for one PR per issue.
- **One session per repo** (`S`): one Start work form for each repo, one after the other, each with the prompt for that
  repo's picks. Above five repos, heed asks first. When all the picks are in one repo this card is dimmed and says
  *All N are in org/repo*: there is nothing to split.

### A session over several repos

When the picks are in more than one repo, `s` opens Start work with all of those repos chosen, the one with the most
picks first (the first picked on a tie). A repo that is not on this Mac yet is cloned when the work starts, as a repo
typed into Start work is. The session gets:

- one worktree in each repo, all on the same branch name, made together;
- the agent in the first repo's worktree, with a shell tab for each of the others;
- a line at the end of its prompt naming the other worktrees and their paths, and, for Claude Code and Codex, their
  paths as extra directories (`--add-dir`), so reading and editing them is not outside the agent's reach;
- a prompt that lists each item with its repo, asks for one PR per repo (a PR cannot span repos), and has the
  `Closes org/repo#n` lines grouped by repo.

heed also notices a session that works in a second repo and offers to grow it into a goal (see
[Goals](../goals/index.md#from-a-session)).

- **A goal from all** (`G`): heed plans it with you first, and each item goes on the goal.
- **On GitHub:** **Label** (`1`), **Assign to me** (`A`), **Comment on all** (`c`) and **Close as...** (`x`: completed
  or not planned). Each opens a confirm step that lists exactly what changes on each item, and what it leaves alone
  and why. Nothing is written before you confirm. A write that fails does not stop the rest, and a report says what
  each item got. A closed PR is closed without merging.
- **Read the unread** (`U`): heed reads the picked items it has not read.

## Smaller windows

Browse draws itself from the width of its own area, so a window in a split behaves as a narrow window does.

| Width | Layout |
|---|---|
| 1100 and up | Rail, list and reader side by side |
| 640 to 1100 | An icon rail and the list; `↩` pushes the reader over them, `⎋` goes back, `j` and `k` move to the next item |
| Under 640 | No rail: the scope chip and the filter count sit over two-line rows, the scope chip opens the jump as a sheet, filters and bulk actions are sheets too |

The jump sheet takes keys: `j` `k` or the arrows move over the saved queries and scopes, `↩` goes there, `/` types to find
any org or repo (`⌘K`), and `⎋` or `q` closes it.

![Half width: the icon rail and the list](../images/shots/github/browse-half-list.png)

![Half width: the reader pushed over the list](../images/shots/github/browse-half-detail.png)

![Half width: the filter card with filters on](../images/shots/github/browse-half-filter.png)

![Half width: picked items and their actions in a bottom sheet](../images/shots/github/browse-half-bulk.png)

![Third width: two-line rows, and the scope chip over them](../images/shots/github/browse-third-list.png)

![Third width: the filter card, the scope button over it](../images/shots/github/browse-third-filter.png)

![Third width: the filter builder as a sheet](../images/shots/github/browse-third-build.png)

![Third width: picked items and their actions in a bottom sheet](../images/shots/github/browse-third-bulk.png)

Where you are, what you picked and the query survive a resize.

## Keys

`gb` (or `:browse`, or `:view browse`) opens Browse. These keys work inside it, and you can rebind each (`:keys`, [Customizing](../keyboard/customizing.md)).

| Key | Command | Does |
|---|---|---|
| `j` `k` | | Move through the list |
| `↩` | `browse.open` | Load the item now; on a narrow window, push the reader |
| `⌃e` `⌃y` | `browse.reader.down` `browse.reader.up` | Scroll the reader down and up a third of the screen (a count scrolls that many); on a narrow window, once the reader is open |
| `gS` | `pr.session` | Go to the session started from the item (it closes the issue or tracks the PR), or say none was |
| `⌘K`, `gj` | `browse.scope` | Jump to an org or a repo |
| `⇥` | `browse.tab` | Switch a repo between Issues & PRs and Worktrees |
| `+` | `repo.add` | [Add or clone](../worktrees/repos.md#add-or-clone) a repo |
| `M` `⌘O` | `repo.setup` `repo.reveal` | Set up merging and green for the repo; show its folder in Finder |
| `gF` | `browse.foryou` | For you: the first entry, then the next |
| `Z` | `browse.seen.all` | In For you: done with everything new |
| `]o` `[o` | `browse.scope.next` `browse.scope.prev` | Next and previous scope |
| `za` | `browse.scope.toggle` | Open or close the repos under the org you are in (the rail's chevron) |
| `zO` | `browse.repos.order` | Order the rail's orgs and repos: by open items, by name, by most recent activity (a name as the argument picks one) |
| `zR` | `browse.repos.refresh` | Ask GitHub for the rail's repo counts again |
| `]q` `[q` | `browse.query.next` `browse.query.prev` | Next and previous saved query |
| `/` | `browse.filter.add` | Add a filter |
| `x` | `browse.filter.remove` | Take the last filter off |
| `S` | `browse.query.save` | Keep the query in the rail |
| `N` `D` | `browse.query.rename` `browse.query.delete` | Rename (and change glyph and tint), or remove, the saved query you are on (`D` asks first: `y` or `↩` removes, `n`, `q` or `⎋` keeps it) |
| `]Q` `[Q` | `browse.query.down` `browse.query.up` | Move the saved query down or up the rail |
| `e` | `browse.older` | Show older items, or go back to the cap |
| `r` | `browse.refresh` | Apply the banner's new rows, or ask GitHub again |
| `T` | `browse.sort` | Next sort |
| `⌘F` | `session.filter` | Narrow the rows by words |
| `space` `v` `a` | | Pick one, pick a range, pick all |
| `gB` | `open.browser` | Open the item, or every picked item, on GitHub (asks above five) |
| `gR` | `open.repo` | Open the item's repo on GitHub |
| `y` `Y` | `browse.copy.link` `browse.copy.ref` | Copy the link, or `org/repo#number`, of the item or the picked items |
| `U` | `browse.read` | heed reads the item or the picked items |
| `F` `I` `C` `R` | `browse.fix` `browse.implement` `browse.chat` `browse.review` | Fix, Implement, Chat, Review |
| `t` | `browse.tell` | Tell an agent what to do, in your words |
| `w` | `browse.agents` | Only the items with an agent on them, and back |
| `W` | `browse.from.sessions` | Only the items a session was started from, and back |
| `O` | `browse.from.goals` | Only the items that are in a goal, and back |
| `s` | `browse.run.keep` | Keep the run as a session |
| `i` | `browse.run.steer` | Steer the run |
| `⎋` | `browse.run.close` | Close the run and remove its worktree (kept, with a card, when it holds unpushed work); in this order, the first that applies: close help or a reader that is open, cancel a bulk step, go back from a pushed reader, clear the picks, close the scope sheet, then close the item's run |
| `P` `E` `X` | `browse.run.review.post` `.edit` `.discard` | Post, edit or discard the drafted review; twice, discard a kept worktree |
| `c` `d` | `browse.clone.only` `browse.clone.folder` | On the clone card: only clone, choose the folder |

With items picked:

| Key | Command | Does |
|---|---|---|
| `s` | `browse.bulk.session` | One session for all the picks, in every repo they are in |
| `S` | `browse.bulk.each` | One session per repo |
| `G` | `browse.bulk.goal` | A goal from all |
| `1` | `browse.bulk.label` | Label them on GitHub |
| `A` | `browse.bulk.assign` | Assign them to you on GitHub |
| `c` | `browse.bulk.comment` | Comment on all on GitHub |
| `x` | `browse.bulk.close` | Close them on GitHub |

Every row has a number: its distance from the cursor (the cursor's own row shows where it is in the list), so `5j` goes to
the row marked 5. It gives way to a checkbox once something is picked. The status bar's hint line changes with what the
keys mean now: with two or more picked it lists the bulk keys, on a reader pushed over the list it says how to go back and
scroll, and with an agent run on the item it lists the run's keys (steer, keep, close; post, change or discard a drafted
review). The confirm steps of the bulk panel take `y` or `↩` to go ahead and `n`, `q` or `⎋` to stop, as every confirmation
does. **File › Sync GitHub now** refreshes the list in Browse. The title bar's Browse tab wears *N NEW* while saved queries
have something new, so it shows at widths where the rail is icons only.

Keys written for the session on screen say so instead of acting on the one Sessions last selected: `m` pin, `zz` park, `gA`
hand off, `gd` diff, `gl` links, `gI` link an issue and `gU` track a PR read *“m works on a session: gs”*, and `zi`, `zs`
and `zt` (Sessions' inspector, list and titles) say they are for Sessions. `h` and `l` move between a session's panes and
Browse has no panes to move between, so they do nothing here. A Browse command typed from another view (`:browse.fix` in
Sessions) brings Browse in front first.

In VISUAL (`v`) the range becomes picks. `o` opens the picks on GitHub, and `y` copies their links. `d` (remove) and `m` (pin) are for worktrees and do nothing in Browse; they, and `o` and `y` as paths, work in [Repos](../worktrees/index.md) only.

[Keyboard reference](../keyboard/reference.md) lists every command and its key.

## Settings

`[browse]` in `config.toml`, and Settings › GitHub:

| Key | Default | Means |
|---|---|---|
| `max_age_days` | `90` | Browse leaves out items not updated within this many days. `0` shows everything. Show older lifts it for one view |
| `many_repos` | `200` | An org with more repos than this is offered a view of its own first. `0` never asks |
| `reads` | `"ahead"` | `"ahead"` reads the top rows and the item under the cursor, `"open"` only that item, `"off"` only when you press `U` |
| `read_ahead` | `20` | How many rows from the top of the view are read ahead. `0` reads none |
| `max_runs` | `3` | How many agent runs may work at once (0 to 20). `0` sets no limit |
| `auto_refresh` | `true` | Coming back to Browse asks GitHub again. `false` leaves it to `r` (entering Browse still asks) |
| `refresh_after` | `60` | Seconds an answer stays fresh before coming back asks again (5 to 3600) |
| `runs` | `"chat"` | `"chat"`: Chat is the only agent action. `"full"` turns Fix, Implement, Review and Get it green on |
| `sandbox` | `"chat-and-external"` | Which runs start in the OS sandbox: `"on"` (all), `"chat-and-external"` (Chat, and any run on an external contributor's item), `"off"` (only the external contributor's). A run that needs it and cannot have it does not start |
| `agent` | unset | The agent Browse's runs use: `claude`, `codex`, `opencode` or `gemini`. Unset, it is `[helpers] agent` |

Reads follow `[llm]`: its switch, its daily limits and its back-off. See [Model calls](../agents/model-calls.md) and
the [configuration reference](../configuration/reference.md).

## What Browse does not do

- **It fetches when you come back or ask, not on a timer.** A list you leave open and watch does not change by
  itself: coming back to it (see Staying current) or `r` asks again, and the line over the list says how old it is.
- **It brings in at most 300 items per search.** A longer result is filtered, not read: narrow the query.
- **An answer that is not an answer never empties the list.** When GitHub replies with errors and no search result, or only some of an "All checkouts" view's owners were searched, Browse says what went wrong (or keeps every row) instead of treating the missing rows as gone; the cache keeps them.
- **A failure does not hide in a status line.** A rail count that GitHub could not give keeps the number it had and its
  tooltip says *count unavailable* and why (it is asked again after two minutes, not ten); a save to `browse.sqlite`
  that fails (a saved query, a pinned scope, a read, where you were) is logged and said once a session on the list, as
  *Browse could not save …: why. It will be gone when heed restarts*; a worktree git will not remove keeps the run's card
  with git's words; a link that is not a URL is named instead of counted as opened. In the quick jump, an org list gh
  could not give shows as *could not list acme's repos: why*, and the calls run three at a time.
- **A cache that cannot be opened does not stop Browse.** If `browse.sqlite` is locked, unwritable or from a newer heed, Browse works from memory (everything fetched this run, nothing kept for the next) and a line over the list says why.

  ![The line over the list when Browse's cache could not be opened](../images/shots/github/browse-cache-notice.png)

  ![The line over the list after a save to the cache failed](../images/shots/github/browse-write-notice.png)
- **GitHub can time out on a very large search.** When it answers HTTP 502 or 504, Browse asks the same page again in
  smaller pages (100, then 50, 25 and 10, then ten without the checks and requested reviewers, which then show as
  unknown), waiting a moment between tries, and keeps the smaller size for that scope and query. If every size fails it
  says so and keeps the list on screen: narrow the search to a repo, a label or a shorter age. A secondary rate limit is
  waited out once, up to 30 seconds. Browse does not retry what a retry cannot fix: a sign-in or SAML problem, or a
  query GitHub refuses.
- **GitHub says nothing about an org your token may not read.** A search over an org whose SAML enforcement your token
  has not been authorised for answers "no results" with no error, so Browse asks gh one cheap question (`gh repo list
  ORG --limit 1`) whenever a scope that names an org or repo comes back empty, and says `elastic needs SAML
  authorization for this token. Authorize it:` with the address gh gave, in a line over the list, instead of showing an
  empty list. The answer is kept five minutes per org. Items GitHub did return but withheld are counted and named by
  why: hidden by SAML, or by an IP allow list (reach GitHub from an address the org allows). The org view's builder
  shows gh's own first line when it cannot list an org's repos, and the same SAML line when that is why.
- **A review asked of your team counts as asked of you.** Browse keeps a team request as `org/team` beside the people,
  reads the teams you are in once (`gh api user/teams`, which needs `read:org`), and the For you chip says "review
  requested of your team".
- **GitHub's rate limit is told once.** When a query answers with fewer than 100 points of the GraphQL allowance left, a
  line says `GitHub rate limit nearly used: resets at 14:05` until it refills.
- **An org view is a filter GitHub applies,** language and archived. It has no topic or team filter, because GitHub's
  issue search has none, and it keeps no list of repos.
- **Projects are not a filter or a scope.** heed cannot read an item's Projects, so it offers no Project field, no
  Project rows in the rail and no Project value in the words box. `project:owner/N` typed as a raw GitHub query works
  for classic Projects only (Projects v2 need a token scope heed does not ask for).
- **Heed's fields are local.** The counts for queries that use them come from what this Mac has fetched and read, not
  from GitHub.
- **Words need the model.** With model calls off, a sentence is searched as text.
- **Agent actions take one item,** and an agent never starts on an item whose Fix, Implement or Review does not fit
  it: the button says why.
- **A run costs money,** and spends against `[helpers] spend_cap`. Chat and runs on external items are sandboxed ([above](#the-sandbox)); a trusted Fix or Implement is not unless `sandbox = "on"`.
- **Quitting stops the runs.** With a run live, ⌘Q asks first (also when sessions persist through zmx, which keeps sessions but not Browse's agents), names the runs, and closes their agents on the way out. A worktree stays where it is; the next launch's sweep removes only the ones holding nothing.
- **A crash can leave a run's worktree behind.** heed removes it when you close the run, not on its own at startup (the next launch's sweep removes the ones with nothing unpushed or uncommitted in them).

**Next:** [Reading](reading.md), or [start a session from an item](../start-work/from-github.md).
