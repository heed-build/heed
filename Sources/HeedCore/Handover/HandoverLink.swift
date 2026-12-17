import Foundation

/// The two-way link a handover leaves (`session.handover`): on the session the work came from, where it went; on the
/// new
/// session, where it came from. A session handed on again has both. Kept with the session so the sidebar and the
/// timeline can say "handed over to codex" and open either end.
public struct HandoverLink: Codable, Hashable, Sendable {
    /// The other end of a link: the session, which agent ran in it, its title then, and when.
    public struct End: Codable, Hashable, Sendable {
        public var sessionID: String
        public var agent: String
        public var title: String
        public var at: Date

        public init(sessionID: String, agent: String, title: String, at: Date) {
            self.sessionID = sessionID
            self.agent = agent
            self.title = title
            self.at = at
        }
    }

    /// The session this one took its work over from.
    public var from: End?
    /// The session this one's work went to.
    public var to: End?

    public init(from: End? = nil, to: End? = nil) {
        self.from = from
        self.to = to
    }

    /// What the session row and the timeline say: "handed over to codex", "taken over from claude".
    public var phrase: String? {
        if let to { return "handed over to \(to.agent)" }
        if let from { return "taken over from \(from.agent)" }
        return nil
    }
}

public extension Session {
    /// Its work went to another agent's session: its agent is done here, and nothing offers it again.
    var isHandedOver: Bool { handover?.to != nil }
}
