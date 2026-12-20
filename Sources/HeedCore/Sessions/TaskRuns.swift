import Foundation

/// One task's tab in the Runs card: the pane its terminal runs in, and how the run is going.
public struct TaskRun: Hashable, Sendable, Identifiable {
    /// The pane's id: the run's terminal is kept under it.
    public var id: String { pane.id }
    /// The task's name: with its source, what makes it the same task the next time it is run.
    public var name: String
    public var source: TaskSource
    public var command: String
    public var pane: PaneSpec
    /// When this run began; a run again begins it anew.
    public var started: Date
    /// When it ended, with its exit code; nil while it runs.
    public var finished: Date?
    public var exit: Int?
    /// How many times this tab has run its task: 1 for the first.
    public var runs: Int

    public var isRunning: Bool { finished == nil }
    public var passed: Bool { exit == 0 }

    /// How long it has run, or ran.
    public func elapsed(at now: Date) -> TimeInterval { max((finished ?? now).timeIntervalSince(started), 0) }

    /// Where it runs: this Mac, or the host's name.
    public var place: String { pane.location.hostName ?? "this Mac" }

    /// The worktree's folder name, for the strip.
    public var worktree: String { URL(fileURLWithPath: pane.directory).lastPathComponent }

    func isSame(_ task: TaskSpec) -> Bool { name == task.name && source == task.source }
}

/// The Runs card of a session: one tab per task, under the agent's card. Pure state; the app starts and ends the
/// terminals. The rules (from the design):
/// - the pane opens on the first run and closes with its last tab;
/// - the same task reuses its tab, replacing the output;
/// - a task still running focuses its tab instead of starting a second copy;
/// - a different task opens a new tab.
public struct TaskRuns: Hashable, Sendable {
    public var tabs: [TaskRun] = []
    public var active = 0
    /// Whether the keys are the card's (the RUN state), rather than the agent's.
    public var focused = false
    /// The card fills the column.
    public var zoomed = false

    public init() {}

    /// What starting a task did.
    public enum Start: Hashable, Sendable {
        /// A new tab; its terminal starts.
        case opened(TaskRun)
        /// The task's tab runs it again; its terminal starts over in the same tab.
        case replaced(TaskRun)
        /// It was still running: that tab is in front, and nothing started.
        case focusedRunning(TaskRun)
    }

    public var isEmpty: Bool { tabs.isEmpty }
    public var current: TaskRun? { tabs.indices.contains(active) ? tabs[active] : nil }
    public func index(ofPane id: String) -> Int? { tabs.firstIndex { $0.id == id } }

    public mutating func start(
        _ task: TaskSpec, directory: String, location: Location, now: Date, paneID: String = UUID().uuidString
    ) -> Start {
        if let index = tabs.firstIndex(where: { $0.isSame(task) }) {
            active = index
            if tabs[index].isRunning { return .focusedRunning(tabs[index]) }
            tabs[index].started = now
            tabs[index].finished = nil
            tabs[index].exit = nil
            tabs[index].runs += 1
            tabs[index].command = task.command
            return .replaced(tabs[index])
        }
        var pane = task.pane(directory: directory, location: location)
        pane.id = paneID
        let run = TaskRun(
            name: task.name, source: task.source, command: task.command, pane: pane, started: now, runs: 1
        )
        tabs.append(run)
        active = tabs.count - 1
        return .opened(run)
    }

    /// The run in `pane` ended with `code`. False when no tab has it.
    @discardableResult
    public mutating func finish(pane id: String, code: Int, at now: Date) -> Bool {
        guard let index = index(ofPane: id) else { return false }
        tabs[index].finished = now
        tabs[index].exit = code
        return true
    }

    /// The run in `pane` stopped without an exit code (Stop, or its shell ended): finished, with no exit status.
    @discardableResult
    public mutating func stopped(pane id: String, at now: Date) -> Bool {
        guard let index = index(ofPane: id), tabs[index].isRunning else { return false }
        tabs[index].finished = now
        return true
    }

    /// The next tab (`offset` 1) or the one before (-1), wrapping.
    public mutating func move(by offset: Int) {
        guard tabs.count > 1 else { return }
        active = ((active + offset) % tabs.count + tabs.count) % tabs.count
    }

    public mutating func select(_ index: Int) {
        guard tabs.indices.contains(index) else { return }
        active = index
    }

    /// Closes tab `index` (the open one by default); returns the pane to end. The pane closes with its last tab.
    @discardableResult
    public mutating func close(at index: Int? = nil) -> [String] {
        let index = index ?? active
        guard tabs.indices.contains(index) else { return [] }
        let gone = tabs.remove(at: index)
        if index < active { active -= 1 }
        settle()
        return [gone.id]
    }

    /// Closes every tab that is not running; returns their panes.
    @discardableResult
    public mutating func closeFinished() -> [String] {
        let current = current?.id
        let gone = tabs.filter { !$0.isRunning }.map(\.id)
        tabs.removeAll { !$0.isRunning }
        active = current.flatMap { id in tabs.firstIndex { $0.id == id } } ?? min(active, max(tabs.count - 1, 0))
        settle()
        return gone
    }

    /// Closes every tab, running ones too; returns their panes.
    @discardableResult
    public mutating func closeAll() -> [String] {
        let gone = tabs.map(\.id)
        tabs = []
        settle()
        return gone
    }

    /// An empty card has no focus and is not zoomed; the index stays inside the tabs.
    private mutating func settle() {
        active = max(0, min(active, tabs.count - 1))
        if tabs.isEmpty {
            focused = false
            zoomed = false
        }
    }
}

/// The Run a task palette's order and words.
public enum TaskPalette {
    /// Pinned tasks (the config's), then what the worktree defines by source as discovery found them, then the
    /// built-in commands.
    /// With `recents` (task names, the latest first), those that ran before go first, in that order.
    public static func ordered(_ tasks: [TaskSpec], recents: [String] = []) -> [TaskSpec] {
        let base = tasks.filter { !$0.builtIn && $0.source == .config }
            + tasks.filter { !$0.builtIn && $0.source != .config } + tasks.filter(\.builtIn)
        let recent = recents.compactMap { name in base.first { $0.name == name } }
        guard !recent.isEmpty else { return base }
        return recent + base.filter { task in !recent.contains { $0.name == task.name } }
    }

    public static let recentHeading = "Recent"

    public static let pinnedHeading = "Pinned"
    public static let builtInHeading = "Built in"

    /// `Found in this worktree · mise`.
    public static func foundHeading(source: TaskSource) -> String { "Found in this worktree · \(source.rawValue)" }

    private static func heading(of task: TaskSpec, recents: [String] = []) -> String {
        if recents.contains(task.name) { return recentHeading }
        if task.builtIn { return builtInHeading }
        return task.source == .config ? pinnedHeading : foundHeading(source: task.source)
    }

    /// The heading that goes above `task`, given the one before it: nil when it continues a section.
    public static func heading(for task: TaskSpec, after previous: TaskSpec?, recents: [String] = []) -> String? {
        let heading = heading(of: task, recents: recents)
        return previous.map { Self.heading(of: $0, recents: recents) } == heading ? nil : heading
    }

    /// What the card under the search field says about where a run goes: the agent's working folder, and where.
    public static func place(directory: String, location: Location) -> (folder: String, where: String) {
        (
            directory.hasPrefix(Paths.home + "/") ? "~" + directory.dropFirst(Paths.home.count) : directory,
            location.hostName ?? "this Mac"
        )
    }

    /// The last `lines` non-empty lines of a run's output, for the picker's detail pane: trailing blank lines and
    /// escape sequences' leftovers dropped, each line cut to `width` characters.
    public static func tail(of output: String, lines: Int = 8, width: Int = 96) -> [String] {
        var rows = output.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        while rows.last?.isEmpty == true {
            rows.removeLast()
        }
        return rows.suffix(lines).map { $0.count > width ? String($0.prefix(width - 1)) + "…" : $0 }
    }

    /// A task's key in the history: where it ran, its source and name.
    public static func historyKey(directory: String, source: TaskSource, name: String) -> String {
        "\(directory)|\(source.rawValue)|\(name)"
    }

    /// What Send to agent types: the run, its outcome and what it printed. The output is a program's text, so it goes
    /// in as external text, fenced, and the command is a name from the repo.
    public static func report(_ run: TaskRun, output: String) -> Prompt {
        let outcome: String = if run.isRunning { "still running" } else if let exit = run.exit {
            exit == 0 ? "passed" : "failed with exit \(exit)"
        } else { "stopped" }
        let printed = ExternalText(
            output.trimmingCharacters(in: .whitespacesAndNewlines), source: .ciLog, author: .unknown
        )
        return Prompt("Output of \(name: run.command) in \(name: run.worktree) (\(owner: outcome)):\n\(printed)")
    }
}
