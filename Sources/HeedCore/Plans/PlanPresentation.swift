import Foundation

/// How a plan is laid out in its pane, as pure data: the progress, what glyph a step wears, how a step's text splits
/// into a heading and code, and the colours drawn from the terminal's own (`PlanLook`). The view only draws these.
public enum PlanProgress {
    /// Done over total, 0...1; 0 for a plan with no steps.
    public static func fraction(done: Int, total: Int) -> Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(done) / Double(total)))
    }

    /// "done 3 of 9".
    public static func summary(done: Int, total: Int) -> String { "done \(done) of \(total)" }

    /// The quiet line at the foot: only the counts that are not zero, "3 done · 1 now · 5 to go".
    public static func footer(_ plan: AgentPlan) -> String {
        let done = plan.doneCount
        let now = plan.steps.count { $0.state == .current }
        let next = plan.steps.count { $0.state == .next }
        var parts: [String] = []
        if done > 0 { parts.append("\(done) done") }
        if now > 0 { parts.append("\(now) now") }
        if next > 0 { parts.append("\(next) to go") }
        return parts.joined(separator: " · ")
    }

    /// Where the plan came from, said short.
    public static func sourceLabel(_ source: String) -> String {
        switch source {
        case PlanSource.todoWrite: "from TodoWrite"
        case PlanSource.exitPlanMode: "from ExitPlanMode"
        case PlanSource.acp: "from the agent"
        default: "from the agent"
        }
    }

    /// The step the pane scrolls to: the one the agent is on, else the first still to come; nil when all are done.
    public static func focusStep(_ plan: AgentPlan) -> Int? { plan.currentStep?.id }
}

/// What a step's glyph says.
public enum PlanGlyph: String, Sendable {
    /// Still to come: a hollow dim ring.
    case pending
    /// The agent is on it: the terminal's accent, pulsing.
    case active
    /// The agent waits for you on it.
    case waiting
    case done

    public init(_ step: PlanStep) {
        switch step.state {
        case .done: self = .done
        case .current: self = step.needsYou ? .waiting : .active
        case .next: self = .pending
        }
    }

    /// Said aloud.
    public var spoken: String {
        switch self {
        case .pending: "next"
        case .active: "current"
        case .waiting: "waiting for you"
        case .done: "done"
        }
    }
}

/// A step's text, split for drawing: an optional heading (a short "Title:" prefix) and the rest as plain and
/// `code` runs.
public struct PlanText: Equatable, Sendable {
    public enum Span: Equatable, Sendable {
        case text(String)
        case code(String)
    }

    public var heading: String?
    public var body: [Span]

    /// The longest prefix that counts as a title: a longer one is a sentence with a colon in it.
    public static let headingLimit = 48

    public init(heading: String?, body: [Span]) {
        self.heading = heading
        self.body = body
    }

    public init(_ title: String) {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let colon = Self.headingColon(in: text) {
            let head = String(text[..<colon]).trimmingCharacters(in: .whitespaces)
            let rest = String(text[text.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            self.init(heading: head, body: Self.spans(rest))
        } else {
            self.init(heading: nil, body: Self.spans(text))
        }
    }

    /// The colon that ends a title: before any backtick, within `headingLimit`, followed by a space or the end (so
    /// `http://x` and `a:b` are not titles), and not the first character.
    static func headingColon(in text: String) -> String.Index? {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        let head = text[..<colon]
        guard !head.isEmpty, head.count <= headingLimit, !head.contains("`"), !head.contains("\n") else { return nil }
        let after = text.index(after: colon)
        guard after == text.endIndex || text[after] == " " || text[after] == "\n" else { return nil }
        return colon
    }

    /// Backtick spans as code. An unclosed backtick stays plain text.
    public static func spans(_ text: String) -> [Span] {
        var result: [Span] = []
        var plain = ""
        var index = text.startIndex
        while index < text.endIndex {
            let char = text[index]
            if char == "`", let close = text[text.index(after: index)...].firstIndex(of: "`") {
                let code = String(text[text.index(after: index) ..< close])
                if !code.isEmpty {
                    if !plain.isEmpty { result.append(.text(plain)); plain = "" }
                    result.append(.code(code))
                    index = text.index(after: close)
                    continue
                }
            }
            plain.append(char)
            index = text.index(after: index)
        }
        if !plain.isEmpty { result.append(.text(plain)) }
        return result
    }

    /// The text with the marks gone, for a spoken label.
    public var plain: String {
        let body = body.map { span -> String in
            switch span {
            case let .text(text), let .code(text): text
            }
        }.joined()
        return [heading, body.isEmpty ? nil : body].compactMap { $0 }.joined(separator: ": ")
    }
}

/// The colours of the plan pane, as `rrggbb`, all taken from the terminal's own: its surface and text, its green for
/// done, its blue for the step in hand, its yellow for the step that waits for you, with the dim inks, the hairline and
/// the chip blended from the text
/// over the surface. Nothing here is a colour of heed's own.
public struct PlanLook: Equatable, Sendable {
    public var surface: String
    public var text: String
    /// Secondary text and the gutter numbers.
    public var dim: String
    /// Done steps and the pending ring.
    public var faint: String
    public var hairline: String
    /// The tint behind an inline code chip.
    public var chip: String
    /// A hovered or selected row, sunken under the surface.
    public var well: String
    public var done: String
    public var active: String
    public var waiting: String

    public init(_ colors: TerminalColors) {
        let bg = colors.background
        let fg = colors.foreground
        let dark = colors.isDark
        surface = bg
        text = fg
        dim = TerminalPalette.blend(fg, over: bg, opacity: 0.62)
        faint = TerminalPalette.blend(fg, over: bg, opacity: 0.42)
        hairline = TerminalPalette.blend(fg, over: bg, opacity: 0.12)
        chip = TerminalPalette.blend(fg, over: bg, opacity: dark ? 0.10 : 0.07)
        well = TerminalPalette.blend(dark ? "000000" : fg, over: bg, opacity: dark ? 0.35 : 0.05)
        // The normal colours, or the brights when the normal one cannot be read on this surface.
        func pick(_ normal: Int, _ bright: Int) -> String {
            let a = colors.ansi[normal], b = colors.ansi[bright]
            if TerminalPalette.contrast(a, bg) >= 4.5 { return a }
            return TerminalPalette.contrast(a, bg) >= TerminalPalette.contrast(b, bg) ? a : b
        }
        done = pick(2, 10)
        active = pick(4, 12)
        waiting = pick(3, 11)
    }
}
