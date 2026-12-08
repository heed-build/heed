import Foundation

/// Something that happened on the Connect socket worth a line in the call log: who was turned away, who came and
/// went, and what each answer from a peer came to.
public enum PeerNote: Hashable, Sendable {
    /// A connection from an address that is not one of your listed machines; closed unread.
    case rejected(address: String)
    case joined(peer: String, level: PeerLevel)
    case left(peer: String)
    /// A peer's `approve`, and what became of it. `ask` names what was asked when it is still known.
    case answered(peer: String, level: PeerLevel, ask: String, what: String?, allow: Bool, status: PeerReply.Status)

    /// Its row in the call log.
    public func logged(at: Date) -> LoggedCall {
        switch self {
        case let .rejected(address):
            LoggedCall(
                at: at, kind: .decide, caller: "connect", command: "refused a connection from \(address)", duration: 0,
                failed: true, operation: "connect rejected", detail: ["address": address]
            )
        case let .joined(peer, level):
            LoggedCall(
                at: at, kind: .decide, caller: "connect", command: "\(peer) connected (\(level.word))", duration: 0,
                operation: "connect joined", detail: ["peer": peer, "level": level.word]
            )
        case let .left(peer):
            LoggedCall(
                at: at, kind: .decide, caller: "connect", command: "\(peer) left", duration: 0,
                operation: "connect left", detail: ["peer": peer]
            )
        case let .answered(peer, level, ask, what, allow, status):
            LoggedCall(
                at: at, kind: .decide, caller: "connect", command: Self.sentence(peer, allow, what, status),
                duration: 0, failed: status != .ok, operation: "connect \(allow ? "allow" : "deny") \(status.rawValue)",
                detail: ["peer": peer, "level": level.word, "ask": ask, "result": status.rawValue]
            )
        }
    }

    private static func sentence(_ peer: String, _ allow: Bool, _ what: String?, _ status: PeerReply.Status) -> String {
        let verb = allow ? "allow" : "deny"
        let subject = what.map { ": \($0)" } ?? ""
        switch status {
        case .ok: return "\(peer) \(allow ? "allowed" : "denied")\(subject)"
        case .alreadyResolved: return "\(peer) tried to \(verb)\(subject), answered first by someone else"
        case .refused: return "\(peer) tried to \(verb)\(subject), refused: not within its level"
        case .unknownAsk: return "\(peer) tried to \(verb) an ask that is not there"
        case .error: return "\(peer) sent a request heed did not understand"
        }
    }
}
