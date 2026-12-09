import Foundation

/// The tutor's lessons: a global tour (the default first run) and one per view. Every key in them is a real binding,
/// written as `{command}` so the card shows the key you have it on.
public extension Tutor {
    /// Nine steps, about six minutes: the modes, moving, and the five things you do all day.
    static let tour = TutorLesson(id: "tour", title: "Global tour", minutes: 6, world: .mondayMorning, steps: [
        TutorStep(
            "Two modes",
            say: "Keys belong to heed until you press {mode.insert}: then they go to the agent's pane, outlined green. ⇧⎋ brings them back.",
            keys: ["{mode.insert}", "⇧⎋"], target: "panes",
            doneLine: "In and out of INSERT: the only mode switch you need all day."
        ) { _, now, seen in seen.contains { $0.mode == .insert } && now.mode == .normal },
        TutorStep(
            "Move around",
            say: "Lists move like vim. {row.next} and {row.prev} step, and a count repeats: 2{row.next} moves two.",
            keys: ["{row.next}", "{row.prev}", "2{row.next}"], target: "sidebar",
            doneLine: "The numbers beside the rows are counts: the number you see is how far a row is."
        ) { start, now, _ in now.cursor - start.cursor >= 2 },
        TutorStep(
            "Pins",
            say: "Pinned sessions stay on top with a number, and '1 to '9 jump straight to one from anywhere. Press '2.",
            keys: ["{pin.jump 2}"], target: "sidebar",
            doneLine: "On your second pin. {session.pin} pins or unpins the session under the cursor."
        ) { _, now, _ in now.pinned == 2 },
        TutorStep(
            "Needs you",
            say: "Codex has been waiting on a question. It sits under NEEDS YOU, and the Needs you pill at the top says so too (violet for asking, amber for blocked). From anywhere:",
            keys: ["{session.attention}"], target: "needsYou",
            doneLine: "On the session that needs you. {session.attention} again goes to the next one."
        ) { _, now, _ in now.needsYou },
        TutorStep(
            "Start work",
            say: "{work.start} opens Start work: describe the task, heed picks the repo and names the branch. Type anything, then ⌘↩.",
            keys: ["{work.start}", "⌘↩"], target: "dialog",
            doneLine: "A new session in a new worktree. Here nothing real starts; normally you would be typing to it."
        ) { start, now, _ in now.sessions > start.sessions },
        TutorStep(
            "Panes",
            say: "A session's terminals are panes in tabs. {pane.split.right} splits the pane, {tab.next} goes to the next tab.",
            keys: ["{pane.split.right}", "{tab.next}"], target: "panes",
            doneLine: "Split. {pane.left} and {pane.right} move between panes; {pane.close} closes one."
        ) { start, now, _ in now.panes > start.panes },
        TutorStep(
            "Views",
            say: "Each view is g and a letter: {view.browse} Browse, {view.goals} Goals, {view.insights} Insights. Visit two, then {view.sessions} comes home.",
            keys: ["{view.insights}", "{view.browse}", "{view.sessions}"], target: "viewTabs",
            doneLine: "Views stay where you left them: switching back finds the same row."
        ) { _, now, seen in Set(seen.map(\.view)).count >= 3 && now.view == "sessions" },
        TutorStep(
            "Command line",
            say: "{session.filter} filters the view you are in; {mode.command} runs any command by name, ⇥ completes it. Open each once, ⎋ closes.",
            keys: ["{session.filter}", "{mode.command}"], target: "statusBar",
            doneLine: "Both live in the status card, so the view stays in sight while you type."
        ) { _, now, seen in
            seen.contains(where: \.filtering) && seen.contains(where: \.commandLine) && !now.filtering
                && !now.commandLine
        },
        TutorStep(
            "Keys and tutor",
            say: "Key caps stay out of the way: {mode.hint} shows the key of every action on screen and a label on every row. {overlay.help} shows every key in the mode you are in; on it, t starts the lesson for the view you are on.",
            keys: ["{overlay.help}", ":tutor"],
            doneLine: "That is the tour. Every view has a lesson of its own: :tutor picks one."
        ) { _, _, seen in seen.contains(where: \.helpOpen) },
    ])

    /// One per view, two to four minutes. `:tutor` inside a view starts its lesson.
    static let viewLessons: [TutorLesson] = [
        TutorLesson(id: "sessions", title: "Sessions", minutes: 3, world: .mondayMorning, steps: [
            TutorStep(
                "Read the sidebar groups",
                say: "Sessions group by what they need: pinned, needs you, stalled, working, watching, parked. {group.next} jumps a group at a time; get to a parked one.",
                keys: ["{group.next}", "{row.next}"], target: "sidebar",
                doneLine: "Parked sessions wait at the bottom and never ask for attention."
            ) { _, now, _ in now.onParked },
            TutorStep(
                "Pin and jump",
                say: "{session.pin} pins the session under the cursor; '1 then jumps to your first pin from anywhere.",
                keys: ["{session.pin}", "{pin.jump 1}"], target: "sidebar",
                doneLine: "Pins are numbered in order, and pinned worktrees are never cleaned up."
            ) { start, now, seen in seen.contains { $0.pins != start.pins } && now.pinned == 1 },
            TutorStep(
                "Split a pane",
                say: "{pane.split.right} puts a shell beside the agent, in the same worktree.",
                keys: ["{pane.split.right}"], target: "panes",
                doneLine: "Split. {pane.zoom} zooms one pane, {pane.close} closes it."
            ) { start, now, _ in now.panes > start.panes },
            TutorStep(
                "Filter",
                say: "{session.filter} and type mer: only sessions matching every word stay. ↩ keeps the filter.",
                keys: ["{session.filter}", "↩"], target: "statusBar",
                doneLine: "The pill shows the filter; {session.filter} then ⎋ clears it."
            ) { _, now, _ in !now.filtering && !now.filter.isEmpty },
        ]),
        TutorLesson(id: "start-work", title: "Start work", minutes: 4, world: .freshRepos, steps: [
            TutorStep(
                "Describe the task",
                say: "{work.start}, then say what you want done, as you would to a colleague.",
                keys: ["{work.start}"], target: "dialog",
                doneLine: "heed guessed the repo and named the branch from your words."
            ) { _, now, _ in now.startWorkOpen && now.startWorkPrompt.count >= 8 },
            TutorStep(
                "Smart guesses",
                say: "Where the Mac has Apple Intelligence (macOS 26), its on-device model reads your words for the "
                    + "repo, the branch name and its prefix, on this Mac only. Without it, or with smart guesses off "
                    + "(Settings › Worktrees), heed's own rules guess from your words and recent sessions. "
                    + "Type a few more words: the guesses follow.",
                keys: [], target: "dialog",
                doneLine: "Your own picks always win: a repo or prefix you choose is never guessed over."
            ) { start, now, _ in
                now.startWorkOpen && now.startWorkPrompt.count >= start.startWorkPrompt.count + 6
                    && now.startWorkRepo != nil
            },
            TutorStep(
                "Change the guess",
                say: "Each guess shows why. ⌃n tries the next one; ⎋ then j reaches the repo field to pick by hand.",
                keys: ["⌃n"], target: "dialog",
                doneLine: "Another repo. Space on the repo field adds a second one for a cross-repo session."
            ) { start, now, _ in now.startWorkOpen && now.startWorkRepo != start.startWorkRepo },
            TutorStep(
                "Start",
                say: "The line at the bottom is the exact command heed runs. ⌘↩ starts it.",
                keys: ["⌘↩"], target: "dialog",
                doneLine: "A worktree, a branch and the agent with your prompt, in one key."
            ) { start, now, _ in now.sessions > start.sessions },
            TutorStep(
                "Or just a chat",
                say: "No repo needed? {chat.new} starts a chat: an agent in an empty folder, no worktree or branch. Ask it something, then ⌘↩.",
                keys: ["{chat.new}", "⌘↩"], target: "dialog",
                doneLine: "A chat, under Chats in the sidebar. If it asks you something, it shows in Needs you."
            ) { start, now, _ in now.chats > start.chats },
            TutorStep(
                "Promote it",
                say: "The chat turned into real work? :promote on it opens Start work with the chat as the prompt: "
                    + "pick a repo, and ⌘↩ makes the worktree and hands the agent the conversation.",
                keys: [":promote", "⌘↩"], target: "dialog",
                doneLine: "The chat closes into History as promoted, naming the session it became."
            ) { start, now, seen in
                seen.contains(where: \.startWorkOpen) && !now.startWorkOpen && now.sessions > start.sessions
            },
        ]),
        TutorLesson(id: "prs", title: "PRs", minutes: 4, world: .prStorm, steps: [
            TutorStep(
                "Read the PR",
                say: "{open.reader} opens the PR under the cursor: its checks, and the review comments on it.",
                keys: ["{open.reader}"], target: "reader",
                doneLine: "Review comments and failing checks are what heed can hand to the agent."
            ) { _, now, _ in now.overlay == "reader" },
            TutorStep(
                "Threads in the diff",
                say: "⎋ goes back, {view.sessions} returns to Sessions, and {overlay.item} opens the session's PR in the diff, on its first open review thread: each comment sits under the line it is about.",
                keys: ["⎋", "{view.sessions}", "{overlay.item}"], target: "diffBody",
                doneLine: "{diff.thread.next} and {diff.thread.prev} walk the open threads. A comment from a bot is never sent unless you pick it."
            ) { _, now, _ in now.overlay == "diff" && now.diffOnPull },
            TutorStep(
                "Pick for the agent",
                say: "Space picks the thread under the cursor for the agent (again takes it back), {diff.thread.skip} skips it.",
                keys: ["␣"], target: "diffBody",
                doneLine: "Picked threads wait in the batch, which the header counts."
            ) { start, now, _ in now.queued > start.queued },
            TutorStep(
                "Send when idle",
                say: "{diff.send} sends the batch. The agent is busy, so it waits until it is idle.",
                keys: ["{diff.send}"], target: "diffBody",
                doneLine: "It goes the moment the agent stops. Auto when idle ({pilot.green}) does this by itself."
            ) { start, now, _ in now.sent > start.sent || now.waiting > start.waiting },
            TutorStep(
                "Watch CI come back",
                say: "After the agent pushes, a failed check resolves on its own when it passes, and heed says so. ⎋ closes.",
                keys: ["⎋"],
                doneLine: "It stops after three rounds without progress. Nobody gets nagged forever."
            ) { _, now, _ in now.overlay == nil },
        ]),
        TutorLesson(id: "browse", title: "Browse", minutes: 3, world: .mondayMorning, steps: [
            TutorStep(
                "Open Browse",
                say: "{view.browse} opens Browse: the issues and PRs of what is checked out on this Mac, searched on "
                    + "GitHub. The list is in the middle; the thread of the row under the cursor reads beside it.",
                keys: ["{view.browse}"], target: "browseList",
                doneLine: "Browse draws what it kept first and asks GitHub in the background, so it is never empty for long."
            ) { _, now, _ in now.view == "browse" && now.rows > 0 },
            TutorStep(
                "Walk the list",
                say: "{row.next} and {row.prev} walk it. The number beside a row is how far it is from the cursor: "
                    + "5j goes to the row marked 5.",
                keys: ["{row.next}", "{row.prev}"], target: "browseList",
                doneLine: "↩ loads the thread now, and {browse.reader.down} {browse.reader.up} scroll it."
            ) { start, now, _ in now.view == "browse" && now.cursor - start.cursor >= 2 },
            TutorStep(
                "Change the scope",
                say: "The rail on the left keeps your scopes and saved queries. {browse.scope.next} moves to the next "
                    + "scope; {browse.scope} jumps to any org or repo by typing it.",
                keys: ["{browse.scope.next}"], target: "browseRail",
                doneLine: "A query you keep with {browse.query.save} joins the rail, with its count."
            ) { start, now, _ in now.view == "browse" && now.browseScope != start.browseScope },
            TutorStep(
                "Pick several",
                say: "Space picks the row under the cursor. With two picked, the reader becomes a panel of keys for all "
                    + "of them: {browse.bulk.session} starts one session from the picks.",
                keys: ["␣"], target: "browseList",
                doneLine: "Labels, assigning, comments and closing ask once, on the whole batch, before anything is written."
            ) { _, now, _ in now.view == "browse" && now.picked >= 2 },
        ]),
        // Kept as "watch": progress saved under the name the lesson had when the view was Watch.
        TutorLesson(id: "watch", title: "Autopilot", minutes: 4, world: .mondayMorning, steps: [
            TutorStep(
                "Where it is on",
                say: "{view.autopilot} opens Autopilot, a tab of the repo in Browse: each capability with its level, "
                    + "and at All checkouts every repo laid against them. The bolt is heed doing it on its own.",
                keys: ["{view.autopilot}"], target: "autopilotMatrix",
                doneLine: "A click on a level changes it; y a x do the same from the keys. The buttons on a PR always work."
            ) { _, now, _ in now.view == "where" || now.view == "autopilotrepo" },
            TutorStep(
                "What heed can do",
                say: "{autopilot.cando} shows what heed can do: a card for each thing it does on its own, how much "
                    + "of it is on, and what it did this week.",
                keys: ["{autopilot.cando}"], target: "autopilotCards",
                doneLine: "Nothing here is new machinery: each card is a setting you already had, with its numbers."
            ) { _, now, _ in now.view == "autopilot" },
            TutorStep(
                "Pick one",
                say: "{autopilot.move l} picks the next card. The right side says what changes with it, how it goes, "
                    + "and what it never does.",
                keys: ["{autopilot.move l}"], target: "autopilotDetail",
                doneLine: "y turns it on where it would help most, Y everywhere. Settings stays the long way round."
            ) { start, now, _ in now.view == "autopilot" && now.cursor != start.cursor },
            TutorStep(
                "What it is doing",
                say: "{autopilot.now} runs Running now, a Browse query: the PRs heed works on, the helper's run beside each. "
                    + "{autopilot.stalled} is the PRs it stopped on.",
                keys: ["{autopilot.now}"], target: "list",
                doneLine: "Nothing picked shows the merge queues, cleanup, summaries and goal asks, then everything heed did."
            ) { _, now, _ in now.view == "watch" },
            TutorStep(
                "Why it is not green",
                say: "{row.next} moves. The middle lists each green rule for the PR, and which one holds it back.",
                keys: ["{row.next}"], target: "pilotDetail",
                doneLine: "Below the rules: its items, and a timeline of everything heed noticed and did for it."
            ) { start, now, _ in now.view == "watch" && now.cursor != start.cursor },
            TutorStep(
                "What will heed do?",
                say: "{pilot.why} says, in plain words, what heed will do for the PR next and what holds it back. ⎋ "
                    + "closes it.",
                keys: ["{pilot.why}", "⎋"], target: "pilotDetail",
                doneLine: "The same keys work on a session or in a PR's diff: z keys act on the PR in front of you."
            ) { _, now, seen in seen.contains(where: \.explainOpen) && !now.explainOpen },
            TutorStep(
                "Pause one",
                say: "{pilot.pause} pauses the PR for an hour: still watched, but nothing is sent or merged for it.",
                keys: ["{pilot.pause}"], target: "list",
                doneLine: "The countdown shows on the row, and the pause ends by itself."
            ) { start, now, _ in now.paused > start.paused },
            TutorStep(
                "Or several",
                say: "{mode.visual} selects, {row.next} widens it, and {pilot.pause} pauses (or resumes) every selected PR.",
                keys: ["{mode.visual}", "{row.next}", "{pilot.pause}"], target: "list",
                doneLine: "VISUAL works on PRs as it does on worktrees: y copies their links too."
            ) { start, now, seen in
                seen.contains { $0.mode == .visual } && now.mode == .normal && now.paused != start.paused
            },
            TutorStep(
                "Get it merged",
                say: "{row.next} down to Copilot's PR, where merging is off; {pilot.merge} turns it on: auto hands it to GitHub's "
                    + "auto-merge, heed merges by its own rules.",
                keys: ["{row.next}", "{pilot.merge}"], target: "pilotDetail",
                doneLine: "{pilot.merge} again cycles to heed, then off. Repos and orgs can turn it on in config."
            ) { start, now, _ in now.merging > start.merging },
            TutorStep(
                "The merge queue",
                say: "Each repo's PRs with merging on form a queue that runs every hour. {merge.queue} shows this one's.",
                keys: ["{merge.queue}"], target: "pilotDetail",
                doneLine: "Its PRs, what the next run does with each, and every run so far. {merge.run} runs it now."
            ) { _, now, _ in now.mergeQueue },
            TutorStep(
                "Stop watching one",
                say: "⎋ closes the queue. {pilot.watch} stops watching the PR under the cursor: heed stops following "
                    + "its checks and reviews, and sends and merges nothing for it.",
                keys: ["⎋", "{pilot.watch}"], target: "list",
                doneLine: "{pilot.watch} again watches it. Watching is on by default; an org or repo can turn it off."
            ) { start, now, _ in now.watching < start.watching },
            TutorStep(
                "What it did",
                say: "{autopilot.done} lists what heed did on its own this week, by day: sends, fixes, merges, asks.",
                keys: ["{autopilot.done}"], target: "autopilotDone",
                doneLine: "t narrows it to one capability, r to one repo; ↩ opens the PR or session."
            ) { _, now, _ in now.view == "done" },
        ]),
        TutorLesson(id: "repos", title: "Worktrees", minutes: 4, world: .mondayMorning, steps: [
            TutorStep(
                "Read the table",
                say: "Browse's Worktrees tab: every worktree of the repo (of every repo, on All), with its session, changes, PR and age. "
                    + "{row.next} walks it.",
                keys: ["{row.next}"], target: "worktreeTable",
                doneLine: "A worktree with no session says so: ↩ imports it."
            ) { start, now, _ in now.cursor - start.cursor >= 2 },
            TutorStep(
                "Pick a repo",
                say: "The rail on the left picks the repo: {browse.scope.next} moves to the next one, and the table narrows "
                    +
                    "to it. The row above the table says how main stands against origin and whether merging is set up.",
                keys: ["{browse.scope.next}"], target: "browseRail",
                doneLine: "All checkouts shows every worktree again; {browse.tab} goes to the repo's issues and PRs."
            ) { _, now, _ in now.pickedRepo != nil },
            TutorStep(
                "Add or clone",
                say: "{repo.add} opens Add or clone: your GitHub repos and your orgs', each saying where it already "
                    + "is. Type to narrow, space picks. ⎋ closes it.",
                keys: ["{repo.add}", "⎋"], target: "addRepo",
                doneLine: "⌘↩ clones what is not here, then opens Repo setup on it (Settings › Worktrees changes that)."
            ) { _, now, seen in seen.contains(where: \.addRepoOpen) && !now.addRepoOpen },
            TutorStep(
                "Create one",
                say: "{worktree.new} starts work in the repo under the cursor. ⎋ twice closes it.",
                keys: ["{worktree.new}", "⎋"], target: "dialog",
                doneLine: "Start work, with the repo already picked."
            ) { _, now, seen in seen.contains(where: \.startWorkOpen) && !now.startWorkOpen },
            TutorStep(
                "Removing asks first",
                say: "{row.last} goes to the last worktree; dd removes the one under the cursor, and asks first: n "
                    + "keeps it. A pinned session's worktree is never removed.",
                keys: ["{row.last}", "dd", "n"], target: "confirm",
                doneLine: "Nothing is removed until you say y, and the dialog names what goes."
            ) { _, now, seen in seen.contains(where: \.confirmationOpen) && !now.confirmationOpen },
            TutorStep(
                "Clean up worktrees",
                say: "Cleanup is off until you turn it on (Settings › Worktrees); here it removes worktrees "
                    + "idle for 3 days. {cleanup.run} cleans up now: it lists what goes and what it keeps, "
                    + "and asks first. n keeps everything.",
                keys: ["{cleanup.run}", "n"], target: "confirm",
                doneLine: "Dirty or unpushed work is never removed, and removed work is saved first: R in History."
            ) { _, now, seen in seen.contains(where: \.confirmationOpen) && !now.confirmationOpen },
            TutorStep(
                "Set up merging",
                say: "{repo.setup} sets up get it merged and get it green for the repo: heed samples its merged PRs "
                    + "and CI, proposes each setting with why, and replays its rules. ↩ twice gets to Validate, ⎋ "
                    + "closes without writing.",
                keys: ["{repo.setup}", "↩", "↩", "⎋"], target: "dialog",
                doneLine: "Config is written only on the last step's ↩; GitHub's own settings never change."
            ) { _, now, seen in seen.contains { $0.repoSetupStep >= 2 } && !now.repoSetupOpen },
        ], config: "[cleanup]\nenabled = true\nidle_days = 3\n"),
        TutorLesson(id: "history", title: "Insights", minutes: 2, world: .mondayMorning, steps: [
            TutorStep(
                "Pick one",
                say: "Insights' History: the work that ended, by day, newest first, each with its story on the line "
                    + "under it. {row.next} moves to an older one.",
                keys: ["{row.next}"], target: "historyList",
                doneLine: "Each keeps its prompt, branch, PRs and how it ended."
            ) { start, now, _ in now.cursor > start.cursor },
            TutorStep(
                "Filter by outcome",
                say: "{history.outcome} shows one outcome at a time: merged, closed, abandoned, cleaned up.",
                keys: ["{history.outcome}"], target: "historyList",
                doneLine: "{history.outcome} again cycles on; {timeline.repo} and {timeline.where} narrow by repo and "
                    + "place."
            ) { start, now, _ in now.historyOutcome != start.historyOutcome },
            TutorStep(
                "Every event",
                say: "{history.events} unfolds every event as its own line: sessions, worktrees, PRs and questions "
                    + "as they happened. {history.events} again folds them back into their work.",
                keys: ["{history.events}", "{history.events}"], target: "historyList",
                doneLine: "Removed worktrees stay there, struck through, with what was saved."
            ) { _, now, seen in seen.contains(where: \.historyEvents) && !now.historyEvents },
            TutorStep(
                "The ledger",
                say: "{history.ledger} shows the ledger: a short summary of each piece of work, written by a cheap "
                    + "model, kept after its worktree is gone. {history.list} comes back to History.",
                keys: ["{history.ledger}", "{history.list}"], target: "historyList",
                doneLine: "{ledger.summarize} in the ledger writes a summary now; {ledger.edit} edits one."
            ) { _, now, seen in seen.contains { $0.view == "ledger" } && now.view == "history" },
            TutorStep(
                "The dashboard",
                say: "{history.dashboard} shows the dashboard, where {view.insights} opens Insights: what shipped, "
                    + "agent time against the range before, your bests and your goals. {history.list} comes back "
                    + "to History.",
                keys: ["{history.dashboard}", "{history.list}"], target: "historyList",
                doneLine: "{dashboard.range} on the dashboard steps from a week to four and twelve weeks."
            ) { _, now, seen in seen.contains { $0.view == "dashboard" } && now.view == "history" },
            TutorStep(
                "The Mindmap",
                say: "{history.mindmap} shows the Mindmap: the work grouped into campaigns, with what was decided and "
                    + "what is still open, one Mindmap per org. {history.list} comes back.",
                keys: ["{history.mindmap}", "{history.list}"], target: "historyList",
                doneLine: "In the Mindmap {mindmap.in} and {mindmap.out} go in and out; {mindmap.accept} keeps where "
                    + "heed put a piece of work."
            ) { _, now, seen in seen.contains { $0.view == "mindmap" } && now.view == "history" },
            TutorStep(
                "The standup",
                say: "{history.standup} shows standup reports: your own questions answered from each org's Mindmap, "
                    + "on the days you choose. {history.list} comes back.",
                keys: ["{history.standup}", "{history.list}"], target: "historyList",
                doneLine: "In the standup {standup.copy} copies an answer and {standup.copy.all} the whole report."
            ) { _, now, seen in seen.contains { $0.view == "standup" } && now.view == "history" },
            TutorStep(
                "Reopen it",
                say: "{history.reopen} brings the session back: its worktree, and its agent resuming where it was.",
                keys: ["{history.reopen}"], target: "historyList",
                doneLine: "Back in Sessions. {history.again} starts the same prompt fresh instead."
            ) { start, now, _ in now.sessions > start.sessions },
        ]),
        TutorLesson(id: "goals", title: "Goals", minutes: 4, world: .mondayMorning, steps: [
            TutorStep(
                "Goals",
                say: "A goal is long-running work: sessions, chats and PRs belong to it, and its GOAL.md says what it "
                    + "is. {view.goals} opens Goals.",
                keys: ["{view.goals}"], target: "goalsList",
                doneLine: "Each goal with its score ring (– until something scores it) and what is on it."
            ) { _, now, _ in now.view == "goals" },
            TutorStep(
                "What is on it",
                say: "{goal.open} moves to the sessions and chats on the goal; {goal.open} on one goes there.",
                keys: ["{goal.open}", "{goal.open}"], target: "goalsList",
                doneLine: "On that session, in Sessions. Its summary carries the goal's name."
            ) { _, now, seen in seen.contains { $0.goalFocus == "links" } && now.view == "sessions" },
            TutorStep(
                "Back to its goal",
                say: "From any session on a goal, {goal.jump} jumps to the goal.",
                keys: ["{goal.jump}"], target: "inspectorGoal",
                doneLine: "Agents on a goal start and resume told to read its GOAL.md first."
            ) { start, now, _ in start.view == "sessions" && now.view == "goals" },
            TutorStep(
                "GOAL.md",
                say: "{goal.doc} shows the goal's GOAL.md and its versions. {goal.edit} edits it in place; every save "
                    + "is a version, and an older one restores as a new one.",
                keys: ["{goal.doc}"], target: "goalsDoc",
                doneLine: "{goal.doc} again is the goal's page."
            ) { _, now, _ in now.goalPane == "doc" },
            TutorStep(
                "The work suggests",
                say: "What sessions and chats on a goal find is written into its GOAL.md: decisions go in on their own, "
                    + "changes to what the goal is wait beside it. {goal.focus} back to the goals, {row.next} to the "
                    + "next one, and {goal.proposal.accept} accepts its first change ({goal.proposal.reject} says no).",
                keys: ["{goal.focus}", "{row.next}", "{goal.proposal.accept}"], target: "goalProposals",
                doneLine: "Accepted as a new version: the versions list shows what it changed."
            ) { _, now, seen in
                now.goalPane == "doc"
                    && seen.contains { $0.goalSelected == now.goalSelected && $0.goalProposals > now.goalProposals }
            },
            TutorStep(
                "Stranger walks",
                say: "Evaluators walk the goal as a stranger would: a fresh clone, the README only, every step timed, "
                    + "and a friction log of where they got stuck. {goal.doc} goes back to the goal's page first; "
                    + "{goal.evaluations} shows them.",
                keys: ["{goal.doc}", "{goal.evaluations}"], target: "goalEvaluations",
                doneLine: "The DX evaluator's walk on the left; on the right the same walk through other lenses "
                    + "({eval.lens 1} picks the next)."
            ) { _, now, _ in now.goalPane == "evaluations" },
            TutorStep(
                "Accept friction",
                say: "{goal.focus} moves to the friction log. {eval.accept} on an entry accepts it: it then costs the "
                    + "score a quarter of what it did.",
                keys: ["{goal.focus}", "{eval.accept}"], target: "goalFriction",
                doneLine: "{eval.fix} starts a session to fix one instead; once the fix merges heed walks again, "
                    + "and {eval.rewalk} walks again now."
            ) { start, now, _ in now.goalAccepted > start.goalAccepted },
            TutorStep(
                "Who should be in the room",
                say: "heed works out which experts the goal needs from its board: what is planned, what reviewers "
                    + "object to, what is unanswered. {goal.personas} shows them, gaps first.",
                keys: ["{goal.personas}"], target: "goalPersonas",
                doneLine: "Each persona with why now and how much of its work it has looked at. {persona.session}, "
                    + "{persona.chat} or {persona.reviewer} puts one to work; its file is yours to edit."
            ) { _, now, _ in now.goalPane == "personas" },
            TutorStep(
                "Where new work goes",
                say: "heed puts new sessions and chats on goals itself, and asks only when it is unsure. "
                    + "{goal.unassigned} opens Unassigned: what it decided lately, and why.",
                keys: ["{goal.unassigned}"], target: "goalsUnassigned",
                doneLine: "Attached on its own, proposed, left alone; and work on no goal that could be one."
            ) { _, now, _ in now.goalPane == "unassigned" },
            TutorStep(
                "Answer an ask",
                say: "An ask waits for one key: {goal.ask.yes} yes, {goal.ask.no} no, {goal.ask.move} another goal, "
                    + "{goal.ask.ignore} ignore things like it. The cursor is on one: say yes.",
                keys: ["{goal.ask.yes}"], target: "goalsUnassigned",
                doneLine: "On its goal. A no, a move or an undo ({goal.attach.undo}) becomes a line in attach.rules."
            ) { start, now, _ in now.goalAsks < start.goalAsks },
            TutorStep(
                "A goal at work",
                say: "A goal can be worked by several agents at once, and its lead talks to you: {goal.lead} opens its "
                    + "chat. The lead reports when something changed, asks with answers you tap, and takes what you "
                    + "type. On the right: what is at work, the plan, how close the goal is and its PRs.",
                keys: ["{goal.lead}"], target: "goalLead",
                doneLine: "A question waits as a card; tapping an answer is the whole reply. The amber chip in the "
                    + "header counts what waits for you. {lead.say} types to the lead, {swarm.task.add} adds a task "
                    + "and {swarm.pause} pauses the goal."
            ) { _, now, _ in now.goalPane == "overview" && now.goalSub == "lead" },
            TutorStep(
                "Who does what",
                say: "{goal.board} shows the agents as lanes against time, each part filling as it works, with the "
                    + "parts listed under it as Working, Planned and Done. A click on a part highlights it in both.",
                keys: ["{goal.board}"], target: "goalBoardPage",
                doneLine: "The now line is where the work is. A part waiting on another is drawn with a line to it."
            ) { _, now, _ in now.goalPane == "overview" && now.goalSub == "board" },
            TutorStep(
                "The plan",
                say: "{goal.swarm} shows the plan by phase, who does each task and what it waits for; on the right "
                    + "the lead's questions, every version and who decided what. {swarm.replan} asks the lead to "
                    + "re-plan; once it runs, {swarm.task.pause} pauses a task, and {swarm.order} shows the plan in "
                    + "merge order. :swarm.merge auto, heed or off sets how its PRs merge.",
                keys: ["{goal.swarm}"], target: "swarmPlan",
                doneLine: "{swarm.task.add} adds a task and shows what it does to the finish and the spend first."
            ) { _, now, _ in now.goalPane == "overview" && now.goalSub == "plan" },
            TutorStep(
                "Who decided what",
                say: "Every answer, pause, swap and plan change is a row in the goal's steering log, kept for good, "
                    + "and an overrule is a row of its own. {swarm.log.who} shows the whole log, by who decided.",
                keys: ["{swarm.log.who}"], target: "swarmSteering",
                doneLine: "{swarm.log.who} again shows only yours, then the controller's, the lead's, the agents' and "
                    + "heed's. {swarm.log.jump} goes between a question and its answer; on an answer someone else "
                    + "gave, a digit or {swarm.answer} overrules it. Questions that are yours wait as cards on the "
                    + "lead's page."
            ) { _, now, _ in now.goalSub == "plan" && now.goalFocus == "steering" },
            TutorStep(
                "One of your own",
                say: "{goal.new} opens a new goal; :goal.new with a title makes one at once. Make one.",
                keys: [":goal.new Faster search↩"], target: "goalsList",
                doneLine: "It opens on its page, which offers to plan it."
            ) { start, now, _ in
                now.goals > start.goals && now.goalPane == "overview" && now.goalNextStep == "sharpen"
            },
            TutorStep(
                "Sharpen it first",
                say: "heed reads what is true of the goal, not what you clicked, to say what to do next. First: "
                    + "{goal.sharpen} asks a model what the goal is and is not.",
                keys: ["{goal.sharpen}"], target: "goalsOverview",
                doneLine: "Its suggestions wait in GOAL.md; nothing changes until you say yes."
            ) { _, now, _ in now.goalPane == "doc" && now.goalProposals > 0 },
            TutorStep(
                "Take what fits",
                say: "{goal.proposal.accept} takes the first suggestion, {goal.proposal.reject} says no. Answer each "
                    + "of them.",
                keys: [
                    "{goal.proposal.accept}",
                    "{goal.proposal.accept}",
                    "{goal.proposal.accept}",
                    "{goal.proposal.accept}",
                ], target: "goalProposals",
                doneLine: "Sharpened, and it says when it is done: a done-when line came with the suggestions."
            ) { start, now, _ in start.goalProposals > 0 && now.goalProposals == 0 },
            TutorStep(
                "What is next",
                say: "{goal.doc} goes back to the goal's page, which offers to plan it.",
                keys: ["{goal.doc}"], target: "goalsOverview",
                doneLine: "Sharpen and Done when are ticked off; next is the plan, then the quality bars "
                    + "(:goal.bars.accept once they are right) and starting it. How close the goal is sits on the "
                    + "running goal's rail and in its row."
            ) { _, now, _ in now.goalPane == "overview" && now.goalNextStep == "work" },
            TutorStep(
                "Items from GitHub",
                say: "Some goals are a set on GitHub: review every open PR in a repo, close every issue with a label. "
                    + "A source adds the work for you: one item per PR or issue a query finds, each done by its rule. "
                    + "Add one.",
                keys: [":goal.source.add prs acme/docs-toolkit↩"], target: "goalSources",
                doneLine: "Add the work is ticked off, and the source's line is in Done when. When a goal reads like "
                    + "a set, heed proposes the source itself: {goal.source.accept} takes it."
            ) { start, now, _ in now.goalSources > start.goalSources && now.goalNextStep != "work" },
        ]),
        TutorLesson(id: "first-goal", title: "Plan a goal", minutes: 4, world: .mondayMorning, steps: [
            TutorStep(
                "The wizard",
                say: "{goal.new} in Goals makes a goal and walks it through three stages before any work starts: Plan, "
                    + "Done when, Getting it done. :goal.wizard walks one you have: open Goals and run it on the goal "
                    + "under the cursor.",
                keys: ["{view.goals}", ":goal.wizard↩"], target: "goalWizard",
                doneLine: "Plan: a big model reads the goal (and its repos) and asks one question at a time."
            ) { _, now, _ in now.wizardStep == "plan" && now.wizardTurns >= 1 },
            TutorStep(
                "Answer with a pick",
                say: "{wizard.pick 1} picks the planner's first option; {wizard.answer} types an answer of your own.",
                keys: ["{wizard.pick 1}"], target: "wizardPlan",
                doneLine: "The plan on the right is a new version, saved in GOAL.md too. Tap an item to open it."
            ) { start, now, _ in now.wizardAnswers > start.wizardAnswers && now.wizardTurns > start.wizardTurns },
            TutorStep(
                "Continue",
                say: "The prompt at the foot of the chat says when the plan is ready; {wizard.next} goes on to Done "
                    + "when.",
                keys: ["{wizard.next}"], target: "wizardPlan",
                doneLine: "Done when: the lines that must be true, each with how it is checked. {wizard.invite} "
                    + "invites a reviewer on the Plan stage."
            ) { _, now, _ in now.wizardStep == "done" && now.wizardCriteria > 0 },
            TutorStep(
                "TL;DR",
                say: "{goal.tldr} on any stage, and on a goal's page, shows where the goal stands: each stage, what is "
                    + "settled and what is still open.",
                keys: ["{goal.tldr}"], target: "tldr",
                doneLine: "{tldr.copy} copies it as markdown. It is written again only when something changed."
            ) { _, now, _ in now.tldrOpen },
            TutorStep(
                "Getting it done",
                say: "Close it, then {wizard.next} writes the lines into GOAL.md's Done when, and a cheap call splits "
                    + "the plan into parts, each on one of your agents.",
                keys: ["{goal.tldr}", "{wizard.next}"], target: "wizardGo",
                doneLine: "Three sliders: how granular, max budget, autonomy. The board redraws on every tick; "
                    + "{go.part next} picks a part and {go.pin} puts it on another agent."
            ) { _, now, _ in !now.tldrOpen && now.wizardStep == "go" && now.wizardParts > 0 },
            TutorStep(
                "Get it done",
                say: "{go.start} starts it: the distribution is the swarm's approved plan and the agents light up.",
                keys: ["{go.start}"], target: "wizardGo",
                doneLine: "This is the goal's page now: the same board, live, with one next step for you. Anything "
                    + "that needs you lands in Needs you."
            ) { start, now, _ in now.goalsStarted > start.goalsStarted },
        ]),
        TutorLesson(id: "log", title: "Call log", minutes: 2, world: .mondayMorning, steps: [
            TutorStep(
                "One kind at a time",
                say: "This is the call log, which :log opens: every command heed ran, its GitHub calls and its own "
                    + "model calls, newest first, with how long each took. {log.kind} shows one kind at a time.",
                keys: ["{log.kind}"], target: "logList",
                doneLine: "Shell commands only. The call under the cursor shows in full on the right."
            ) { start, now, _ in now.logKind != start.logKind },
            TutorStep(
                "heed's model calls",
                say: "{log.kind} on to llm: summaries and other cheap-model calls, with the agent that took each, "
                    + "its tokens and cost.",
                keys: ["{log.kind}"], target: "logUsage",
                doneLine: "The strip above sums today's model calls per agent, against the daily caps in Settings."
            ) { _, now, _ in now.logKind == "llm" },
            TutorStep(
                "Only what failed",
                say: "{log.kind} until all kinds show again, then {log.failed}: only the calls that failed.",
                keys: ["{log.kind}", "{log.failed}"], target: "logList",
                doneLine: "{log.failed} again shows everything. {log.copy} copies the command under the cursor."
            ) { _, now, _ in now.logKind.isEmpty && now.logFailed },
        ]),
        TutorLesson(id: "agents", title: "Agents", minutes: 3, world: .mondayMorning, steps: [
            TutorStep(
                "Read the states",
                say: "Each glyph is an agent's state: working, idle, blocked, asking, done. {session.attention} goes to one that needs you.",
                keys: ["{session.attention}"], target: "sidebar",
                doneLine: "Agents report through hooks; a dotted ring means heed read the screen instead."
            ) { _, now, _ in now.needsYou },
            TutorStep(
                "What they ask, in one place",
                say: "The amber segment of the Needs you pill up top counts agents blocked on a permission. {approvals.open} lists them all, "
                    + "oldest first; ⎋ closes, they keep waiting.",
                keys: ["{approvals.open}", "⎋"], target: "dialog",
                doneLine: "There, y allows the selected one and n denies it, and the next is selected; Y and N answer all."
            ) { _, now, seen in seen.contains { $0.overlay == "approvals" } && now.overlay == nil },
            TutorStep(
                "Answer it",
                say: "{mode.insert} types into its agent, as in any terminal. ⇧⎋ comes back.",
                keys: ["{mode.insert}", "⇧⎋"], target: "panes",
                doneLine: "Clicking a pane enters INSERT on it too."
            ) { _, now, seen in seen.contains { $0.mode == .insert } && now.mode == .normal },
            TutorStep(
                "Park what can wait",
                say: "Move to the working session, the one with the typing bars, and press {session.park}: parked, it waits at the bottom.",
                keys: ["{session.park}"], target: "sidebar",
                doneLine: "{session.park} again brings it back. A session that needs you stays in sight even parked."
            ) { start, now, _ in now.parked > start.parked },
        ]),
        TutorLesson(id: "hosts", title: "Hosts", minutes: 3, world: .mondayMorning, steps: [
            TutorStep(
                "Your hosts",
                say: "{host.open} lists the machines heed drives over ssh, and what each has: git, zmx, agents. ⎋ closes it.",
                keys: ["{host.open}", "⎋"], target: "dialog",
                doneLine: "Hosts in your ~/.ssh/config are there to add. One without zmx shows the line that installs it."
            ) { _, now, seen in seen.contains(where: \.hostsOpen) && !now.hostsOpen },
            TutorStep(
                "One host at a time",
                say: "{host.filter} narrows the view to one host: type dev, and ↩ keeps the filter.",
                keys: ["{host.filter}", "↩"], target: "statusBar",
                doneLine: "Only what runs on @devbox. A remote session carries a rail and chip in its host's colour."
            ) { _, now, _ in !now.filtering && now.filter.hasPrefix("@") },
            TutorStep(
                "Pick a host's repo",
                say: "{work.start} on the @devbox session and say what you want done: its repo there comes first. ⌃n if not.",
                keys: ["{work.start}"], target: "dialog",
                doneLine: "The line over the command says where it will run, and whether zmx keeps it alive."
            ) { _, now, _ in now.startWorkOpen && now.startWorkRepo?.hasSuffix("@devbox") == true },
            TutorStep(
                "Start it there",
                say: "⌘↩: the worktree and the agent are made on @devbox, not on this Mac.",
                keys: ["⌘↩"], target: "dialog",
                doneLine: "Its pane is ssh into a zmx session on the host: drop the link and the agent keeps going."
            ) { start, now, _ in now.hostSessions > start.hostSessions },
        ]),
        TutorLesson(id: "diff", title: "Diff", minutes: 2, world: .mondayMorning, steps: [
            TutorStep(
                "Open the overlay",
                say: "{overlay.diff} shows what the session changed: committed, staged and unstaged.",
                keys: ["{overlay.diff}"], target: "diffBody",
                doneLine: "⇥ switches between committed, staged and unstaged."
            ) { _, now, _ in now.overlay == "diff" },
            TutorStep(
                "Hunk by hunk",
                say: "{diff.hunk.next} jumps to the next hunk, {diff.hunk.prev} back.",
                keys: ["{diff.hunk.next}", "{diff.hunk.prev}"], target: "diffBody",
                doneLine: "{diff.file.next} and {diff.file.prev} move between files."
            ) { start, now, _ in now.diffRow != start.diffRow || now.diffFile != start.diffFile },
            TutorStep(
                "Send a note back",
                say: "{diff.ask} opens a comment box under the hunk: what you type there is a note for the agent.",
                keys: ["{diff.ask}"], target: "diffBody",
                doneLine: "↩ adds it to the batch, ⌘↩ sends it now, ⎋ cancels. {diff.ask.now} asks right away."
            ) { _, now, _ in now.diffNoteOpen },
        ]),
    ]
}
