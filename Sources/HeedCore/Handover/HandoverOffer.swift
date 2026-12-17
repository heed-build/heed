import Foundation

/// The quiet strip over a session whose agent ran out of its limit: "claude ran out. Hand over to codex?". It starts
/// nothing: the key opens the picker with that agent under the cursor. `[sessions] offer_handover = false` turns it
/// off, and dismissing it hides it for the session until heed restarts.
public struct HandoverOffer: Equatable, Sendable {
    public let sessionID: String
    /// The agent that stopped.
    public let agent: String
    /// The agent the offer names: the first other agent that can start.
    public let suggested: String
    public let signal: LimitSignal?

    /// "claude ran out" · "claude is rate limited".
    public var headline: String {
        switch signal?.kind {
        case .usage?, .quota?: "\(agent) ran out"
        default: "\(agent) is rate limited"
        }
    }

    /// When it lifts, as the strip's detail ("resets 18:20"), when the agent said.
    public var detail: String? {
        signal?.resetsAt.map { "resets \(AgentUsage.clock($0))" }
    }

    /// What a session shows the rule: its state and what it said, and what heed read of the agent.
    public struct Evidence: Sendable {
        /// The last lines of the agent pane's screen.
        public var screen: String?
        /// The error a transcript ends on.
        public var transcriptError: String?

        public init(screen: String? = nil, transcriptError: String? = nil) {
            self.screen = screen
            self.transcriptError = transcriptError
        }
    }

    /// The signal behind a session's stop: what its words say, from the strongest source. A reported `.limited` state
    /// (Claude's `StopFailure`, opencode's retry) is a signal on its own, and a limit named in the agent's own error,
    /// or
    /// on its screen once it has stopped, is one when it is a usage window or a quota (a passing 429 is not).
    public static func signal(for session: Session, evidence: Evidence, now: Date = Date()) -> LimitSignal? {
        // Working agents show their screen's history: a limit mentioned in the output is not a stop.
        guard session.state.state != .working else { return nil }
        var sources: [String] = []
        if let error = evidence.transcriptError { sources.append(error) }
        if let screen = evidence
            .screen
        {
            sources.append(String(screen.split(whereSeparator: \.isNewline).suffix(14).joined(separator: "\n")))
        }
        if let reason = session.state.reason { sources.append(reason) }
        // Its last words count only when short: a long message that mentions rate limits is about code.
        if let last = session.lastMessage, last.count <= 300 { sources.append(last) }
        let found = sources.compactMap { LimitSignals.detect(agent: session.agent, in: $0, now: now) }
            .max { $0.kind < $1.kind }
        if let found, found.kind.worthOffering { return found }
        if session.state.state == .limited, session.state.source == .reported {
            return found ?? LimitSignal(
                agent: session.agent, kind: .rate, line: session.state.reason ?? "rate limited",
                resetsAt: session.usage?.rateLimitResetsAt
            )
        }
        return nil
    }

    /// The offer for a session, or nil. All of these hold: the setting is on; the session has an agent that is not a
    /// plain shell and is not parked; it was not handed over already; its agent stopped on a limit (`signal`); some
    /// other agent can start.
    public static func offer(
        session: Session, enabled: Bool, evidence: Evidence, choices: [HandoverChoice], now: Date = Date()
    ) -> HandoverOffer? {
        guard enabled, !session.parked, session.agent != "shell", !session.isHandedOver,
              let signal = signal(for: session, evidence: evidence, now: now),
              let suggested = HandoverChoices.suggested(choices)
        else { return nil }
        return HandoverOffer(sessionID: session.id, agent: session.agent, suggested: suggested, signal: signal)
    }
}
