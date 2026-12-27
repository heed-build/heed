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

/// `[zen] appearance`: which field Zen draws on. `auto` follows the window (black in dark, white in light); `dark` and
/// `light` force one whatever the window is, and everything inside Zen (ink, hairlines, the terminal's palette)
/// follows.
public enum ZenAppearance: String, CaseIterable, Sendable {
    case auto, dark, light

    /// Whether Zen is dark, given whether the window is.
    public func resolved(windowIsDark: Bool) -> Bool {
        switch self {
        case .auto: windowIsDark
        case .dark: true
        case .light: false
        }
    }

    /// The scheme Zen forces, nil when it follows the window.
    public var forcedDark: Bool? {
        switch self {
        case .auto: nil
        case .dark: true
        case .light: false
        }
    }

    /// Whether the terminal inside Zen takes the dark palette: a forced Zen picks its own, else the terminal is dark
    /// when the window is or `[ui] dark_terminal` keeps it so.
    public func terminalDark(windowIsDark: Bool, darkTerminal: Bool) -> Bool {
        forcedDark ?? (darkTerminal || windowIsDark)
    }

    /// The next choice, for `zen.appearance`.
    public var next: ZenAppearance {
        switch self {
        case .auto: .dark
        case .dark: .light
        case .light: .auto
        }
    }
}

/// The tint under the current session and the hairline between the columns, as shares of the text colour.
public enum ZenInk {
    public static func currentTint(dark: Bool) -> Double { dark ? 0.08 : 0.06 }
    public static let hairline = 0.10
    /// The wash under the pointer on a clickable line: sunken, a share of the text colour.
    public static func hoverWash(dark: Bool) -> Double { dark ? 0.10 : 0.07 }
}

/// How a rail draws its content: lines (a glyph and a title, 22 points each) or hairline-outlined cards.
public enum ZenRailForm: String, Equatable, Sendable {
    case lines, cards
}

/// Which columns the window's width leaves, how wide they are, and where the group of them sits.
///
/// Under 1180 the rails are the built slim form (140 points, or 120 and one rail under 900) and the terminal takes
/// the rest. From 1180 the rails grow with the window, `(window - terminal column) / 2` clamped from 140 to 300, so
/// the terminal stays a comfortable column (120 columns of the real cell, `terminalColumn(cell:)`). Once the rails
/// are at their maximum the whole composition (sessions rail, terminal, context rail) is centred with equal outer
/// gutters: the rails leave the window's edges and sit beside the terminal. Design: design-r2/narrow-zen, round 6,
/// variant A, with the owner's "railings can start moving off edges too".
public struct ZenColumns: Equatable, Sendable {
    /// Width of the sessions rail; 0 when the sessions are one row at the top (`sessionsRow`).
    public var sessionsRail: Double
    /// Width of the context rail; 0 when its facts are chips in the status line (`chips`).
    public var contextRail: Double
    public var sessionsRow: Bool
    public var chips: Bool
    /// The empty field on each outer side of the composition: 0 until the window is wider than the composition.
    public var gutter: Double
    public var form: ZenRailForm

    public static let rail = 140.0
    public static let narrowSessionsRail = 120.0
    /// From this width both rails are drawn.
    public static let bothRails = 900.0
    /// From this width the sessions stay a column; under it they are one row.
    public static let sessionsColumn = 800.0
    /// From this width the rails grow beyond 140 points.
    public static let growsFrom = 1180.0
    /// The widest a rail gets.
    public static let railMax = 300.0
    /// A rail this wide (or wider) draws cards: they need room for a 10 point inset and 10 points of padding (design:
    /// 220).
    public static let cardsFromRail = 220.0
    /// From this rail width a session line also says its two-letter id.
    public static let keyFromRail = 180.0
    /// The terminal column's columns, and the cell width assumed until a terminal reports the real one (JetBrains
    /// Mono's advance is 0.6 em, 7.2 points at 12).
    public static let terminalColumns = 120.0
    public static let assumedCell = 7.2
    /// Ghostty's window padding either side of the text (`window-padding-x`).
    public static let terminalPadding = 14.0

    /// No rails and no chips: a view that is not the sessions' has only the status line's own items.
    public static let bare = ZenColumns(
        sessionsRail: 0, contextRail: 0, sessionsRow: false, chips: false, gutter: 0, form: .lines
    )

    /// The terminal's column: 120 columns of `cell` points and the padding, whole points.
    public static func terminalColumn(cell: Double = assumedCell) -> Double {
        (terminalColumns * max(cell, 1) + 2 * terminalPadding).rounded(.down)
    }

    /// The terminal column with `panes` panes side by side: each its own 120 columns and padding, and a divider
    /// between neighbours. One pane is `terminalColumn(cell:)`.
    public static func terminalColumn(cell: Double = assumedCell, panes: Int) -> Double {
        let count = Double(max(panes, 1))
        return count * terminalColumn(cell: cell) + (count - 1) * PanePresentation.divider
    }

    /// The widest the composition gets: both rails at their maximum and the terminal column.
    public static func compositionMax(cell: Double = assumedCell, panes: Int = 1) -> Double {
        2 * railMax + terminalColumn(cell: cell, panes: panes)
    }

    /// The ladder for a window `width` wide with `panes` panes side by side (`PaneTree.sideBySide`). The terminal's
    /// column grows with the panes, so the window's room goes to the panes first (rails at their 140 minimum, panes
    /// shrinking toward `PanePresentation` minimum) and the gutters appear only once every pane has its 120 columns.
    public static func at(width: Double, cell: Double = assumedCell, panes: Int = 1) -> ZenColumns {
        if width >= growsFrom {
            let column = terminalColumn(cell: cell, panes: panes)
            let side = min(max(((width - column) / 2).rounded(.down), rail), railMax)
            let gutter = max(0, ((width - compositionMax(cell: cell, panes: panes)) / 2).rounded(.down))
            return ZenColumns(
                sessionsRail: side, contextRail: side, sessionsRow: false, chips: false, gutter: gutter,
                form: side >= cardsFromRail ? .cards : .lines
            )
        }
        if width >= bothRails { return ZenColumns(
            sessionsRail: rail,
            contextRail: rail,
            sessionsRow: false,
            chips: false,
            gutter: 0,
            form: .lines
        ) }
        if width >= sessionsColumn {
            return ZenColumns(
                sessionsRail: narrowSessionsRail, contextRail: 0, sessionsRow: false, chips: true, gutter: 0,
                form: .lines
            )
        }
        return ZenColumns(sessionsRail: 0, contextRail: 0, sessionsRow: true, chips: true, gutter: 0, form: .lines)
    }

    /// The width of the whole composition (rails and terminal) in a window `width` wide: what the status line aligns
    /// to.
    public func composition(window: Double) -> Double { max(0, window - 2 * gutter) }

    /// What is left for the terminal: the window less the rails and the two gutters.
    public func terminalWidth(window: Double) -> Double { max(0, window - sessionsRail - contextRail - 2 * gutter) }

    /// A session line says its id when the rail has room for it.
    public var sessionsShowKey: Bool { sessionsRail >= Self.keyFromRail }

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
    /// The session's two-letter id (`ur`), the key that goes to it; nil before it has one.
    public var key: String?
    /// The few words a card says under the title (`asked a question`, `Bash`); nil when there is nothing to say.
    public var note: String?

    public init(
        id: String, title: String, state: AgentState, current: Bool, key: String? = nil, note: String? = nil
    ) {
        self.id = id
        self.title = title
        self.state = state
        self.current = current
        needsYou = state.needsYou
        self.key = key
        self.note = note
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
    /// All the sessions there are, and whether the list is open to all of them (`+N` then reads `show fewer`).
    public var total: Int
    public var expanded: Bool

    public init(lines: [ZenSessionLine], more: Int, moreNeedYou: Bool, total: Int? = nil, expanded: Bool = false) {
        self.lines = lines
        self.more = more
        self.moreNeedYou = moreNeedYou
        self.total = total ?? lines.count + more
        self.expanded = expanded
    }

    /// The remembered toggle's key (`zen:` keeps it with the other folds, across launches).
    public static let expandKey = "zen:sessions"

    /// The toggle row exists whenever there are more sessions than the cap, open or not.
    public var hasToggle: Bool { total > 0 && (more > 0 || expanded) }

    /// `+9 more`, or `show fewer` when open.
    public var toggleLabel: String { expanded ? "show fewer" : "+\(more) more" }
    public var toggleHelp: String { expanded ? "Show fewer" : "Show all \(total) sessions" }
    public var toggleSpoken: String {
        expanded ? "Show fewer sessions"
            : "Show all \(total) sessions, \(more) more\(moreNeedYou ? ", some of them need you" : "")"
    }

    public static let maxLines = 8
    /// Cards are taller than lines: six of them, then `+N`.
    public static let maxCards = 6

    /// The cap of the form the rail is drawn in.
    public static func cap(for form: ZenRailForm) -> Int { form == .cards ? maxCards : maxLines }

    /// The sidebar's order, the first `cap` of it. A current session beyond the cap takes the last line, so the one in
    /// view is never the one that is hidden. Collapsed it never scrolls.
    public static func make(
        _ sessions: [ZenSessionLine], cap: Int = maxLines, expanded: Bool = false
    ) -> ZenSessionRail {
        guard sessions.count > cap else { return ZenSessionRail(lines: sessions, more: 0, moreNeedYou: false) }
        // Open: every session in the sidebar's order, and the rail scrolls.
        if expanded {
            return ZenSessionRail(
                lines: sessions, more: 0, moreNeedYou: false, total: sessions.count, expanded: true
            )
        }
        var shown = Array(sessions.prefix(cap))
        if !shown.contains(where: \.current), let current = sessions.first(where: \.current), cap > 0 {
            shown[cap - 1] = current
        }
        let hidden = sessions.filter { line in !shown.contains { $0.id == line.id } }
        return ZenSessionRail(
            lines: shown, more: hidden.count, moreNeedYou: hidden.contains { $0.needsYou }, total: sessions.count
        )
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
    /// What a card needs beyond the line: the title, the checks and the review. Empty or zero when heed does not know
    /// (the card then falls back to the shorter form).
    public var title: String
    public var passed: Int
    public var failed: Int
    public var pending: Int
    public var failedName: String?
    public var review: ReviewDecision?
    public var isDraft: Bool

    public init(
        number: Int, mark: Mark, passed: Int, failed: Int, pending: Int, isDraft: Bool = false, ref: PullRef? = nil,
        title: String = "", failedName: String? = nil, review: ReviewDecision? = nil
    ) {
        self.number = number
        self.ref = ref
        self.mark = mark
        self.title = title
        self.passed = passed
        self.failed = failed
        self.pending = pending
        self.failedName = failedName
        self.review = review
        self.isDraft = isDraft
        let total = passed + failed + pending
        note = total > 0 ? "\(passed)/\(total)" : (isDraft ? "draft" : "")
    }

    public var total: Int { passed + failed + pending }

    /// The thin checks line of a card: what share of the checks passed, failed and still run (each 0 to 1; all 0 with
    /// no checks).
    public var checkShares: (passed: Double, failed: Double, pending: Double) {
        guard total > 0 else { return (0, 0, 0) }
        let all = Double(total)
        return (Double(passed) / all, Double(failed) / all, Double(pending) / all)
    }

    /// `27/28 · build failing · no review`: the checks, what they say, and the review. A word is left out when heed
    /// does not know it, so a PR whose checks are not read yet says only its review.
    public var status: String {
        var parts: [String] = []
        if total > 0 { parts.append("\(passed)/\(total)") }
        if failed > 0 {
            parts.append(failedName.map { "\(String($0.prefix(16))) failing" } ?? "\(failed) failing")
        } else if pending > 0 {
            parts.append("\(pending) running")
        } else if total > 0, mark != .ready {
            // A ready PR's `ready to merge` already says it.
            parts.append("all passed")
        }
        switch review {
        case .approved?: parts.append("approved")
        case .changesRequested?: parts.append("changes requested")
        default: parts.append(isDraft ? "draft" : "no review")
        }
        if mark == .ready { parts.append("ready to merge") }
        return parts.joined(separator: " · ")
    }

    public var spoken: String {
        "Pull request \(number) \(mark.word)" + (note.isEmpty ? "" : ", \(note)")
    }

    /// For a card: the title as well, and the whole status.
    public var cardSpoken: String {
        "Pull request \(number)\(title.isEmpty ? "" : " \(title)") \(mark.word), \(status.replacingOccurrences(of: " · ", with: ", "))"
    }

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

    /// The card form's fold: `› 2 linked issues`, `› 96 merged` (open: `⌄`).
    public func cardLabel(count: Int, open: Bool, word: String = "merged") -> String {
        let noun = switch self {
        case .closed: word
        case .issues: count == 1 ? "linked issue" : "linked issues"
        }
        return "\(open ? "⌄" : "›") \(count) \(noun)"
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
    /// Steps that are done: the plan card's progress line.
    public var done: Int
    /// The step after the current one, for the card's `next:` line; nil on the last.
    public var next: String?

    public init(position: Int, total: Int, step: String, tone: Tone, done: Int = 0, next: String? = nil) {
        self.position = position
        self.total = total
        self.step = step
        self.tone = tone
        self.done = done
        self.next = next
    }

    /// The card's progress hairline: how much of the plan is done, 0 to 1.
    public var progress: Double { total > 0 ? Double(done) / Double(total) : 0 }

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
        let next = index + 1 < steps.count ? steps[index + 1].title : nil
        return ZenPlanLine(
            position: index + 1, total: steps.count, step: step.title, tone: tone,
            done: steps.count { $0.state == .done }, next: next
        )
    }
}

public enum ZenSummary {
    /// The longest the rail shows; the column is 140 points of 11.5 pt text, three or four lines.
    public static let maxCharacters = 64
    /// The card form's: a 270 point card holds four lines of about 36 characters.
    public static let maxCardCharacters = 130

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
    /// The same sentence, allowed the length of a card's four lines.
    public var cardSummary: String?
    public var pulls: ZenPulls
    public var plan: ZenPlanLine?
    public var looseEnds: Int
    /// The first three loose ends' texts, for the card; empty when heed has only the count.
    public var looseEndTexts: [String]
    /// Merged and closed PRs, folded under one line.
    public var finished: ZenFolded<ZenFinishedLine>
    /// The issues linked to the session's PRs and branch, folded under one line.
    public var issues: ZenFolded<ZenIssueLine>

    public init(
        summary: String?, pulls: ZenPulls, plan: ZenPlanLine?, looseEnds: Int, looseEndTexts: [String] = [],
        finished: ZenFolded<ZenFinishedLine> = .none, issues: ZenFolded<ZenIssueLine> = .none
    ) {
        self.summary = ZenSummary.sentence(summary)
        cardSummary = ZenSummary.sentence(summary, limit: ZenSummary.maxCardCharacters)
        self.pulls = pulls
        self.plan = plan
        self.looseEnds = looseEnds
        self.looseEndTexts = Array(looseEndTexts.prefix(Self.maxLooseEndTexts))
        self.finished = finished
        self.issues = issues
    }

    public static let maxLooseEndTexts = 3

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
    /// An update waiting: the dot and its word, after the one item (`UpdateState`).
    public var update = UpdateState.idle

    /// `notice` is what the status card says for a moment (`quiet: zQ leaves`); it takes the one slot, then the ask,
    /// then a failing check.
    public static func make(
        mode: String, key: String?, repo: String?, branch: String?, asks: Int, failingChecks: Int,
        firstFailing: String?, notice: String?, chips: [ZenChip], update: UpdateState = .idle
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
            attention: chips.isEmpty || attention?.kind == .notice ? attention : nil, chips: chips, update: update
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
