import Foundation

// The narrow drawer's card (design round 5, option D, `narrow-zen`): the one thing to do now on the session in view,
// chosen by priority, with the action that fits it. The drawer never scrolls, so what it shows is a queue of items
// stepped one at a time. All of it is pure: the view only draws what this decides.

/// What kind of thing the card is about, most urgent first (the raw value is the priority).
public enum NextUpKind: Int, Comparable, CaseIterable, Sendable {
    case ask, failing, changes, looseEnd, ready, idle

    public static func < (lhs: NextUpKind, rhs: NextUpKind) -> Bool { lhs.rawValue < rhs.rawValue }

    /// The small caps line over the title.
    public var kicker: String {
        switch self {
        case .ask: "NEEDS YOU"
        case .failing: "FAILING"
        case .changes: "CHANGES REQUESTED"
        case .looseEnd: "LOOSE END"
        case .ready: "READY"
        case .idle: "ALL CLEAR"
        }
    }

    public var glyph: String {
        switch self {
        case .ask: "questionmark.circle"
        case .failing: "xmark.circle"
        case .changes: "exclamationmark.circle"
        case .looseEnd: "flag"
        case .ready: "checkmark.circle"
        case .idle: "moon.zzz"
        }
    }

    /// The colour of the well and the glyph: purple asks, red fails, amber needs you, green is ready.
    public var tone: RailTone {
        switch self {
        case .ask: .ask
        case .failing: .fail
        case .changes, .looseEnd: .attention
        case .ready: .ok
        case .idle: .plain
        }
    }
}

/// What the review of a PR says, as the card words it.
public enum NextUpReview: Equatable, Sendable {
    case none, required, approved, changes

    public var words: String {
        switch self {
        case .none: "no review"
        case .required: "review required"
        case .approved: "approved"
        case .changes: "changes requested"
        }
    }
}

public struct NextUpAsk: Equatable, Sendable {
    public var sessionID: String
    /// The id the keys name (`session.go`), two letters.
    public var key: String?
    public var title: String
    /// What it asks, in the row's words: `asked a question`, `wants to run dotnet publish`.
    public var reason: String
    public var isCurrent: Bool

    public init(sessionID: String, key: String?, title: String, reason: String, isCurrent: Bool) {
        self.sessionID = sessionID
        self.key = key
        self.title = title
        self.reason = reason
        self.isCurrent = isCurrent
    }
}

public struct NextUpPull: Equatable, Sendable {
    public var ref: PullRef
    public var title: String
    public var state: RailPRState
    public var passed: Int
    public var total: Int
    /// The first failing check's name (`build`), when there is one.
    public var failedCheck: String?
    public var review: NextUpReview
    /// The agent is working on the session while this PR is open.
    public var working: Bool

    public init(
        ref: PullRef, title: String, state: RailPRState, passed: Int, total: Int, failedCheck: String? = nil,
        review: NextUpReview = .none, working: Bool = false
    ) {
        self.ref = ref
        self.title = title
        self.state = state
        self.passed = passed
        self.total = total
        self.failedCheck = failedCheck
        self.review = review
        self.working = working
    }
}

public struct NextUpLooseEnd: Equatable, Sendable {
    public var id: String
    public var text: String
    /// `follow-up`, `red CI`: what kind of loose end it is.
    public var kind: String

    public init(id: String, text: String, kind: String) {
        self.id = id
        self.text = text
        self.kind = kind
    }
}

public struct NextUpInput: Equatable, Sendable {
    /// The sessions that ask you, the one in view first.
    public var asks: [NextUpAsk]
    public var pulls: [NextUpPull]
    public var looseEnds: [NextUpLooseEnd]
    public var parked: Bool
    /// A line for the idle card: what the session is doing.
    public var summary: String?
    /// GitHub could not be read (the reason): what the card says of a PR may be old, and `Read GitHub again` is
    /// offered.
    public var githubOffline: String?

    public init(
        asks: [NextUpAsk] = [], pulls: [NextUpPull] = [], looseEnds: [NextUpLooseEnd] = [], parked: Bool = false,
        summary: String? = nil, githubOffline: String? = nil
    ) {
        self.githubOffline = githubOffline
        self.asks = asks
        self.pulls = pulls
        self.looseEnds = looseEnds
        self.parked = parked
        self.summary = summary
    }
}

/// One button of the card: its words, the command it runs and what it acts on.
public struct NextUpAction: Equatable, Identifiable, Sendable {
    public var id: String { label }
    public var label: String
    public var glyph: String
    public var command: String
    public var arguments: [String] = []
    public var target: CommandTarget?
    /// Why it cannot run now.
    public var locked: String?
}

public struct NextUpItem: Equatable, Identifiable, Sendable {
    public var id: String
    public var kind: NextUpKind
    public var title: String
    /// The line under the title, most important part first; the view fits as many as the width allows.
    public var detail: [String]
    public var primary: NextUpAction
    /// The one or two actions beside the primary; below 480 pt they sit in `⋯`.
    public var secondary: [NextUpAction]
    /// What `⋯` holds always (the rest is added when the width pushes a secondary in).
    public var more: [NextUpAction]
}

/// What the card draws at a width: the primary, the secondaries that fit and the menu.
public struct NextUpButtons: Equatable, Sendable {
    public var primary: NextUpAction
    public var secondary: [NextUpAction]
    public var more: [NextUpAction]
}

public enum NextUp {
    /// The card's own height, in points.
    public static let cardHeight = 124.0

    // MARK: The queue

    /// Everything that needs you on the session, in the order the card shows it: asks, failing PRs, PRs with changes
    /// requested, loose ends, PRs that are ready; and, when there is nothing, one idle item.
    public static func queue(_ input: NextUpInput) -> [NextUpItem] {
        let ends = input.looseEnds.count
        let hasPull = !input.pulls.isEmpty
        var items: [NextUpItem] = []
        func tackle() -> NextUpAction {
            NextUpAction(
                label: "Tackle", glyph: "arrow.uturn.backward", command: "helpers.loose",
                locked: ends == 0 ? "Nothing is left on this session" : nil
            )
        }
        func common(_ pull: NextUpPull?, exclude: Set<String>) -> [NextUpAction] {
            var out: [NextUpAction] = [
                NextUpAction(label: "Diff", glyph: "plusminus", command: "overlay.diff"),
                NextUpAction(label: "Second opinion", glyph: "bubbles.and.sparkles", command: "panel.ask"),
                NextUpAction(
                    label: input.parked ? "Unpark" : "Park", glyph: "pause", command: "session.park"
                ),
            ]
            if ends > 0 { out.append(tackle()) }
            if input.githubOffline != nil {
                out.append(NextUpAction(label: "Read GitHub again", glyph: "arrow.clockwise", command: "refresh.pulls"))
            }
            if let pull = pull ?? input.pulls.first {
                out.append(NextUpAction(
                    label: "Open on GitHub", glyph: "arrow.up.right.square", command: "open.browser",
                    target: .pull(pull.ref)
                ))
            }
            return out.filter { !exclude.contains($0.label) }
        }
        let tackles: [NextUpAction] = ends > 0 ? [tackle()] : []

        for ask in input.asks {
            let primary = ask.isCurrent
                ? NextUpAction(label: "Answer", glyph: "text.bubble", command: "mode.insert")
                : NextUpAction(
                    label: "Answer", glyph: "text.bubble", command: "session.go", arguments: ask.key.map { [$0] } ?? []
                )
            var detail = [ask.reason]
            if let key = ask.key { detail.append("session \(key)") }
            items.append(NextUpItem(
                id: "ask-\(ask.sessionID)", kind: .ask, title: ask.title, detail: detail, primary: primary,
                secondary: tackles, more: common(nil, exclude: ["Tackle"])
            ))
        }
        func green(_ pull: NextUpPull) -> NextUpAction {
            NextUpAction(
                label: "Make it green", glyph: "checkmark.seal", command: "pilot.green.now", target: .pull(pull.ref)
            )
        }
        for pull in input.pulls where pull.state == .failing {
            var detail = ["\(pull.failedCheck ?? "checks") failing", "\(pull.passed)/\(pull.total) passed"]
            detail.append(pull.review.words)
            if pull.working { detail.append("claude working") }
            if let reason = input.githubOffline { detail.insert("GitHub \(reason)", at: 1) }
            items.append(NextUpItem(
                id: "pull-\(pull.ref.description)", kind: .failing, title: "#\(pull.ref.number) \(pull.title)",
                detail: detail, primary: green(pull), secondary: tackles, more: common(pull, exclude: ["Tackle"])
            ))
        }
        for pull in input.pulls where pull.state == .changes {
            var detail = ["changes requested", "\(pull.passed)/\(pull.total) passed"]
            if pull.working { detail.append("claude working") }
            if let reason = input.githubOffline { detail.insert("GitHub \(reason)", at: 1) }
            items.append(NextUpItem(
                id: "pull-\(pull.ref.description)", kind: .changes, title: "#\(pull.ref.number) \(pull.title)",
                detail: detail, primary: green(pull), secondary: tackles, more: common(pull, exclude: ["Tackle"])
            ))
        }
        for (index, end) in input.looseEnds.enumerated() {
            items.append(NextUpItem(
                id: "loose-\(end.id)", kind: .looseEnd, title: end.text,
                detail: ["loose end \(index + 1) of \(ends)", end.kind],
                primary: tackle(), secondary: [],
                more: common(nil, exclude: ["Tackle"])
            ))
        }
        for pull in input.pulls where pull.state == .green {
            var detail = ["all \(pull.total) passed", pull.review.words]
            if let reason = input.githubOffline { detail.insert("GitHub \(reason)", at: 1) }
            items.append(NextUpItem(
                id: "pull-\(pull.ref.description)", kind: .ready, title: "#\(pull.ref.number) \(pull.title)",
                detail: detail,
                primary: NextUpAction(
                    label: "Merge", glyph: "arrow.triangle.merge", command: "pilot.merge", target: .pull(pull.ref)
                ),
                secondary: [], more: common(pull, exclude: [])
            ))
        }
        if items.isEmpty {
            let running = input.pulls.first { $0.state == .running }
            var detail: [String] = []
            if let reason = input.githubOffline { detail.append("GitHub \(reason)") }
            if let running { detail.append("#\(running.ref.number) checks running") }
            if let summary = input.summary { detail.append(summary) }
            if input.parked { detail.append("parked") }
            items.append(NextUpItem(
                id: "idle", kind: .idle, title: "Nothing needs you here", detail: detail,
                primary: NextUpAction(
                    label: input.parked ? "Unpark" : "Park", glyph: "pause", command: "session.park"
                ),
                secondary: [], more: common(running, exclude: ["Park", "Unpark"]).filter { $0.label != "Tackle" }
            ))
        }
        return items
    }

    // MARK: Stepping

    /// The item shown: the one `selected` names while the queue still has it, the first otherwise.
    public static func current(_ queue: [NextUpItem], selected: String?) -> NextUpItem? {
        queue.first { $0.id == selected } ?? queue.first
    }

    /// The id `steps` along from the current item, wrapping; nil for an empty queue.
    public static func step(_ queue: [NextUpItem], from selected: String?, by steps: Int) -> String? {
        guard !queue.isEmpty else { return nil }
        let at = queue.firstIndex { $0.id == selected } ?? 0
        return queue[((at + steps) % queue.count + queue.count) % queue.count].id
    }

    /// `2 of 5`; nil when there is nothing to step through.
    public static func position(_ queue: [NextUpItem], selected: String?) -> String? {
        guard queue.count > 1 else { return nil }
        let at = queue.firstIndex { $0.id == selected } ?? 0
        return "\(at + 1) of \(queue.count)"
    }

    // MARK: Fitting

    /// The detail line at `width`: its most important parts, as many as the window has room for.
    public static func detailLine(_ item: NextUpItem, width: Double) -> String {
        let room = width >= 640 ? 4 : width >= 480 ? 3 : 2
        return item.detail.prefix(room).joined(separator: " · ")
    }

    /// Buttons at `width`: from 480 the secondaries sit beside the primary; below it only the primary does and they
    /// go into the menu, so the row never wraps or scrolls.
    public static func buttons(_ item: NextUpItem, width: Double) -> NextUpButtons {
        let beside = width >= 480
        let secondary = beside ? Array(item.secondary.prefix(2)) : []
        let folded = beside ? [] : item.secondary
        var more = folded + item.more.filter { action in !secondary.contains { $0.label == action.label } }
        var seen = Set<String>()
        more = more.filter { $0.label != item.primary.label && seen.insert($0.label).inserted }
        return NextUpButtons(primary: item.primary, secondary: secondary, more: more)
    }
}
