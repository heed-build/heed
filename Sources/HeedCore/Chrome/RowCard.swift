import Foundation

/// The card a resting hover on a session row opens beside the rail (board `tree-v3`): what the agent is doing, the
/// summary, the prompt with its links as chips, the repos and every open PR. This is the card's content; the policy
/// that decides when it shows is `RowCardPolicy`. Pure.
public struct RowCard: Equatable, Sendable {
    /// The characters of a prompt the card keeps: three lines of its width, links counted by their chip's words.
    public static let promptBudget = 150
    /// What the footer names, in order: (command, what it does). The view shows each command's key as bound, so a
    /// rebound key reads right.
    public static let keys: [(command: String, word: String)] = [
        ("session.agent", "open"), ("glance.pulls", "PRs"), ("glance.repos", "repos"), ("session.pin", "pin"),
        ("mode.visual", "select"),
    ]

    /// The characters of a question the card keeps: its end, where the agent asks.
    public static let questionBudget = 280

    /// What the agent asks, shown first and as information: the card never answers it, a click goes to the session.
    public struct Ask: Equatable, Sendable {
        public enum Kind: Equatable, Sendable {
            /// The agent wants to run something: `text` is the command, set in mono.
            case permission
            /// The agent asked a question: `text` is the question.
            case question
        }

        public var kind: Kind
        public var text: String

        public init(kind: Kind, text: String) {
            self.kind = kind
            self.text = text
        }

        /// The box's small title.
        public var label: String { kind == .permission ? "Wants to run" : "Asked a question" }
    }

    public var sessionID: String
    public var title: String
    public var shortID: String?
    public var state: AgentState
    /// `Running the test suite`, nil when the agent has no activity to name.
    public var doing: String?
    /// How long ago it last did anything: `2m`; nil with no doing.
    public var doingAge: String?
    public var summary: String?
    public var prompt: [PromptExcerpt.Token]
    /// The first repo by name, then how many more.
    public var repo: String?
    public var moreRepos: Int
    public var pulls: [PullGlance.Pip]
    /// What the agent asks, when it does.
    public var ask: Ask?

    public init(
        sessionID: String, title: String, shortID: String?, state: AgentState, doing: String?, doingAge: String?,
        summary: String?, prompt: [PromptExcerpt.Token], repo: String?, moreRepos: Int, pulls: [PullGlance.Pip],
        ask: Ask? = nil
    ) {
        self.sessionID = sessionID
        self.title = title
        self.shortID = shortID
        self.state = state
        self.doing = doing
        self.doingAge = doingAge
        self.summary = summary
        self.prompt = prompt
        self.repo = repo
        self.moreRepos = moreRepos
        self.pulls = pulls
        self.ask = ask
    }

    /// The card of `session`. `summary` is the rail's lead for it; `pips` its open PRs, most urgent first; `command`
    /// is what a blocked session's permission request would run (the approval queue's), when heed holds it.
    public static func of(
        _ session: Session, summary: String?, pips: [PullGlance.Pip], now: Date, command: String? = nil
    ) -> RowCard {
        let ask = ask(of: session, command: command)
        let activity = session.activity.components(separatedBy: " · ").first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let repos = session.involvedRepos
        return RowCard(
            sessionID: session.id, title: session.title, shortID: session.shortID, state: session.state.state,
            // The ask leads the card, so the line under it says only how long the session has waited.
            doing: ask != nil ? "Waiting for you"
                : activity.isEmpty ? nil : activity.prefix(1).uppercased() + activity.dropFirst(),
            doingAge: activity.isEmpty ? nil : age(since: session.lastActivity, now: now),
            summary: clean(summary), prompt: excerpt(session.prompt), repo: repos.first?.name,
            moreRepos: max(repos.count - 1, 0), pulls: pips, ask: ask
        )
    }

    /// What a session in the blocked or asking state asks. A permission request names its command (the queue's, else
    /// the tool call the hook reported); a question gives the agent's last words cut to their end, or the dialog's own
    /// message. Nil when heed holds nothing to show, and for a session heed cannot hear: what it last said is stale.
    public static func ask(of session: Session, command: String?) -> Ask? {
        guard session.unheard == nil else { return nil }
        let reason = clean(session.state.reason)
        switch session.state.state {
        case .blocked:
            guard let text = clean(command) ?? reason else { return nil }
            return Ask(kind: .permission, text: String(text.prefix(300)))
        case .asking:
            let text = reason == TurnEnd.question ? clean(session.lastMessage) : reason ?? clean(session.lastMessage)
            guard let text else { return nil }
            return Ask(kind: .question, text: cutQuestion(text))
        default:
            return nil
        }
    }

    /// A question cut to `questionBudget` characters from its end, at a word, with an ellipsis in front.
    public static func cutQuestion(_ text: String, budget: Int = questionBudget) -> String {
        guard text.count > budget else { return text }
        let tail = String(text.suffix(budget))
        let words = tail.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        return "…" + (words.count == 2 ? String(words[1]) : tail)
    }

    /// `now`, `2m`, `3h`, `4d`.
    public static func age(since date: Date, now: Date) -> String {
        let minutes = max(Int(now.timeIntervalSince(date) / 60), 0)
        if minutes < 1 { return "now" }
        if minutes < 60 { return "\(minutes)m" }
        if minutes < 24 * 60 { return "\(minutes / 60)h" }
        return "\(minutes / (24 * 60))d"
    }

    /// The prompt as chips and words, cut to `promptBudget` characters with an ellipsis; nothing for a blank one.
    public static func excerpt(_ prompt: String, budget: Int = promptBudget) -> [PromptExcerpt.Token] {
        var left = budget
        var out: [PromptExcerpt.Token] = []
        for token in PromptExcerpt.tokens(prompt) {
            guard left > 0 else { break }
            switch token {
            case let .text(text):
                if text.count <= left {
                    out.append(token)
                    left -= text.count
                } else {
                    let cut = String(text.prefix(left)).trimmingCharacters(in: .whitespaces)
                    out.append(.text(cut + "…"))
                    left = 0
                }
            default:
                out.append(token)
                left -= token.plain.count + 1
            }
        }
        return out
    }

    private static func clean(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}

/// When the row card shows and when it goes: a hover that rests on one row for `delay` opens it, moving to another
/// row while one shows swaps at once, leaving, any key, or a modal or HINT dismiss it, and the keyboard opens it for
/// the focused row without waiting. The clock is passed in, so a test needs no sleeping. Pure.
public struct RowCardPolicy: Equatable, Sendable {
    public static let delay: TimeInterval = 0.6

    public private(set) var resting: (id: String, since: Date)?
    public private(set) var shown: String?

    public init() {}

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.shown == rhs.shown && lhs.resting?.id == rhs.resting?.id && lhs.resting?.since == rhs.resting?.since
    }

    /// The pointer entered `id`, or left every row (nil). Re-entering the row already resting keeps its clock.
    public mutating func hover(_ id: String?, at now: Date) {
        guard let id else {
            resting = nil
            shown = nil
            return
        }
        if resting?.id != id { resting = (id, now) }
        if shown != nil, shown != id { shown = id }
    }

    /// Any key was pressed: the card goes and the hover starts over.
    public mutating func key() {
        resting = nil
        shown = nil
    }

    /// The keyboard command on the focused row: opens its card now, or closes it when it is the one showing.
    public mutating func toggle(_ id: String) {
        resting = nil
        shown = shown == id ? nil : id
    }

    /// The card to draw at `now`: the resting row once it has rested `delay`, unless something modal is up.
    @discardableResult
    public mutating func tick(at now: Date, blocked: Bool) -> String? {
        if blocked {
            shown = nil
            resting = nil
            return nil
        }
        if shown == nil, let resting, now.timeIntervalSince(resting.since) >= Self.delay { shown = resting.id }
        return shown
    }

    /// Seconds until the resting row opens, for the timer that calls `tick`; nil with nothing resting or showing.
    public func wait(at now: Date) -> TimeInterval? {
        guard shown == nil, let resting else { return nil }
        return max(Self.delay - now.timeIntervalSince(resting.since), 0)
    }
}
