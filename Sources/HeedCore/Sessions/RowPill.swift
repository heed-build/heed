import Foundation

/// The status pill at the right of a session row's title line (design round 2, pills P1): a small pill with the state's
/// icon and the time, in the slot the age had. No pill for working or paused, whose state glyph already says it; the
/// words are in the tooltip, which keeps every line the row said before. Pure, so the mapping, the narrow rule and the
/// time are tested apart from the view.
public struct RowPill: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        /// Blocked on a permission: the hand.
        case waiting
        /// Asking you something: the question mark.
        case asking
        /// A get it green or get it merged round used up: the exclamation mark.
        case stalled
        /// Rate limited; the agent falls back per its settings.
        case rateLimited
        /// The agent is not running.
        case notRunning

        /// The states that earn a pill when the rail is narrow: what waits on you, what broke and what is stuck.
        public var highValue: Bool { self != .notRunning }

        public var symbol: String {
            switch self {
            case .waiting: "hand.raised.fill"
            case .asking: "questionmark"
            case .stalled: "exclamationmark"
            case .rateLimited: "hourglass"
            case .notRunning: "poweroff"
            }
        }
    }

    /// Which colour the tinted fill takes. `rateLimited` is amber, the colour the app already gives a rate limit (the
    /// dashed ring of the state glyph and the phrase's tone): not HINT's teal.
    public enum Tone: Sendable { case amber, violet, red, quiet }

    public var kind: Kind
    /// `23h`, `2h`, `48m`; nil when the time is not known or under a minute.
    public var time: String?
    /// The words: what the pill stands for, then every line the row's age said before.
    public var tooltip: String

    public var tone: Tone {
        switch kind {
        case .waiting, .rateLimited: .amber
        case .asking: .violet
        case .stalled: .red
        case .notRunning: .quiet
        }
    }

    /// Its words used to be a second line under the title (`SessionRowText.note`): the pill carries them now.
    public var replacesNote: Bool { kind == .stalled || kind == .rateLimited || kind == .notRunning }

    /// `waiting 2 h` as a compact time: `2h`.
    public static func compact(seconds: Double) -> String? {
        guard seconds >= 60 else { return nil }
        let minutes = Int(seconds / 60)
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h" }
        let days = hours / 24
        return days < 14 ? "\(days)d" : "\(days / 7)w"
    }

    public struct Facts: Sendable {
        public var state: AgentState
        public var unheard = false
        public var agentless = false
        public var stalledRounds: Int?
        /// The agent's reason (`rate limited · resets 5pm`).
        public var reason: String?
        public var lastActivity: Date
        public var touched: Date
        public var now: Date

        public init(
            state: AgentState, unheard: Bool = false, agentless: Bool = false, stalledRounds: Int? = nil,
            reason: String? = nil, lastActivity: Date, touched: Date, now: Date
        ) {
            self.state = state
            self.unheard = unheard
            self.agentless = agentless
            self.stalledRounds = stalledRounds
            self.reason = reason
            self.lastActivity = lastActivity
            self.touched = touched
            self.now = now
        }
    }

    /// The pill for a row, nil when it has none (working, idle, done, or one heed cannot hear).
    public static func of(_ facts: Facts) -> RowPill? {
        let quiet = compact(seconds: facts.now.timeIntervalSince(facts.lastActivity))
        if facts.unheard { return nil }
        switch facts.state {
        case .blocked:
            return RowPill(
                kind: .waiting, time: quiet,
                tooltip: "Waiting on you for a permission" + since(quiet)
                    + "\nWaiting on you since its agent last did anything"
            )
        case .asking:
            return RowPill(
                kind: .asking, time: quiet,
                tooltip: "Asking you something" + since(quiet) + "\nWaiting on you since its agent last did anything"
            )
        case .limited:
            return RowPill(
                kind: .rateLimited, time: quiet,
                tooltip: facts.reason.flatMap { $0.isEmpty ? nil : $0.prefix(1).uppercased() + String($0.dropFirst()) }
                    ?? "Rate limited"
            )
        case .exited:
            return notRunning(facts)
        default:
            break
        }
        if facts.agentless { return notRunning(facts) }
        if let rounds = facts.stalledRounds {
            return RowPill(
                kind: .stalled, time: quiet,
                tooltip: "Stalled after \(rounds) rounds" + (quiet.map { ", last output \($0) ago" } ?? "")
            )
        }
        return nil
    }

    private static func notRunning(_ facts: Facts) -> RowPill {
        let time = compact(seconds: facts.now.timeIntervalSince(facts.touched))
        return RowPill(
            kind: .notRunning, time: time,
            tooltip: "Agent not running" + (time.map { "\nYou last touched it \($0) ago" } ?? "")
        )
    }

    private static func since(_ time: String?) -> String { time.map { " (\($0))" } ?? "" }
}
