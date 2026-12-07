import Foundation

/// What a peer sees of this Mac: its sessions and the asks waiting on an answer.
public struct PeerState: Hashable, Sendable {
    public var sessions: [PeerSession]
    public var asks: [PeerAsk]

    public init(sessions: [PeerSession] = [], asks: [PeerAsk] = []) {
        self.sessions = sessions
        self.asks = asks
    }

    /// What changed from `old` to this: a session or ask that is new or differs is upserted, one that is gone is
    /// removed. Empty when nothing did.
    public func diff(from old: PeerState) -> PeerDiff {
        let oldSessions = Dictionary(old.sessions.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        let oldAsks = Dictionary(old.asks.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        let sessionIDs = Set(sessions.map(\.id))
        let askIDs = Set(asks.map(\.id))
        return PeerDiff(
            sessionsUpserted: sessions.filter { oldSessions[$0.id] != $0 },
            sessionsRemoved: old.sessions.map(\.id).filter { !sessionIDs.contains($0) },
            asksUpserted: asks.filter { oldAsks[$0.id] != $0 },
            asksRemoved: old.asks.map(\.id).filter { !askIDs.contains($0) }
        )
    }
}

/// What a peer's `approve` came to on this Mac.
public enum PeerAnswer: Sendable, Equatable {
    case answered
    /// Somebody answered first, or the agent stopped waiting.
    case alreadyResolved
}

/// This Mac, as Connect needs it: what to show a peer, and how to answer an ask for one. The app's, in the app.
public protocol PeerHost: Sendable {
    /// The name this Mac goes by on the wire.
    var machine: String { get }
    func state() async -> PeerState
    /// Allows or denies the open ask `ask` for `peer`. The level was checked before this is called.
    func answer(ask: String, allow: Bool, by peer: String) async -> PeerAnswer
}

public enum PeerGate {
    /// Whether a peer at `level` may answer `ask`: nil when it may, else the reply that refuses it. `ask` is nil when
    /// no open ask has the id. A peer at `watch` may answer nothing.
    public static func refusal(level: PeerLevel, ask: PeerAsk?) -> PeerReply? {
        guard let ask else { return PeerReply(.unknownAsk, reason: "no ask is waiting with that id") }
        guard ask.answerable else {
            return PeerReply(.refused, reason: "this one is answered in the agent's own pane")
        }
        guard level >= ask.needs else {
            return PeerReply(.refused, reason: "this needs \(ask.needs.word)", needs: ask.needs)
        }
        return nil
    }
}
