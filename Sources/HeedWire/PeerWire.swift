import Foundation

// The wire between two heeds, or a heed and a phone, over the tailnet: one JSON object per line, each way, UTF-8,
// dates as ISO 8601, keys sorted. A line is at most `PeerProtocol.maxLine` bytes.
//
// A client opens with `hello`; the server answers `hello` with the level it grants that peer, then sends a `snapshot`
// and after it a `diff` whenever something changed. Every `snapshot` and `diff` carries `seq`, which counts up by one
// from the snapshot: a client that sees a gap sends `resync` and gets a fresh snapshot. `approve` answers one open
// ask, and its `reply` says what happened.
//
// Every id on the wire is the serving heed's own (a session's id, an ask's id): a client that follows several heeds
// puts the machine in front of them (`mini/<id>`) on its side, and never sends that form back.

public enum PeerProtocol {
    public static let version = 1
    /// The longest line either side sends or accepts, in bytes.
    public static let maxLine = 1_000_000
}

/// A session, as a peer sees it: what a list of sessions needs, and nothing about where it lives on disk.
public struct PeerSession: Codable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var agent: String
    /// working, idle, blocked, asking, done, limited or exited.
    public var state: String
    public var reason: String?
    /// It waits on you.
    public var needsYou: Bool
    /// The sidebar group it is in ("Needs you", "Working", ...).
    public var group: String
    public var repo: String?
    public var branch: String?
    /// The machine the agent runs on, when that is not the serving heed's own.
    public var host: String?
    public var activity: String
    public var lastActivity: Date

    public init(
        id: String, title: String, agent: String, state: String, reason: String? = nil, needsYou: Bool,
        group: String, repo: String? = nil, branch: String? = nil, host: String? = nil, activity: String = "",
        lastActivity: Date
    ) {
        self.id = id
        self.title = title
        self.agent = agent
        self.state = state
        self.reason = reason
        self.needsYou = needsYou
        self.group = group
        self.repo = repo
        self.branch = branch
        self.host = host
        self.activity = activity
        self.lastActivity = lastActivity
    }
}

/// One permission request an agent waits on, as a peer sees it: what is asked, and what level answers it.
public struct PeerAsk: Codable, Hashable, Sendable {
    public var id: String
    /// The session that asks.
    public var session: String
    public var tool: String
    /// What it asks, in a few words: "Run a command", "Edit a file".
    public var title: String
    /// The one line that says what exactly: the command, the files, the page.
    public var subject: String
    /// The lowest level that may answer it, from the agent's own word for the call.
    public var needs: PeerLevel
    /// False when no peer can answer it, whatever its level (the agent's pane has to).
    public var answerable: Bool
    public var askedAt: Date

    public init(
        id: String, session: String, tool: String, title: String, subject: String, needs: PeerLevel,
        answerable: Bool = true, askedAt: Date
    ) {
        self.id = id
        self.session = session
        self.tool = tool
        self.title = title
        self.subject = subject
        self.needs = needs
        self.answerable = answerable
        self.askedAt = askedAt
    }
}

/// What changed since the last `seq`: removals first, then upserts.
public struct PeerDiff: Codable, Hashable, Sendable {
    public var sessionsUpserted: [PeerSession]
    public var sessionsRemoved: [String]
    public var asksUpserted: [PeerAsk]
    public var asksRemoved: [String]

    public init(
        sessionsUpserted: [PeerSession] = [], sessionsRemoved: [String] = [], asksUpserted: [PeerAsk] = [],
        asksRemoved: [String] = []
    ) {
        self.sessionsUpserted = sessionsUpserted
        self.sessionsRemoved = sessionsRemoved
        self.asksUpserted = asksUpserted
        self.asksRemoved = asksRemoved
    }

    public var isEmpty: Bool {
        sessionsUpserted.isEmpty && sessionsRemoved.isEmpty && asksUpserted.isEmpty && asksRemoved.isEmpty
    }
}

/// How the server answers a request that asked for something.
public struct PeerReply: Codable, Hashable, Sendable {
    public enum Status: String, Codable, Sendable {
        /// It was done: the ask is answered.
        case ok
        /// Somebody answered first (the agent's pane, this Mac, another peer), or the agent stopped waiting.
        case alreadyResolved = "already_resolved"
        /// The peer's level is below what the ask needs (`needs` says what), or the ask cannot be answered by a peer.
        case refused
        /// No open ask has this id.
        case unknownAsk = "unknown_ask"
        /// The request was not understood.
        case error
    }

    public var status: Status
    /// Words for a person, when `status` is not `ok`.
    public var reason: String?
    /// For `refused` by level: the level the ask needs.
    public var needs: PeerLevel?

    public init(_ status: Status, reason: String? = nil, needs: PeerLevel? = nil) {
        self.status = status
        self.reason = reason
        self.needs = needs
    }
}

/// A client's line.
public enum PeerRequest: Hashable, Sendable {
    /// The first line: which protocol the client speaks and the name it goes by. The server learns who the client
    /// is from the tailnet, never from this.
    case hello(id: Int, version: Int, machine: String)
    /// Allow or deny one open ask.
    case approve(id: Int, ask: String, allow: Bool)
    /// A gap in `seq`: send a fresh snapshot.
    case resync(id: Int)
}

/// A server's line.
public enum PeerEvent: Hashable, Sendable {
    /// The answer to `hello`: the server's protocol, its name, and the level this peer has here.
    case hello(id: Int, version: Int, machine: String, level: PeerLevel)
    case snapshot(seq: Int, sessions: [PeerSession], asks: [PeerAsk])
    case diff(seq: Int, PeerDiff)
    /// The answer to a request (`id` echoed).
    case reply(id: Int, PeerReply)
}

private enum Keys: String, CodingKey {
    case type, id, version, machine, level, ask, allow, seq, sessions, asks, diff, reply
}

extension PeerRequest: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let id = try c.decode(Int.self, forKey: .id)
        switch try c.decode(String.self, forKey: .type) {
        case "hello":
            self = try .hello(
                id: id,
                version: c.decode(Int.self, forKey: .version),
                machine: c.decode(String.self, forKey: .machine)
            )
        case "approve":
            self = try .approve(
                id: id,
                ask: c.decode(String.self, forKey: .ask),
                allow: c.decode(Bool.self, forKey: .allow)
            )
        case "resync":
            self = .resync(id: id)
        case let other:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: c,
                debugDescription: "unknown request \"\(other)\""
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch self {
        case let .hello(id, version, machine):
            try c.encode("hello", forKey: .type)
            try c.encode(id, forKey: .id)
            try c.encode(version, forKey: .version)
            try c.encode(machine, forKey: .machine)
        case let .approve(id, ask, allow):
            try c.encode("approve", forKey: .type)
            try c.encode(id, forKey: .id)
            try c.encode(ask, forKey: .ask)
            try c.encode(allow, forKey: .allow)
        case let .resync(id):
            try c.encode("resync", forKey: .type)
            try c.encode(id, forKey: .id)
        }
    }
}

extension PeerEvent: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        switch try c.decode(String.self, forKey: .type) {
        case "hello":
            self = try .hello(
                id: c.decode(Int.self, forKey: .id), version: c.decode(Int.self, forKey: .version),
                machine: c.decode(String.self, forKey: .machine), level: c.decode(PeerLevel.self, forKey: .level)
            )
        case "snapshot":
            self = try .snapshot(
                seq: c.decode(Int.self, forKey: .seq), sessions: c.decode([PeerSession].self, forKey: .sessions),
                asks: c.decode([PeerAsk].self, forKey: .asks)
            )
        case "diff":
            self = try .diff(seq: c.decode(Int.self, forKey: .seq), c.decode(PeerDiff.self, forKey: .diff))
        case "reply":
            self = try .reply(id: c.decode(Int.self, forKey: .id), c.decode(PeerReply.self, forKey: .reply))
        case let other:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "unknown event \"\(other)\"")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch self {
        case let .hello(id, version, machine, level):
            try c.encode("hello", forKey: .type)
            try c.encode(id, forKey: .id)
            try c.encode(version, forKey: .version)
            try c.encode(machine, forKey: .machine)
            try c.encode(level, forKey: .level)
        case let .snapshot(seq, sessions, asks):
            try c.encode("snapshot", forKey: .type)
            try c.encode(seq, forKey: .seq)
            try c.encode(sessions, forKey: .sessions)
            try c.encode(asks, forKey: .asks)
        case let .diff(seq, diff):
            try c.encode("diff", forKey: .type)
            try c.encode(seq, forKey: .seq)
            try c.encode(diff, forKey: .diff)
        case let .reply(id, reply):
            try c.encode("reply", forKey: .type)
            try c.encode(id, forKey: .id)
            try c.encode(reply, forKey: .reply)
        }
    }
}

/// One line each way: JSON, a newline after it.
public enum PeerCoding {
    public static func line(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(value)
        data.append(0x0A)
        return data
    }

    public static func decode<T: Decodable>(_: T.Type, line: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: line)
    }
}
