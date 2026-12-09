import Foundation

/// The Run control in the window's foot: what a session's worktree last ran, as one state. Pure: the app passes the
/// session's Runs card and whether discovery found tasks, and draws what comes back.
public enum RunControl {
    public enum State: Hashable, Sendable {
        /// The worktree offers no task, and nothing ran.
        case none
        /// Tasks exist; none has run.
        case idle
        case running(task: String, elapsed: String)
        case passed(task: String, age: String)
        case failed(task: String, age: String)
        /// Ended without an exit code (Stop).
        case stopped(task: String, age: String)
        /// The session started from an external contributor's work: tasks are off (`TaskGate`).
        case held

        /// The task the second click runs again; nil while there is none to run again or it is running.
        public var rerunnable: String? {
            switch self {
            case let .passed(task, _), let .failed(task, _), let .stopped(task, _): task
            case .none, .idle, .running, .held: nil
            }
        }
    }

    /// What a click on the result part (`test ✓ 2m`) runs: a passed or stopped run again in the card; a failure opens
    /// the card at it (the card's `r` runs it again); a run in progress brings the card into view.
    public static func resultCommand(_ state: State) -> String? {
        switch state {
        case .passed, .stopped: "task.rerun"
        case .failed, .running: "task.show"
        case .none, .idle, .held: nil
        }
    }

    /// The control's state: a run in progress first (the latest to start), else the latest to finish or start; a
    /// failure stays until a later run replaces it.
    public static func state(of runs: [TaskRun], hasTasks: Bool, now: Date) -> State {
        if let running = runs.filter(\.isRunning).max(by: { $0.started < $1.started }) {
            return .running(task: running.name, elapsed: clock(running.elapsed(at: now)))
        }
        guard let last = last(of: runs) else { return hasTasks ? .idle : .none }
        let age = age(now.timeIntervalSince(last.finished ?? last.started))
        guard let exit = last.exit else { return .stopped(task: last.name, age: age) }
        return exit == 0 ? .passed(task: last.name, age: age) : .failed(task: last.name, age: age)
    }

    /// The run the control speaks of: the one that ended last, else started last.
    public static func last(of runs: [TaskRun]) -> TaskRun? {
        runs.max { ($0.finished ?? $0.started) < ($1.finished ?? $1.started) }
    }

    /// `now`, `2m`, `3h`, `4d`: how long ago, in the control's two or three characters.
    public static func age(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds), 0)
        if total < 60 { return "now" }
        if total < 3600 { return "\(total / 60)m" }
        if total < 86400 { return "\(total / 3600)h" }
        return "\(total / 86400)d"
    }

    /// `0:42`, `12:05`, `1:02:03`: a run's elapsed time.
    public static func clock(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds), 0)
        let (hours, minutes, secs) = (total / 3600, total % 3600 / 60, total % 60)
        return hours > 0
            ? "\(hours):\(String(format: "%02d", minutes)):\(String(format: "%02d", secs))"
            : "\(minutes):\(String(format: "%02d", secs))"
    }

    /// A task's last run as one palette row's trailing mark: `✓`, `✕`, `■` (stopped), `…` (running), `○` (never run),
    /// with its age (empty while running or never run).
    public static func badge(of run: TaskRun?, now: Date) -> (glyph: String, age: String) {
        guard let run else { return ("○", "") }
        guard let finished = run.finished else { return ("…", "") }
        let age = age(now.timeIntervalSince(finished))
        guard let exit = run.exit else { return ("■", age) }
        return (exit == 0 ? "✓" : "✕", age)
    }
}

public extension RunControl {
    /// How much of the control fits in the footer's free middle.
    enum Fit: Int, Comparable, Sendable {
        /// Nothing: the footer is too tight for it; the `!` key still works.
        case hidden
        /// The play glyph and the result glyph.
        case glyphs
        /// Plus the age (or elapsed time).
        case withAge
        /// Plus the task's name.
        case withTask
        /// Plus the key hint: everything.
        case full

        public static func < (lhs: Fit, rhs: Fit) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Widths of the control's parts in points, measured by the view in its mono font.
    struct Widths: Hashable, Sendable {
        public var glyphs: Double
        public var age: Double
        public var task: Double
        public var key: Double
        public init(glyphs: Double, age: Double, task: Double, key: Double) {
            (self.glyphs, self.age, self.task, self.key) = (glyphs, age, task, key)
        }
    }

    /// The most the control shows in `free` points: parts go in the order key, task name, age, never clipped, and the
    /// control never spends the space the branch or path text needs. `free` is the width between the footer's left and
    /// right content, centred, so the control may use `free` and no more.
    static func fit(free: Double, widths: Widths) -> Fit {
        var needed = widths.glyphs + widths.age + widths.task + widths.key
        if free >= needed { return .full }
        needed -= widths.key
        if free >= needed { return .withTask }
        needed -= widths.task
        if free >= needed { return .withAge }
        needed -= widths.age
        return free >= needed ? .glyphs : .hidden
    }

    /// The free width for a control centred in a bar `total` wide when the left content takes `left` and the right
    /// content `right`: the centre is symmetric, so the side that reaches further in decides.
    static func centredFree(total: Double, left: Double, right: Double, gap: Double = 12) -> Double {
        max(0, min(total / 2 - left, total / 2 - right) * 2 - gap * 2)
    }
}
