import AppKit
import HeedCore

/// Running a task: the Run a task palette (`!`), the Runs card under the agent's (one tab per task), and the keys of
/// RUN, the named state over NORMAL the card has while it holds the keys (`TaskRuns.focused`).
extension AppModel {
    // MARK: The palette

    /// `task.run` with no name: the palette over the session's tasks, narrowed by typing.
    struct TaskPickerState {
        var picker: Typeahead<TaskSpec>
        var notes: [String]
        var loading: Bool
        var sessionID: String
        /// The agent's working folder, and where it is (this Mac or a host): where a run goes.
        var folder: String
        var place: String
    }

    /// The worktree a session's tasks run in, and where: its first repo's.
    func taskWorktree(of session: Session) -> (path: String, location: Location, pinned: [TaskSpec])? {
        // Sessions from before heed kept their paths: the worktree they own, else where their first pane runs.
        guard let path = session.worktreePaths.first
            ?? worktrees.first(where: { session.owns($0) && $0.repo == session.repos.first })?.path
            ?? layouts[session.id]?.tabs.first?.tree.panes.first?.directory
        else { return nil }
        return (path, session.location, session.repos.first.flatMap { settings.tasks[$0.slug] } ?? [])
    }

    private static func taskPicker(_ result: TaskDiscovery.Result, recents: [String]) -> Typeahead<TaskSpec> {
        Typeahead(items: TaskPalette.ordered(result.tasks, recents: recents)) { [
            $0.name,
            $0.source.rawValue,
            $0.detail ?? "",
        ] }
    }

    private func pickerState(
        _ result: TaskDiscovery.Result, loading: Bool, session: String, path: String, location: Location
    ) -> TaskPickerState {
        let place = TaskPalette.place(directory: path, location: location)
        return TaskPickerState(
            picker: Self.taskPicker(result, recents: recentTaskNames(session: session, path: path)),
            notes: result.notes,
            loading: loading, sessionID: session,
            folder: place.folder, place: place.where
        )
    }

    /// The names of the tasks this worktree ran, the latest first: the picker lists them before the rest.
    func recentTaskNames(session: String, path: String) -> [String] {
        let runs = (taskRuns[session]?.tabs ?? []).sorted { ($0.finished ?? $0.started) > ($1.finished ?? $1.started) }
        var seen: [String] = runs.map(\.name)
        let earlier = taskHistory.filter { $0.key.hasPrefix(path + "|") }
            .compactMap { entry in entry.value.entries.first.map { (
                name: entry.key.split(separator: "|", maxSplits: 2).last.map(String.init) ?? "",
                at: $0.at
            ) } }
            .sorted { $0.at > $1.at }
        for item in earlier where !item.name.isEmpty && !seen.contains(item.name) {
            seen.append(item.name)
        }
        return seen
    }

    /// The picker's recents now.
    var taskPickerRecents: [String] {
        guard let state = taskPicker, let session = sessions.first(where: { $0.id == state.sessionID }),
              let path = taskWorktree(of: session)?.path else { return [] }
        return recentTaskNames(session: state.sessionID, path: path)
    }

    /// Why a session's tasks are off, or nil (`TaskGate`): it started from an external contributor's work.
    func taskRefusal(of sessionID: String) -> String? {
        TaskGate.refusal(origin: sessions.first { $0.id == sessionID }?.origin)
    }

    /// `task.run [name]` (`!`): runs the named task in the Runs card, or opens the palette over the session's tasks.
    /// `inTab` runs it in a terminal tab instead (`task.run.tab`, ⇧↩ in the palette).
    func runTask(named name: String?, inTab: Bool = false) {
        guard let session = currentSession, let (path, location, pinned) = taskWorktree(of: session) else {
            return flash = "no session here"
        }
        if let why = taskRefusal(of: session.id) { return say(why) }
        if let name {
            guard let task = (taskCache[path]?.tasks ?? pinned).first(where: { $0.name == name }) else {
                // Not read yet: read, then run it.
                Task {
                    await loadTasks(path: path, location: location, pinned: pinned)
                    guard let task = taskCache[path]?.tasks.first(where: { $0.name == name }) else {
                        return flash = "no task \(name) here (! lists them)"
                    }
                    run(task, in: session.id, directory: path, location: location, inTab: inTab)
                }
                return
            }
            return run(task, in: session.id, directory: path, location: location, inTab: inTab)
        }
        let cached = taskCache[path]
        taskPicker = pickerState(
            cached ?? TaskDiscovery.Result(tasks: pinned), loading: cached == nil, session: session.id, path: path,
            location: location
        )
        if cached == nil { Task { await loadTasks(path: path, location: location, pinned: pinned) } }
    }

    /// `task.refresh`: reads the session's tasks again (a branch that added a target, a trusted mise config).
    func refreshTasks() {
        guard let session = currentSession, let (path, location, pinned) = taskWorktree(of: session) else {
            return flash = "no session here"
        }
        if let why = taskRefusal(of: session.id) { return say(why) }
        taskPicker?.loading = true
        Task {
            await loadTasks(path: path, location: location, pinned: pinned)
            flash = "\(taskCache[path]?.tasks.count ?? 0) tasks in \(session.worktreeName)"
        }
    }

    /// Discovers a worktree's tasks off the main actor, and updates the palette when it shows that session.
    private func loadTasks(path: String, location: Location, pinned: [TaskSpec]) async {
        guard !isFixture else {
            taskCache[path] = TaskDiscovery.Result(tasks: pinned)
            taskPicker?.loading = false
            return
        }
        // A session that started from external work does not have `mise tasks ls` or `make -pRrq` run in its worktree:
        // they evaluate the repo's own files (`TaskDiscovery`, `ExternalGate.recreateWorktree`).
        let external = sessions.contains { $0.origin != nil && $0.worktreePaths.contains(path) }
        let result = await TaskDiscovery.discover(at: path, on: location, pinned: pinned, external: external)
        taskCache[path] = result
        if let state = taskPicker, let session = sessions.first(where: { $0.id == state.sessionID }),
           taskWorktree(of: session)?.path == path
        {
            taskPicker = pickerState(result, loading: false, session: state.sessionID, path: path, location: location)
        }
    }

    func answerTaskPicker(_ stroke: KeyStroke) {
        guard var state = taskPicker else { return }
        if let text = pasted(stroke) {
            state.picker.paste(text)
            taskPicker = state
            return
        }
        if stroke == KeyStroke("r", .control) { return refreshTasks() }
        // ⇧↩: the same task in a terminal tab, where you can type into it and it stays in the strip.
        if stroke == KeyStroke("CR", .shift) {
            let matches = state.picker.matches
            guard matches.indices.contains(state.picker.cursor) else { return }
            return pick(matches[state.picker.cursor], inTab: true)
        }
        switch state.picker.handle(stroke) {
        case .handled: taskPicker = state
        case .cancel: taskPicker = nil
        case let .picked(task): pick(task, inTab: false)
        }
    }

    func cancelTaskPicker() { taskPicker = nil }

    /// How the task's tab in the card last went, as the palette reads it (`✓ 2m`, `✕ 5m`, `○` never run).
    func lastRunBadge(of task: TaskSpec) -> (glyph: String, age: String) {
        let run = taskPicker.flatMap { taskRuns[$0.sessionID] }?.tabs
            .first { $0.name == task.name && $0.source == task.source }
        return RunControl.badge(of: run, now: Clock.now)
    }

    /// What the picker's detail pane says about `task`: its command, what its last run printed and how its runs went.
    func taskDetail(of task: TaskSpec) -> (command: String, tail: [String], history: TaskHistory?, running: Bool) {
        guard let state = taskPicker, let session = sessions.first(where: { $0.id == state.sessionID }),
              let path = taskWorktree(of: session)?.path
        else { return (task.command, [], nil, false) }
        let run = taskRuns[state.sessionID]?.tabs.first { $0.name == task.name && $0.source == task.source }
        let tail = run.flatMap { output(of: $0) }.map { TaskPalette.tail(of: $0) } ?? []
        let history = taskHistory[TaskPalette.historyKey(directory: path, source: task.source, name: task.name)]
        return (task.command, tail, history, run?.isRunning == true)
    }

    /// Tasks set from outside discovery for the session under the cursor: the fake world's, for screenshots.
    func showTasks(_ tasks: [TaskSpec]) {
        guard let session = currentSession, let path = taskWorktree(of: session)?.path else { return }
        taskCache[path] = TaskDiscovery.Result(tasks: tasks)
    }

    /// Picks a task by click.
    func pickTask(_ task: TaskSpec) { pick(task, inTab: false) }

    private func pick(_ task: TaskSpec, inTab: Bool) {
        guard let state = taskPicker, let session = sessions.first(where: { $0.id == state.sessionID }),
              let (path, location, _) = taskWorktree(of: session)
        else { return }
        taskPicker = nil
        run(task, in: session.id, directory: path, location: location, inTab: inTab)
    }

    /// A task goes where it was asked to: a launch configuration heed cannot run opens VS Code, a terminal tab when
    /// asked for one, else the Runs card.
    private func run(_ task: TaskSpec, in sessionID: String, directory: String, location: Location, inTab: Bool) {
        if let why = taskRefusal(of: sessionID) { return say(why) }
        if task.opensInEditor { return openInEditor(directory: directory, location: location) }
        if inTab { return startInTab(task, in: sessionID, directory: directory, location: location) }
        startRun(task, in: sessionID, directory: directory, location: location)
    }

    func openInEditor(directory: String, location: Location) {
        guard location.isLocal else { return flash = "open it in VS Code on \(location.hostName ?? "the host")" }
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.microsoft.VSCode") else {
            return flash = "VS Code is not installed"
        }
        NSWorkspace.shared.open(
            [URL(fileURLWithPath: directory)], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()
        )
        flash = "opened \(URL(fileURLWithPath: directory).lastPathComponent) in VS Code"
    }

    /// A task in a terminal tab of its own, as pinned tasks open: its command running, its exit code setting the tab's
    /// glyph.
    func startInTab(_ task: TaskSpec, in sessionID: String, directory: String, location: Location) {
        if let why = taskRefusal(of: sessionID) { return say(why) }
        guard var layout = layouts[sessionID] else { return }
        let pane = task.pane(directory: directory, location: location)
        layout.tabs.append(PaneTab(title: task.name, tree: .leaf(pane)))
        layout.activeTab = layout.tabs.count - 1
        TerminalSurfaces.shared.autostartPanes.insert(pane.id)
        commit(.layoutChanged(session: sessionID, layout))
        flash = "running \(task.name) (\(task.source.rawValue))"
    }

    // MARK: The Run control

    /// The footer's Run control: where the footer shows a session's worktree (Sessions, not a chat), what that
    /// worktree last ran. Nil elsewhere.
    var runControl: (state: RunControl.State, worktree: String, held: String?)? {
        guard view == .sessions, let session = currentSession, !session.isChat,
              let (path, _, _) = taskWorktree(of: session)
        else { return nil }
        // Work from an external contributor: the control stays, off, and says why (hover, or ! says it too).
        if let why = taskRefusal(of: session.id) {
            return (.held, URL(fileURLWithPath: path).lastPathComponent, why)
        }
        // Not read yet counts as having tasks: "no tasks" is only said after the worktree was read and offered none.
        let hasTasks = taskCache[path].map { !$0.tasks.isEmpty } ?? true
        let state = RunControl.state(of: taskRuns[session.id]?.tabs ?? [], hasTasks: hasTasks, now: Clock.now)
        return (state, URL(fileURLWithPath: path).lastPathComponent, nil)
    }

    /// Reads the focused session's tasks when the control first shows for it, so "no tasks" is true and not a guess.
    func readTasksForControl() {
        guard let session = currentSession, let (path, location, pinned) = taskWorktree(of: session),
              taskCache[path] == nil, taskRefusal(of: session.id) == nil
        else { return }
        Task { await loadTasks(path: path, location: location, pinned: pinned) }
    }

    /// `task.rerun` (`g!`, a click on `test ✓ 2m`): the session's last task again in the card; the palette when
    /// nothing ran yet.
    func rerunLastTask() {
        guard let id = currentSession?.id, let runs = taskRuns[id], let last = RunControl.last(of: runs.tabs) else {
            return runTask(named: nil)
        }
        if let running = runs.tabs.first(where: \.isRunning) { return showRunsCard(at: running.id) }
        runAgain(last)
    }

    /// `task.show`: the card with the running tab open, else the one that finished last.
    func showRunsCard(at pane: String? = nil) {
        guard let id = currentSession?.id, let runs = taskRuns[id], !runs.isEmpty else {
            return flash = "no runs here (! runs a task)"
        }
        let target = pane ?? runs.tabs.first(where: \.isRunning)?.id ?? RunControl.last(of: runs.tabs)?.id
        if let index = target.flatMap({ runs.index(ofPane: $0) }) { selectRun(index) }
    }

    /// `task.stop`: ⌃c into the running task, whichever tab is open.
    func stopRunningTask() {
        guard let id = currentSession?.id, let runs = taskRuns[id],
              let index = runs.tabs.firstIndex(where: \.isRunning)
        else { return flash = "nothing is running" }
        editRuns { $0.select(index) }
        stopRun()
    }

    // MARK: The Runs card

    /// The current session's card, when it has tabs.
    var currentRuns: TaskRuns? {
        guard let id = currentSession?.id, let runs = taskRuns[id], !runs.isEmpty else { return nil }
        return runs
    }

    /// The Runs card has the keys: RUN (`modeName`), and the scope its keys live in.
    var runsFocused: Bool { view == .sessions && askSelected == nil && currentRuns?.focused == true }

    /// The card fills the column: the agent's card steps aside.
    var runsZoomed: Bool { view == .sessions && currentRuns?.zoomed == true }

    /// Starts `task` in the session's card. The same task reuses its tab and replaces its output; one still running
    /// focuses its tab instead of starting a second copy; another opens a new tab. The card opens on the first run
    /// without taking the keys from the agent.
    func startRun(_ task: TaskSpec, in sessionID: String, directory: String, location: Location) {
        if let why = taskRefusal(of: sessionID) { return say(why) }
        var runs = taskRuns[sessionID] ?? TaskRuns()
        switch runs.start(task, directory: directory, location: location, now: Clock.now) {
        case let .opened(run):
            taskRuns[sessionID] = runs
            TerminalSurfaces.shared.autostartPanes.insert(run.id)
            flash = "running \(task.name) (\(task.source.rawValue)) in the Runs card"
        case let .replaced(run):
            taskRuns[sessionID] = runs
            taskResults[run.id] = nil
            TerminalSurfaces.shared.autostartPanes.insert(run.id)
            TerminalSurfaces.shared.restart(run.pane, sessionID: sessionID)
            flash = "running \(task.name) again"
        case .focusedRunning:
            taskRuns[sessionID] = runs
            flash = "\(task.name) is still running"
        }
    }

    /// A task's exit code reached heed (`heed task-exit`): its tab, if it is in a Runs card, is finished.
    func runFinished(pane: String, code: Int) {
        for (session, runs) in taskRuns where runs.index(ofPane: pane) != nil {
            var runs = runs
            runs.finish(pane: pane, code: code, at: Clock.now)
            taskRuns[session] = runs
            if let run = runs.tabs.first(where: { $0.id == pane }), let finished = run.finished {
                let key = TaskPalette.historyKey(directory: run.pane.directory, source: run.source, name: run.name)
                taskHistory[key, default: TaskHistory()].record(
                    .init(duration: finished.timeIntervalSince(run.started), exit: code, at: finished)
                )
            }
        }
    }

    /// Whether `pane` is a Runs card's terminal.
    func isRunPane(_ pane: String) -> Bool { taskRuns.values.contains { $0.index(ofPane: pane) != nil } }

    /// A run's terminal ended (its shell exited): its tab goes.
    func runPaneExited(_ pane: String) -> Bool {
        guard let session = taskRuns.first(where: { $0.value.index(ofPane: pane) != nil })?.key else { return false }
        var runs = taskRuns[session] ?? TaskRuns()
        if let index = runs.index(ofPane: pane) { runs.close(at: index) }
        taskRuns[session] = runs
        TerminalSurfaces.shared.close(paneID: pane)
        taskResults[pane] = nil
        if runs.isEmpty, mode == .insert, currentSession?.id == session { enterNormal() }
        return true
    }

    /// A session closed or deleted: its card's terminals end with it.
    func closeTaskRuns(of session: String) {
        guard let runs = taskRuns.removeValue(forKey: session) else { return }
        for run in runs.tabs {
            TerminalSurfaces.shared.close(paneID: run.id)
            taskResults[run.id] = nil
        }
    }

    func editRuns(_ edit: (inout TaskRuns) -> Void) {
        guard let id = currentSession?.id, var runs = taskRuns[id], !runs.isEmpty else { return }
        edit(&runs)
        taskRuns[id] = runs
    }

    /// `⌃w j` from the bottom of the agent's tab: onto the Runs card. False when the session has none (the keys then
    /// move between the tab's panes as before).
    func focusRunsBelow() -> Bool {
        guard view == .sessions, !runsFocused, currentRuns != nil else { return false }
        if let tab = currentTab, tab.tree.neighbor(of: tab.focused, .down) != nil { return false }
        editRuns { $0.focused = true }
        return true
    }

    /// Back to the agent's pane.
    func leaveRuns() {
        editRuns { $0.focused = false }
    }

    /// A click in a run's terminal or on its card: the card has the keys, and INSERT types into it.
    func clickedRun(_ pane: String? = nil) {
        guard !dialogOpen, !filtering else { return }
        editRuns {
            $0.focused = true
            if let pane, let index = $0.index(ofPane: pane) { $0.select(index) }
        }
        enterInsert()
    }

    /// A tab's ×: closes that tab, whichever is open.
    func closeRunTab(_ index: Int) {
        closeRuns { $0.close(at: index) }
    }

    func selectRun(_ index: Int) {
        editRuns {
            $0.select(index)
            $0.focused = true
        }
    }

    /// The commands of RUN. Each acts on the current session's card.
    func performTaskRun(_ name: String) {
        guard currentRuns != nil else { return flash = "no runs here (! runs a task)" }
        switch name {
        case "taskrun.again": runAgain()
        case "taskrun.stop": stopRun()
        case "taskrun.send": sendRunOutput()
        case "taskrun.copy": copyRunOutput()
        case "taskrun.zoom": editRuns { $0.zoomed.toggle() }
        case "taskrun.next": editRuns { $0.move(by: 1) }
        case "taskrun.prev": editRuns { $0.move(by: -1) }
        case "taskrun.close": closeRuns { $0.close() }
        case "taskrun.close.finished": closeRuns { $0.closeFinished() }
        case "taskrun.close.all": closeRuns { $0.closeAll() }
        case "taskrun.leave": leaveRuns()
        default: break
        }
    }

    /// The tab's task again, in the same tab. Still running: it says so and stays.
    private func runAgain() {
        guard let run = currentRuns?.current else { return }
        runAgain(run)
    }

    private func runAgain(_ run: TaskRun) {
        guard let session = currentSession, let (path, location, _) = taskWorktree(of: session) else { return }
        // The task as the worktree defines it now, else as the tab ran it.
        let task = taskCache[path]?.tasks.first { $0.name == run.name && $0.source == run.source }
            ?? TaskSpec(name: run.name, command: run.command, source: run.source)
        startRun(task, in: session.id, directory: run.pane.directory, location: location)
    }

    /// ⌃c into the open run. It ends the command; the shell stays, so the exit code still arrives.
    private func stopRun() {
        guard let run = currentRuns?.current else { return }
        guard run.isRunning else { return flash = "\(run.name) is not running" }
        TerminalSurfaces.shared.interrupt(paneID: run.id)
        flash = "stopping \(run.name)"
    }

    /// What the open run printed, as far back as its terminal keeps it.
    func output(of run: TaskRun) -> String? {
        TerminalSurfaces.shared.allText(paneID: run.id)
            ?? (ShotMode.active ? Fixtures.transcripts[run.id] : nil)
    }

    private func sendRunOutput() {
        guard let session = currentSession, let run = currentRuns?.current else { return }
        guard let text = output(of: run), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return flash = "\(run.name) has printed nothing yet"
        }
        guard let agent = layouts[session.id]?.tabs.flatMap(\.tree.panes).first(where: { $0.role == .agent }),
              TerminalSurfaces.shared.hasTerminal(paneID: agent.id)
        else { return flash = "no agent to send it to" }
        // Typed, not sent: you read it and press return in the agent's pane.
        TerminalSurfaces.shared.typeText(TaskPalette.report(run, output: text), paneID: agent.id)
        flash = "typed \(run.name)'s output into the agent; ↩ in its pane sends it"
    }

    private func copyRunOutput() {
        guard let run = currentRuns?.current else { return }
        guard let text = output(of: run), !text.isEmpty else { return flash = "\(run.name) has printed nothing yet" }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text.trimmingCharacters(in: .whitespacesAndNewlines), forType: .string)
        flash = "copied \(run.name)'s output"
    }

    /// Closes tabs (and ends their terminals, and with them what runs). The card goes with its last tab.
    private func closeRuns(_ close: (inout TaskRuns) -> [String]) {
        guard let id = currentSession?.id, var runs = taskRuns[id] else { return }
        let gone = close(&runs)
        taskRuns[id] = runs.isEmpty ? nil : runs
        for pane in gone {
            TerminalSurfaces.shared.close(paneID: pane)
            taskResults[pane] = nil
        }
        if runs.isEmpty, mode == .insert { enterNormal() }
        if !gone.isEmpty { flash = gone.count == 1 ? "closed the tab" : "closed \(gone.count) tabs" }
    }
}

extension AppModel {
    /// One tab of a Runs card the fake world shows.
    struct ShotRun {
        var name: String
        /// The pane id its transcript is kept under (`Fixtures.transcripts`).
        var pane: String
        /// Nil while it runs.
        var exit: Int?
        var ranFor: TimeInterval
        var endedAgo: TimeInterval
        var source: TaskSource = .mise
    }

    /// The session under the cursor with a Runs card of these tabs, for screenshots: in the card, where the real ones
    /// are started.
    func showRuns(_ shots: [ShotRun], focused: Bool) {
        guard let session = currentSession, let (path, location, _) = taskWorktree(of: session) else { return }
        var runs = TaskRuns()
        let now = Clock.now
        for shot in shots {
            let task = TaskSpec(name: shot.name, command: "mise run \(shot.name)", source: shot.source)
            let started = now.addingTimeInterval(-(shot.exit == nil ? shot.ranFor : shot.endedAgo + shot.ranFor))
            _ = runs.start(task, directory: path, location: location, now: started, paneID: shot.pane)
            if let exit = shot.exit { runs.finish(
                pane: shot.pane,
                code: exit,
                at: started.addingTimeInterval(shot.ranFor)
            ) }
        }
        runs.select(0)
        taskRuns[session.id] = runs
        taskPicker?.loading = false
        if focused { editRuns { $0.focused = true } }
    }
}
