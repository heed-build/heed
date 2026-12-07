import Foundation

/// A part's worker at a glance, for the popover a Working-on row and a lane block open: what the agent is doing now,
/// the lines it left (the tool calls and file changes heed already records), the files it touched, why it waits or
/// looks stuck, who it is, how long it has run, its PR, and whether a session tab can be opened on it. Pure: built from
/// values the app holds, so every state has a test and a fixture.
public struct WorkerGlance: Hashable, Sendable, Identifiable {
    /// One recent line of the worker's activity.
    public struct Line: Hashable, Sendable, Identifiable {
        public var at: Date
        public var text: String
        public var error: Bool
        public var id: String { "\(at.timeIntervalSince1970)-\(text)" }
    }

    /// The most lines kept.
    public static let recentLimit = 6

    public var id: String
    public var number: String
    public var title: String
    public var agent: String?
    public var state: SwarmTaskStatus.State
    /// The newest tool call while the worker runs: `Edit(src/Validation/Anchors.cs)`; nil when none is running or none
    /// was recorded.
    public var doing: String?
    /// Newest first.
    public var recent: [Line]
    /// The files its worktree changed, and the line that counts them.
    public var files: [String]
    public var changes: String?
    /// Why it is stuck or waiting, in heed's words.
    public var reason: String?
    public var stuck: Bool
    /// How long this worker has run; nil when none has started.
    public var elapsed: TimeInterval?
    /// Minutes, as the plan estimated.
    public var estimate: Int?
    public var pull: GoalRailModel.Pull?
    /// A live worker has a tab to open.
    public var canOpen: Bool

    public init(
        part: GoalRailModel.Part, activity: [SwarmActivityLine], worker: SwarmWorker?, live: Bool, stuck: String?,
        pull: GoalRailModel.Pull?, now: Date
    ) {
        id = part.id
        number = part.number
        title = part.title
        agent = part.agent
        state = part.state
        word = PartWords.state(part)
        estimate = part.estimate
        self.pull = pull
        canOpen = live
        let mine = worker.map { worker in activity.filter { $0.at >= worker.startedAt } } ?? activity
        let sorted = mine.sorted { $0.at > $1.at }
        // The files have their own part of the card: the lines are what the agent did.
        recent = sorted.filter { if case .tool = $0.kind { true } else { false } }.prefix(Self.recentLimit)
            .map { Line(at: $0.at, text: $0.text, error: $0.isError) }
        if live, let call = sorted.first(where: { if case .tool = $0.kind { true } else { false } }) {
            doing = call.text
        }
        if let change = sorted.compactMap({ line -> FileActivity? in
            if case let .files(change) = line.kind { change } else { nil }
        }).first {
            files = change.files
            changes = change.line
        } else {
            files = []
        }
        self.stuck = stuck != nil
        reason = stuck ?? PartWords.waits(part)
        if let worker {
            elapsed = max((worker.endedAt ?? now).timeIntervalSince(worker.startedAt), 0)
        }
    }

    /// `1 h 12`, `8 m`, or `waiting` before it starts.
    public var elapsedText: String { elapsed.map { SplitSchedule.text($0 / 3600) } ?? "not started" }

    /// `started`, `waiting`, `stuck`: the state in a word, with the stuck signal outranking what the schedule says.
    public var stateWord: String { stuck ? "looks stuck" : word }

    private var word: String
}
