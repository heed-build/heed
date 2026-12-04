import Foundation

/// What a sidebar row says about its session in the calm design: one phrase under the title, whether the row is lit,
/// and how long a session that waits on you has waited. Pure, so the rules are tested apart from the view.
public enum SessionRowText {
    /// How the row is lit: a blocked session (a permission waits in its agent's prompt) glows amber, one that asks you
    /// something violet. Nothing moves or pulses.
    public enum Light: Equatable, Sendable {
        case none, blocked, asking
    }

    /// A phrase's colour: heed at work in blue, what waits on you in amber or violet, what broke in red, what is
    /// finished in green, the rest quiet.
    public enum Tone: Equatable, Sendable {
        case busy, blocked, asking, bad, done, quiet
    }

    public struct Phrase: Equatable, Sendable {
        public var text: String
        public var tone: Tone

        public init(_ text: String, _ tone: Tone) {
            self.text = text
            self.tone = tone
        }
    }

    /// What the phrase is read from.
    public struct Facts: Sendable {
        public var state: AgentState
        /// The state is one heed last heard: its pane stopped sending, so it is not what the agent is doing now.
        public var unheard = false
        /// Its agent is not running but can be resumed.
        public var agentless = false
        public var activity = ""
        public var reason: String?
        /// A get it green or get it merged round used up: how many rounds without a new approval.
        public var stalledRounds: Int?
        /// What heed says it is doing about a PR (`WatchLabel`), when it is doing something.
        public var heedLabel: String?
        /// Why the session can close (`CloseReadiness`), in the Can close band.
        public var closeReason: String?
        /// A PR of it can be merged and get it merged is off for it.
        public var readyToMerge = false
        /// A helper works on one of its PRs.
        public var helperOnIt = false

        public init(
            state: AgentState, unheard: Bool = false, agentless: Bool = false, activity: String = "",
            reason: String? = nil, stalledRounds: Int? = nil, heedLabel: String? = nil, closeReason: String? = nil,
            readyToMerge: Bool = false, helperOnIt: Bool = false
        ) {
            self.state = state
            self.unheard = unheard
            self.agentless = agentless
            self.activity = activity
            self.reason = reason
            self.stalledRounds = stalledRounds
            self.heedLabel = heedLabel
            self.closeReason = closeReason
            self.readyToMerge = readyToMerge
            self.helperOnIt = helperOnIt
        }
    }

    /// Lit by the state the session is in. A session heed cannot hear has no state to light by: what it last reported
    /// is stale.
    public static func light(state: AgentState, unheard: Bool = false) -> Light {
        guard !unheard else { return .none }
        switch state {
        case .blocked: return .blocked
        case .asking: return .asking
        default: return .none
        }
    }

    /// The one phrase under the title; nil when there is nothing to say (a chat, an idle or finished session).
    public static func phrase(_ facts: Facts) -> Phrase? {
        if let reason = facts.closeReason { return Phrase(reason, .done) }
        if facts.unheard { return Phrase("can't hear it", .quiet) }
        if facts.agentless { return Phrase("agent not running", .quiet) }
        switch facts.state {
        case .blocked:
            return Phrase(clean(facts.activity) ?? clean(facts.reason) ?? "waiting on a permission", .blocked)
        case .asking:
            return Phrase(clean(facts.activity) ?? clean(facts.reason) ?? "a question is waiting", .asking)
        case .limited:
            return Phrase("rate limited", .blocked)
        default: break
        }
        if let rounds = facts.stalledRounds { return Phrase("stalled after \(rounds) rounds", .bad) }
        if let label = facts.heedLabel, let first = clean(label.components(separatedBy: " · ").first) {
            return Phrase(first, .busy)
        }
        if facts.helperOnIt { return Phrase("a helper is on it", .busy) }
        if facts.readyToMerge { return Phrase("ready to merge", .done) }
        if facts.state == .working {
            return Phrase(clean(facts.activity.components(separatedBy: " · ").first) ?? "working", .busy)
        }
        return nil
    }

    /// What the row's second line says in words, which is almost nothing: a lit row speaks through its glyph and its
    /// colour, and a PR's state through the pips (`PullGlance`), so "asked a question", "wants to run X", "getting it
    /// green", "ready to merge" and what the agent is doing are gone. What stays has no glyph of its own: why a session
    /// can close, that heed cannot hear it, that its agent is not running, rate limits and a stalled round.
    public static func note(_ facts: Facts) -> Phrase? {
        if let reason = facts.closeReason { return Phrase(reason, .done) }
        if facts.unheard { return Phrase("can't hear it", .quiet) }
        if facts.agentless { return Phrase("agent not running", .quiet) }
        if facts.state == .limited { return Phrase("rate limited", .blocked) }
        if facts.state.needsYou { return nil }
        if let rounds = facts.stalledRounds { return Phrase("stalled after \(rounds) rounds", .bad) }
        return nil
    }

    /// `waiting 2 h`: how long a blocked or asking session has waited since its agent last did anything; nil for one
    /// that waits on nothing or for under a minute.
    public static func waited(state: AgentState, since date: Date, now: Date) -> String? {
        guard state.needsYou else { return nil }
        let seconds = Int(now.timeIntervalSince(date))
        guard seconds >= 60 else { return nil }
        let minutes = seconds / 60
        if minutes < 60 { return "waiting \(minutes) m" }
        let hours = minutes / 60
        return hours < 24 ? "waiting \(hours) h" : "waiting \(hours / 24) d"
    }

    private static func clean(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        return text
    }
}
