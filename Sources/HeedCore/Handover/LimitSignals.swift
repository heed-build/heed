import Foundation

/// An agent that stopped because a limit ran out, as its own words say it.
public struct LimitSignal: Equatable, Sendable {
    /// How long the stop lasts, which decides whether handing over is worth offering.
    public enum Kind: Int, Comparable, Sendable {
        /// Too many requests just now (429, overloaded): the agent retries, and it passes.
        case rate
        /// Credits or a billing quota are used up: nothing changes until someone pays.
        case quota
        /// A plan's usage window is used up (a five-hour or weekly limit): it resets, hours or days from now.
        case usage

        public static func < (lhs: Kind, rhs: Kind) -> Bool { lhs.rawValue < rhs.rawValue }

        /// Whether the offer is made on this alone: a passing rate limit is not a reason to switch agent.
        public var worthOffering: Bool { self != .rate }
    }

    public var agent: String
    public var kind: Kind
    /// The line that said it, trimmed.
    public var line: String
    /// When it lifts, when the line says.
    public var resetsAt: Date?

    public init(agent: String, kind: Kind, line: String, resetsAt: Date? = nil) {
        self.agent = agent
        self.kind = kind
        self.line = line
        self.resetsAt = resetsAt
    }
}

/// The words each agent uses when a limit stops it, in one table, so a new wording is one line and one test. Matched
/// against the tail of a pane's screen, an agent's last message and the error a transcript ends on. Best effort: the
/// wordings are from each CLI's documented messages, and an agent that changes them is missed, never mistaken for
/// something else: a miss only means no offer.
public enum LimitSignals {
    public struct Rule: Sendable {
        /// An agent's name, or `*` for any.
        public let agent: String
        public let kind: LimitSignal.Kind
        /// A regular expression, case-insensitive.
        public let pattern: String
        /// What the line says, for the table's tests and docs.
        public let example: String
    }

    public static let table: [Rule] = [
        // Claude Code: its usage windows ("5-hour limit", "weekly limit"), org and credit limits, and API errors.
        Rule(
            agent: "claude",
            kind: .usage,
            pattern: #"(you'?ve|you have) hit your [\w' -]{0,40}limit"#,
            example: "You've hit your session limit · resets 6:20pm (Europe/Amsterdam)"
        ),
        Rule(
            agent: "claude",
            kind: .usage,
            pattern: #"\b(5-hour|five-hour|weekly|session|opus|sonnet) limit (reached|hit|exceeded)"#,
            example: "5-hour limit reached ∙ resets 3pm"
        ),
        Rule(
            agent: "claude",
            kind: .usage,
            pattern: #"claude (ai )?usage limit reached"#,
            example: "Claude AI usage limit reached|1760000000"
        ),
        Rule(
            agent: "claude",
            kind: .usage,
            pattern: #"your limit will reset"#,
            example: "Your limit will reset at 3pm"
        ),
        Rule(
            agent: "claude",
            kind: .quota,
            pattern: #"credit balance is too low"#,
            example: "Credit balance is too low"
        ),
        Rule(agent: "claude", kind: .quota, pattern: #"out of (extra )?usage"#, example: "You're out of extra usage"),
        Rule(
            agent: "claude",
            kind: .rate,
            pattern: #"api error:? \(?429|rate_limit_error|overloaded_error"#,
            example: "API Error: 429 rate_limit_error"
        ),
        // Codex: the usage limit of a ChatGPT plan, and the API's quota and 429s.
        Rule(
            agent: "codex",
            kind: .usage,
            pattern: #"hit your usage limit|usage[_ ]limit[_ ](reached|exceeded)"#,
            example: "You've hit your usage limit. Upgrade to Pro, or try again at 3:42 PM."
        ),
        Rule(
            agent: "codex",
            kind: .quota,
            pattern: #"insufficient_quota|exceeded your current quota"#,
            example: "You exceeded your current quota, please check your plan and billing details."
        ),
        Rule(
            agent: "codex",
            kind: .rate,
            pattern: #"exceeded retry limit, last status: 429|too many requests"#,
            example: "exceeded retry limit, last status: 429 Too Many Requests"
        ),
        // Gemini CLI: free-tier daily quotas and per-minute limits.
        Rule(
            agent: "gemini",
            kind: .quota,
            pattern: #"quota exceeded|exhausted your (daily )?(capacity|quota)|resource_exhausted"#,
            example: "Quota exceeded for quota metric 'Gemini 2.5 Pro Requests'"
        ),
        Rule(
            agent: "gemini",
            kind: .usage,
            pattern: #"reached your daily (quota|limit)|daily limit reached"#,
            example: "You have reached your daily quota"
        ),
        Rule(agent: "gemini", kind: .rate, pattern: #"\b429\b|too many requests"#, example: "429 Too Many Requests"),
        // Cursor's agent.
        Rule(
            agent: "cursor",
            kind: .usage,
            pattern: #"you'?ve hit your (usage )?limit|out of usage|usage limit"#,
            example: "You've hit your usage limit"
        ),
        Rule(agent: "cursor", kind: .rate, pattern: #"rate.?limit"#, example: "rate limited"),
        // opencode and pi pass their provider's errors on.
        Rule(
            agent: "opencode",
            kind: .quota,
            pattern: #"insufficient_quota|credit balance|exceeded your current quota"#,
            example: "insufficient_quota"
        ),
        Rule(
            agent: "opencode",
            kind: .usage,
            pattern: #"usage limit (reached|exceeded)"#,
            example: "Usage limit reached"
        ),
        Rule(agent: "opencode", kind: .rate, pattern: #"rate.?limit|\b429\b"#, example: "Rate limit exceeded"),
        Rule(
            agent: "pi",
            kind: .quota,
            pattern: #"insufficient_quota|credit balance is too low"#,
            example: "insufficient_quota"
        ),
        Rule(agent: "pi", kind: .rate, pattern: #"rate.?limit|\b429\b|overloaded"#, example: "429 rate limit"),
        // Whoever else: the words every provider shares.
        Rule(
            agent: "*",
            kind: .usage,
            pattern: #"usage limit (reached|exceeded)|reached your (usage|plan) limit"#,
            example: "Usage limit reached"
        ),
        Rule(
            agent: "*",
            kind: .quota,
            pattern: #"quota (exceeded|exhausted)|insufficient (quota|credits|balance)"#,
            example: "Quota exceeded"
        ),
        Rule(agent: "*", kind: .rate, pattern: #"rate.?limit|\b429\b"#, example: "429 rate limit"),
    ]

    /// What the last `lineLimit` lines of `text` say about a limit: the strongest kind any line names, the newest line
    /// of that kind. `now` anchors "resets 6:20pm".
    public static func detect(agent: String, in text: String, lineLimit: Int = 40, now: Date = Date())
        -> LimitSignal?
    {
        let lines = text.split(whereSeparator: \.isNewline).suffix(lineLimit)
            .map { ExternalText.strip(String($0)).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let rules = table.filter { $0.agent == agent || $0.agent == "*" }
        var best: (kind: LimitSignal.Kind, line: String)?
        // Newest line first, so among equal kinds the latest wins.
        for line in lines.reversed() {
            for rule in rules
                where line.range(of: rule.pattern, options: [.regularExpression, .caseInsensitive]) != nil
            {
                if best == nil || rule.kind > best!.kind { best = (rule.kind, line) }
            }
            if let found = best, found.kind == .usage { break }
        }
        guard let best else { return nil }
        let line = best.line.count > 200 ? String(best.line.prefix(199)) + "…" : best.line
        return LimitSignal(
            agent: agent, kind: best.kind, line: line, resetsAt: UsageTranscripts.claudeReset(in: best.line, after: now)
        )
    }
}
