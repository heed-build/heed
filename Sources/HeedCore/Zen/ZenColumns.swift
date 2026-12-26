import Foundation

// Zen, the flat page: the same three columns and a status line, always on screen, on one flat field (pure black in
// dark, pure white in light). Everything here is the pure part (what is shown, what is capped, which rail gives way);
// `HeedApp/Views/ZenColumnsViews.swift` draws it. Design: design-r2/narrow-zen, round 4, variant Z-B "slim columns".

/// The one flat colour of Zen's window and of the terminal inside it: no glass, no island, no shadow.
public enum ZenField {
    public static let dark = "000000"
    public static let light = "ffffff"

    public static func hex(dark isDark: Bool) -> String { isDark ? dark : light }
}

/// The tint under the current session and the hairline between the columns, as shares of the text colour.
public enum ZenInk {
    public static func currentTint(dark: Bool) -> Double { dark ? 0.08 : 0.06 }
    public static let hairline = 0.10
    /// The wash under the pointer on a clickable line: sunken, a share of the text colour.
    public static func hoverWash(dark: Bool) -> Double { dark ? 0.10 : 0.07 }
}

/// Which columns the window's width leaves, and how wide they are.
public struct ZenColumns: Equatable, Sendable {
    /// Width of the sessions rail; 0 when the sessions are one row at the top (`sessionsRow`).
    public var sessionsRail: Double
    /// Width of the context rail; 0 when its facts are chips in the status line (`chips`).
    public var contextRail: Double
    public var sessionsRow: Bool
    public var chips: Bool

    public static let rail = 140.0
    public static let narrowSessionsRail = 120.0
    /// From this width both rails are drawn.
    public static let bothRails = 900.0
    /// From this width the sessions stay a column; under it they are one row.
    public static let sessionsColumn = 800.0

    /// No rails and no chips: a view that is not the sessions' has only the status line's own items.
    public static let bare = ZenColumns(sessionsRail: 0, contextRail: 0, sessionsRow: false, chips: false)

    public static func at(width: Double) -> ZenColumns {
        if width >= bothRails { return ZenColumns(
            sessionsRail: rail,
            contextRail: rail,
            sessionsRow: false,
            chips: false
        ) }
        if width >= sessionsColumn {
            return ZenColumns(sessionsRail: narrowSessionsRail, contextRail: 0, sessionsRow: false, chips: true)
        }
        return ZenColumns(sessionsRail: 0, contextRail: 0, sessionsRow: true, chips: true)
    }

    /// What is left for the terminal.
    public func terminalWidth(window: Double) -> Double { max(0, window - sessionsRail - contextRail) }

    /// Rows and lines are 22 points tall.
    public static let lineHeight = 22.0
}

// MARK: The sessions rail

/// One line of the sessions rail: a state glyph and a short title.
public struct ZenSessionLine: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var state: AgentState
    public var current: Bool
    public var needsYou: Bool

    public init(id: String, title: String, state: AgentState, current: Bool) {
        self.id = id
        self.title = title
        self.state = state
        self.current = current
        needsYou = state.needsYou
    }

    /// For VoiceOver: the whole sentence the glyph and the colour stand for.
    public var spoken: String {
        let what = switch state {
        case .asking: "asks you a question"
        case .blocked: "is blocked and needs your approval"
        case .working: "is working"
        case .idle: "is idle"
        case .done: "is done"
        case .limited: "is rate limited"
        case .exited: "has ended, its shell is still open"
        }
        return "\(title), \(what)\(current ? ", the session in view" : "")"
    }
}

public struct ZenSessionRail: Equatable, Sendable {
    public var lines: [ZenSessionLine]
    /// Sessions that do not fit: shown as `+N`.
    public var more: Int
    /// Some of those need you: the `+N` takes the ask colour.
    public var moreNeedYou: Bool

    public static let maxLines = 8

    /// The sidebar's order, the first `cap` of it. A current session beyond the cap takes the last line, so the one in
    /// view is never the one that is hidden. Never scrolls.
    public static func make(
        _ sessions: [ZenSessionLine], cap: Int = maxLines
    ) -> ZenSessionRail {
        guard sessions.count > cap else { return ZenSessionRail(lines: sessions, more: 0, moreNeedYou: false) }
        var shown = Array(sessions.prefix(cap))
        if !shown.contains(where: \.current), let current = sessions.first(where: \.current), cap > 0 {
            shown[cap - 1] = current
        }
        let hidden = sessions.filter { line in !shown.contains { $0.id == line.id } }
        return ZenSessionRail(lines: shown, more: hidden.count, moreNeedYou: hidden.contains { $0.needsYou })
    }

    /// Under 800 points: the current session and where it is, `2 of 12`.
    public static func row(_ sessions: [ZenSessionLine]) -> (line: ZenSessionLine, position: String)? {
        guard let index = sessions.firstIndex(where: \.current) ?? sessions.indices.first else { return nil }
        return (sessions[index], "\(index + 1) of \(sessions.count)")
    }
}

// MARK: The context rail

/// A PR line: `#44 ✗ 3/5`.
public struct ZenPullLine: Equatable, Sendable, Identifiable {
    public enum Mark: String, Sendable {
        case failing, changes, running, waiting, ready

        /// Worst first: a failing check, then changes asked for, then what runs, waits, and last what is ready.
        var rank: Int {
            switch self {
            case .failing: 0
            case .changes: 1
            case .running: 2
            case .waiting: 3
            case .ready: 4
            }
        }

        public var glyph: String {
            switch self {
            case .failing: "✗"
            case .changes: "◍"
            case .running: "◷"
            case .waiting: "○"
            case .ready: "✓"
            }
        }

        public var word: String {
            switch self {
            case .failing: "has a failing check"
            case .changes: "has changes requested"
            case .running: "has checks running"
            case .waiting: "is waiting for review"
            case .ready: "is ready to merge"
            }
        }
    }

    public var number: Int
    public var mark: Mark
    /// `3/5`, or a draft's word when no check ran.
    public var note: String
    /// The PR it is, for the click that opens it (nil in a line made from numbers alone).
    public var ref: PullRef?
    public var id: Int { number }

    public init(
        number: Int, mark: Mark, passed: Int, failed: Int, pending: Int, isDraft: Bool = false, ref: PullRef? = nil
    ) {
        self.number = number
        self.ref = ref
        self.mark = mark
        let total = passed + failed + pending
        note = total > 0 ? "\(passed)/\(total)" : (isDraft ? "draft" : "")
    }

    public var spoken: String { "Pull request \(number) \(mark.word)" + (note.isEmpty ? "" : ", \(note)") }

    /// A PR's mark from what heed knows of it.
    public static func mark(failed: Int, pending: Int, changesRequested: Bool, ready: Bool) -> Mark {
        if failed > 0 { return .failing }
        if changesRequested { return .changes }
        if pending > 0 { return .running }
        return ready ? .ready : .waiting
    }
}

public struct ZenPulls: Equatable, Sendable {
    public var lines: [ZenPullLine]
    public var more: Int

    public static let maxLines = 3

    /// Worst first (ties keep the order given), at most three, then `+N`.
    public static func make(_ pulls: [ZenPullLine], cap: Int = maxLines) -> ZenPulls {
        let ordered = pulls.enumerated()
            .sorted { ($0.element.mark.rank, $0.offset) < ($1.element.mark.rank, $1.offset) }
            .map(\.element)
        return ZenPulls(lines: Array(ordered.prefix(cap)), more: max(0, ordered.count - cap))
    }
}

/// A short list of lines under a disclosure line: at most `cap` of them, then `+N`. Folded by default.
public struct ZenFolded<Line: Equatable & Sendable & Identifiable>: Equatable, Sendable where Line.ID: Sendable {
    public var lines: [Line]
    /// Every line there is, shown or not.
    public var total: Int
    public var more: Int { max(0, total - lines.count) }
    public var isEmpty: Bool { total == 0 }

    public static var none: ZenFolded { ZenFolded(lines: [], total: 0) }
    public static var maxLines: Int { 5 }

    public static func make(_ all: [Line], cap: Int = 5) -> ZenFolded {
        ZenFolded(lines: Array(all.prefix(cap)), total: all.count)
    }
}

/// The two groups the context rail folds away, and what remembers each open or closed.
public enum ZenGroup: String, Sendable, CaseIterable {
    case closed, issues

    /// The fold's key in the rail's remembered folds: one per session and group.
    public func foldKey(session: String) -> String { "zen:\(rawValue):\(session)" }

    /// `▸ 96 closed` folded, `▾ 96 closed` open; the issues say `▸ 3 issues`.
    public func label(count: Int, open: Bool) -> String {
        let noun = switch self {
        case .closed: "closed"
        case .issues: count == 1 ? "issue" : "issues"
        }
        return "\(open ? "▾" : "▸") \(count) \(noun)"
    }

    public func spoken(count: Int, open: Bool) -> String {
        let what = switch self {
        case .closed: count == 1 ? "1 closed or merged pull request" : "\(count) closed or merged pull requests"
        case .issues: count == 1 ? "1 linked issue" : "\(count) linked issues"
        }
        return "\(what), \(open ? "shown" : "folded")"
    }

    /// Fold keys are remembered across launches; this says which of the rail's keys are Zen's.
    public static func isZenFold(_ key: String) -> Bool { key.hasPrefix("zen:") }
}

/// A merged or closed PR: `#44 ◆ title` (merged) or `#44 × title` (closed).
public struct ZenFinishedLine: Equatable, Sendable, Identifiable {
    public var ref: PullRef
    public var merged: Bool
    public var title: String
    public var id: String { ref.description }
    public var number: Int { ref.number }
    public var glyph: String { merged ? "◆" : "×" }

    public init(ref: PullRef, merged: Bool, title: String) {
        self.ref = ref
        self.merged = merged
        self.title = title
    }

    public var spoken: String { "Pull request \(ref.number) \(merged ? "merged" : "closed"): \(title)" }
}

/// An issue linked to the session: open ones first.
public struct ZenIssueLine: Equatable, Sendable, Identifiable {
    public var ref: IssueRef
    public var closed: Bool
    public var title: String
    public var id: String { ref.description }
    public var number: Int { ref.number }
    public var glyph: String { closed ? "×" : "○" }

    public init(ref: IssueRef, closed: Bool, title: String) {
        self.ref = ref
        self.closed = closed
        self.title = title
    }

    public var spoken: String { "Issue \(ref.number) \(closed ? "closed" : "open")\(title.isEmpty ? "" : ": \(title)")"
    }

    /// Open issues before closed ones; ties keep the order given.
    public static func ordered(_ lines: [ZenIssueLine]) -> [ZenIssueLine] {
        lines.filter { !$0.closed } + lines.filter(\.closed)
    }
}

/// `3/9 Cache the lo…`: where the agent is in its plan.
public struct ZenPlanLine: Equatable, Sendable {
    public enum Tone: String, Sendable {
        /// The agent is on the step: blue.
        case moving
        /// The step waits on you: purple.
        case waiting
        /// Nothing is happening on it: dim.
        case rest
    }

    public var position: Int
    public var total: Int
    public var step: String
    public var tone: Tone

    public init(position: Int, total: Int, step: String, tone: Tone) {
        self.position = position
        self.total = total
        self.step = step
        self.tone = tone
    }

    public var fraction: String { "\(position)/\(total)" }

    public var spoken: String {
        let how = switch tone {
        case .moving: "in progress"
        case .waiting: "waiting for you"
        case .rest: "not moving"
        }
        return "Plan, step \(position) of \(total): \(step), \(how)"
    }

    /// From a plan's numbers: the step the agent is on (one-based), or, when every step is done, the last.
    public static func make(
        steps: [(title: String, state: PlanStepState, needsYou: Bool)], working: Bool
    ) -> ZenPlanLine? {
        guard !steps.isEmpty else { return nil }
        let index = steps.firstIndex { $0.state == .current } ?? steps.firstIndex { $0.state == .next }
            ?? steps.count - 1
        let step = steps[index]
        let finished = steps.allSatisfy { $0.state == .done }
        let tone: Tone = step.needsYou ? .waiting : (working && !finished ? .moving : .rest)
        return ZenPlanLine(position: index + 1, total: steps.count, step: step.title, tone: tone)
    }
}

public enum ZenSummary {
    /// The longest the rail shows; the column is 140 points of 11.5 pt text, three or four lines.
    public static let maxCharacters = 64

    /// The first sentence of the Summary, cut at a word with `…` when it is long. Nil for nothing to say.
    public static func sentence(_ text: String?, limit: Int = maxCharacters) -> String? {
        guard let text else { return nil }
        let flat = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        let trimmed = flat.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        var first = trimmed
        var previous: Character = " "
        var index = trimmed.startIndex
        while index < trimmed.endIndex {
            let character = trimmed[index]
            let next = trimmed.index(after: index)
            if ".!?".contains(character), previous != ".", next == trimmed.endIndex || trimmed[next].isWhitespace {
                first = String(trimmed[trimmed.startIndex ..< next])
                break
            }
            previous = character
            index = next
        }
        guard first.count > limit else { return first }
        let head = String(first.prefix(limit - 1))
        let cut = head.lastIndex(of: " ").map { String(head[head.startIndex ..< $0]) } ?? head
        return cut.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.-")) + "…"
    }
}

/// What the context rail holds for the session in view.
public struct ZenContext: Equatable, Sendable {
    public var summary: String?
    public var pulls: ZenPulls
    public var plan: ZenPlanLine?
    public var looseEnds: Int
    /// Merged and closed PRs, folded under one line.
    public var finished: ZenFolded<ZenFinishedLine>
    /// The issues linked to the session's PRs and branch, folded under one line.
    public var issues: ZenFolded<ZenIssueLine>

    public init(
        summary: String?, pulls: ZenPulls, plan: ZenPlanLine?, looseEnds: Int,
        finished: ZenFolded<ZenFinishedLine> = .none, issues: ZenFolded<ZenIssueLine> = .none
    ) {
        self.summary = ZenSummary.sentence(summary)
        self.pulls = pulls
        self.plan = plan
        self.looseEnds = looseEnds
        self.finished = finished
        self.issues = issues
    }

    public var isEmpty: Bool {
        summary == nil && pulls.lines.isEmpty && plan == nil && looseEnds == 0 && finished.isEmpty && issues.isEmpty
    }
}

// MARK: The status line

/// What the context rail's three facts that matter become when there is no rail: `? 1  ⑂✗  ⚑ 2`.
public struct ZenChip: Equatable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case ask, failingPull, looseEnds }

    public var kind: Kind
    public var text: String
    public var spoken: String
    public var id: Kind { kind }

    /// In order: an ask, a failing PR, loose ends; the ones that are not true are left out.
    public static func make(asks: Int, failingPulls: Int, looseEnds: Int) -> [ZenChip] {
        var out: [ZenChip] = []
        if asks > 0 {
            out.append(ZenChip(
                kind: .ask, text: "? \(asks)", spoken: asks == 1 ? "1 session asks you" : "\(asks) sessions ask you"
            ))
        }
        if failingPulls > 0 {
            out.append(ZenChip(
                kind: .failingPull, text: "⑂✗",
                spoken: failingPulls == 1 ? "A pull request has a failing check" : "\(failingPulls) pull requests have failing checks"
            ))
        }
        if looseEnds > 0 {
            out.append(ZenChip(
                kind: .looseEnds, text: "⚑ \(looseEnds)",
                spoken: looseEnds == 1 ? "1 loose end" : "\(looseEnds) loose ends"
            ))
        }
        return out
    }
}

public struct ZenStatusLine: Equatable, Sendable {
    /// The one item at the right.
    public struct Attention: Equatable, Sendable {
        public enum Kind: String, Sendable { case notice, ask, failingCheck }

        public var kind: Kind
        public var text: String
        public var spoken: String
    }

    /// The mode's name, always: NORMAL as much as INSERT.
    public var mode: String
    public var key: String?
    /// `repo / branch`, dim.
    public var crumb: String?
    public var attention: Attention?
    /// With no context rail: the chips, in the room the attention item has.
    public var chips: [ZenChip]

    /// `notice` is what the status card says for a moment (`quiet: zQ leaves`); it takes the one slot, then the ask,
    /// then a failing check.
    public static func make(
        mode: String, key: String?, repo: String?, branch: String?, asks: Int, failingChecks: Int,
        firstFailing: String?, notice: String?, chips: [ZenChip]
    ) -> ZenStatusLine {
        var attention: Attention?
        if let notice, !notice.isEmpty {
            attention = Attention(kind: .notice, text: notice, spoken: notice)
        } else if asks > 0 {
            attention = Attention(
                kind: .ask, text: asks == 1 ? "? asks" : "? \(asks) ask",
                spoken: asks == 1 ? "A session asks you" : "\(asks) sessions ask you"
            )
        } else if failingChecks > 0 {
            let one = firstFailing.map { String($0.prefix(8)) } ?? "check"
            attention = Attention(
                kind: .failingCheck, text: failingChecks == 1 ? "✗ \(one)" : "✗ \(failingChecks)",
                spoken: failingChecks == 1 ? "A check is failing: \(firstFailing ?? "one check")" : "\(failingChecks) checks are failing"
            )
        }
        // With chips (no context rail) they carry the ask and the failing PR, so the item would say it twice: only a
        // notice, which is not in the chips, keeps the slot.
        return ZenStatusLine(
            mode: mode, key: key, crumb: crumb(repo: repo, branch: branch),
            attention: chips.isEmpty || attention?.kind == .notice ? attention : nil, chips: chips
        )
    }

    public static func crumb(repo: String?, branch: String?) -> String? {
        switch (repo, branch) {
        case let (repo?, branch?) where branch != repo: "\(repo) / \(branch)"
        case let (repo?, _): repo
        case let (nil, branch?): branch
        default: nil
        }
    }
}
