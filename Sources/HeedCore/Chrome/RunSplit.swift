import Foundation

/// The Run split button of the title bar's slot (`ToolbarSlot`), `[▶ Run | ⌄]`: what it shows and what each half does,
/// as
/// one function of the run's state. Pure: the view draws the face and runs the commands.
///
/// At rest it is a raised shell, static, clearly a button; the glyph moves only on hover and while a run is going. The
/// left half runs the task that ran last (`task.rerun`; the palette when none has run); the right half opens the
/// palette (`task.run`, the same as `!`). While a run is going the whole control is one sunken capsule with the
/// animated play glyph and the elapsed time; a click brings the Runs card up, and on hover the glyph is a stop.
public enum RunSplit {
    public enum Shell: Equatable, Sendable {
        /// A button: raised and bordered.
        case raised
        /// State, not an action: sunken.
        case sunken
    }

    public enum Glyph: Equatable, Sendable {
        case play
        /// The play glyph, sweeping: a run is going.
        case playBusy
        case stop
        case tick
        case cross
        /// Ended without an exit code.
        case stopped
    }

    public struct Face: Equatable, Sendable {
        public var shell: Shell
        public var glyph: Glyph
        /// The glyph's colour is a verdict's (green, red) rather than the quiet default.
        public var verdict: Bool
        /// The words after the glyph: `Run`, `Run again`; nil when only a time is shown.
        public var word: String?
        /// The time after the glyph: a running run's elapsed, the last run's duration; nil at first use.
        public var time: String?
        /// What the left half (the whole control while running) does.
        public var command: String
        /// The ⌄ half's command, nil while a run is going (the control is one capsule then).
        public var menuCommand: String?
        public var enabled: Bool
        /// The tooltip's sentence, without the key.
        public var title: String
    }

    /// The face for `state`. `duration` is how long the last run took (`RunControl.clock`), for the verdict states;
    /// `hovering` is the pointer over the left half.
    public static func face(_ state: RunControl.State, duration: String?, hovering: Bool) -> Face {
        switch state {
        case .none:
            Face(
                shell: .raised, glyph: .play, verdict: false, word: "Run", time: nil, command: "task.run",
                menuCommand: "task.run", enabled: false, title: "No tasks in this worktree"
            )
        case .held:
            Face(
                shell: .raised, glyph: .play, verdict: false, word: "Run", time: nil, command: "task.run",
                menuCommand: "task.run", enabled: false, title: "Tasks are held back for this session"
            )
        case .idle:
            Face(
                shell: .raised, glyph: .play, verdict: false, word: "Run", time: nil, command: "task.rerun",
                menuCommand: "task.run", enabled: true, title: "Run a task"
            )
        case let .running(task, elapsed):
            Face(
                shell: .sunken, glyph: hovering ? .stop : .playBusy, verdict: false, word: nil, time: elapsed,
                command: hovering ? "task.stop" : "task.show", menuCommand: nil, enabled: true,
                title: hovering ? "Stop \(task)" : "\(task) is running: show the Runs card"
            )
        case let .passed(task, _):
            verdict(task, glyph: .tick, duration: duration, hovering: hovering, failed: false)
        case let .failed(task, _):
            verdict(task, glyph: .cross, duration: duration, hovering: hovering, failed: true)
        case let .stopped(task, _):
            verdict(task, glyph: .stopped, duration: duration, hovering: hovering, failed: false)
        }
    }

    private static func verdict(
        _ task: String, glyph: Glyph, duration: String?, hovering: Bool, failed: Bool
    ) -> Face {
        // After a run the shell stays and holds the verdict and the time; on hover it offers to run again.
        Face(
            shell: .raised, glyph: hovering ? .play : glyph, verdict: true,
            word: hovering ? "Run again" : nil, time: hovering ? nil : duration, command: "task.rerun",
            menuCommand: "task.run", enabled: true,
            title: "Run \(task) again" + (failed ? " (it failed)" : "")
        )
    }

    /// Zen's one quiet row has no room for a capsule's words, but the control must read: `Run` when there is no run to
    /// speak of, else the task's name (cut to `limit` characters), as the title bar's slot says it.
    public static func zenLabel(_ state: RunControl.State, limit: Int = 16) -> String {
        let task: String? = switch state {
        case let .running(task, _), let .passed(task, _), let .failed(task, _), let .stopped(task, _): task
        case .none, .idle, .held: nil
        }
        guard let task, !task.isEmpty else { return "Run" }
        return task.count > limit ? String(task.prefix(limit - 1)) + "…" : task
    }

    /// Whether the face can be pressed in Zen: with no task yet the control still opens the picker (which says so);
    /// only a held session (external contributor) is off.
    public static func zenEnabled(_ state: RunControl.State) -> Bool {
        if case .held = state { return false }
        return true
    }

    /// How long the last run took, for the verdict states.
    public static func lastDuration(of runs: [TaskRun]) -> String? {
        RunControl.last(of: runs).flatMap { run in
            run.finished.map { RunControl.clock($0.timeIntervalSince(run.started)) }
        }
    }
}

/// The diff well: a git-diff glyph, a proportion bar, `+12.4k −980` in tabular numerals and a file glyph with a count,
/// with no words. With nothing changed the well and its colours are gone.
public struct DiffWell: Equatable, Sendable {
    public var files: Int
    public var added: Int
    public var removed: Int

    public init(files: Int, added: Int, removed: Int) {
        self.files = files
        self.added = added
        self.removed = removed
    }

    public init(_ diff: StatusElements.Diff) { self.init(files: diff.files, added: diff.added, removed: diff.removed) }

    /// Nothing differs: no well.
    public var isZero: Bool { files == 0 && added == 0 && removed == 0 }

    public var addedText: String { "+" + Self.compact(added) }
    public var removedText: String { "−" + Self.compact(removed) }
    public var filesText: String { Self.compact(files) }

    /// The additions' share of the changed lines, for the bar: 0 to 1. Half and half when no line changed (only
    /// files did).
    public var addedShare: Double {
        let total = added + removed
        return total == 0 ? 0.5 : Double(added) / Double(total)
    }

    /// For a tooltip and VoiceOver, where the well has no words.
    public var spoken: String {
        "\(files) file\(files == 1 ? "" : "s") changed, \(added) added, \(removed) removed against the base"
    }

    /// `980`, `1.2k`, `12.4k`, `124k`, `1.2M`: three significant digits at most, one decimal under 100k.
    public static func compact(_ number: Int) -> String {
        let value = Double(max(number, 0))
        if value < 1000 { return String(Int(value)) }
        if value < 100_000 {
            let thousands = (value / 100).rounded() / 10
            if thousands < 100 { return String(format: "%.1fk", thousands) }
        }
        if value < 999_500 { return String(format: "%.0fk", (value / 1000).rounded()) }
        let millions = (value / 100_000).rounded() / 10
        return String(format: "%.1fM", millions)
    }
}

/// A task's past runs, for the picker's detail pane: how long each took and how it ended, newest first, bounded.
public struct TaskHistory: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public var duration: TimeInterval
        /// nil: stopped.
        public var exit: Int?
        public var at: Date
        public init(duration: TimeInterval, exit: Int?, at: Date) { (self.duration, self.exit, self.at) = (
            duration,
            exit,
            at
        ) }
    }

    public static let capacity = 8
    public private(set) var entries: [Entry] = []

    public init() {}

    public mutating func record(_ entry: Entry) {
        entries.insert(entry, at: 0)
        if entries.count > Self.capacity { entries.removeLast(entries.count - Self.capacity) }
    }

    /// The typical time of the passes, to say what a run is against: the median of the passed runs.
    public var typical: TimeInterval? {
        let passed = entries.filter { $0.exit == 0 }.map(\.duration).sorted()
        guard !passed.isEmpty else { return nil }
        return passed[passed.count / 2]
    }

    /// Each entry's bar height, 0 to 1, against the longest.
    public var heights: [Double] {
        let longest = entries.map(\.duration).max() ?? 0
        return entries.map { longest > 0 ? $0.duration / longest : 0 }
    }
}
