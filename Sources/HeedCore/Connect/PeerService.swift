import Foundation

/// One connection to a peer: lines in, lines out. The listener's in the app, a fake in tests.
public protocol PeerConnection: Sendable {
    /// The tailnet address on the other end, without a port or zone.
    var remoteAddress: String { get }
    /// Each line the peer sends, without its newline. Ends when the peer leaves, the connection closes, or a line
    /// is longer than `PeerProtocol.maxLine`.
    var lines: AsyncStream<Data> { get }
    /// False when the line did not go.
    func send(_ line: Data) async -> Bool
    func close()
}

/// Serves peers: who may connect, what they see, what they may answer. It owns no sockets; a `PeerConnection` is
/// handed to `serve`, which returns when it ends.
///
/// A connection is admitted from its address before a byte of it is read: the tailnet has to say it is one of your
/// machines and `[peers.*]` has to name it. Its level is read again for every `approve`, so lowering it, or deleting
/// the peer, takes hold at once.
public actor PeerService {
    private struct Subscriber {
        var connection: any PeerConnection
        var peer: String
        var seq: Int
        var sent: PeerState
    }

    private let host: any PeerHost
    private let identifier: any PeerIdentifying
    private let peers: @Sendable () -> [String: PeerConfig]
    private let sleep: @Sendable (Duration) async throws -> Void
    private let record: @Sendable (PeerNote) -> Void
    private let helloTimeout: Duration
    private let maxConnections: Int
    private var subscribers: [UUID: Subscriber] = [:]
    private var live: [UUID: any PeerConnection] = [:]
    private var open = 0

    public init(
        host: any PeerHost, identifier: any PeerIdentifying, peers: @escaping @Sendable () -> [String: PeerConfig],
        helloTimeout: Duration = .seconds(5), maxConnections: Int = 16,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        record: @escaping @Sendable (PeerNote) -> Void = { _ in }
    ) {
        self.host = host
        self.identifier = identifier
        self.peers = peers
        self.helloTimeout = helloTimeout
        self.maxConnections = maxConnections
        self.sleep = sleep
        self.record = record
    }

    /// How many connections are being served.
    public var connections: Int { open }

    /// Serves `connection` until it ends.
    public func serve(_ connection: any PeerConnection) async {
        guard open < maxConnections else { return connection.close() }
        open += 1
        let id = UUID()
        live[id] = connection
        defer {
            open -= 1
            live[id] = nil
        }
        // Before a byte is read: is this one of your machines, and one you listed?
        guard let identity = await identifier.identify(address: connection.remoteAddress) else {
            record(.rejected(address: connection.remoteAddress))
            return connection.close()
        }
        let selfUser = await identifier.selfUser()
        guard let admitted = PeerAccess.admit(identity, selfUser: selfUser, peers: peers()) else {
            record(.rejected(address: connection.remoteAddress))
            return connection.close()
        }
        let name = admitted.name

        // It says hello soon or it goes: closing ends its lines.
        let watchdog = Task { [sleep, helloTimeout] in
            try await sleep(helloTimeout)
            connection.close()
        }
        defer { watchdog.cancel() }
        var greeted = false
        defer {
            subscribers[id] = nil
            connection.close()
            if greeted { record(.left(peer: name)) }
        }
        for await line in connection.lines {
            guard let request = try? PeerCoding.decode(PeerRequest.self, line: line) else {
                _ = await send(
                    .reply(id: 0, PeerReply(.error, reason: "not a request this version knows")),
                    to: connection
                )
                return
            }
            switch request {
            case let .hello(requestID, version, _):
                guard !greeted else {
                    _ = await send(
                        .reply(id: requestID, PeerReply(.error, reason: "already said hello")),
                        to: connection
                    )
                    return
                }
                guard version == PeerProtocol.version else {
                    let reason = "protocol \(version) is not supported, this is \(PeerProtocol.version)"
                    _ = await send(.reply(id: requestID, PeerReply(.error, reason: reason)), to: connection)
                    return
                }
                guard let level = level(of: name) else { return }
                greeted = true
                watchdog.cancel()
                let state = await host.state()
                guard await send(
                    .hello(id: requestID, version: PeerProtocol.version, machine: host.machine, level: level),
                    to: connection
                ), await send(.snapshot(seq: 1, sessions: state.sessions, asks: state.asks), to: connection)
                else { return }
                subscribers[id] = Subscriber(connection: connection, peer: name, seq: 1, sent: state)
                record(.joined(peer: name, level: level))
            case let .approve(requestID, ask, allow):
                guard greeted, let level = level(of: name) else { return }
                let state = await host.state()
                let asked = state.asks.first { $0.id == ask }
                let reply: PeerReply = if let refusal = PeerGate.refusal(level: level, ask: asked) {
                    refusal
                } else {
                    switch await host.answer(ask: ask, allow: allow, by: name) {
                    case .answered: PeerReply(.ok)
                    case .alreadyResolved:
                        PeerReply(.alreadyResolved, reason: "somebody answered first")
                    }
                }
                record(.answered(
                    peer: name, level: level, ask: ask, what: asked.map { "\($0.title) · \($0.subject)" },
                    allow: allow, status: reply.status
                ))
                guard await send(.reply(id: requestID, reply), to: connection) else { return }
                await stateChanged()
            case .resync:
                guard greeted, var subscriber = subscribers[id] else { return }
                let state = await host.state()
                subscriber.seq += 1
                subscriber.sent = state
                subscribers[id] = subscriber
                guard await send(
                    .snapshot(seq: subscriber.seq, sessions: state.sessions, asks: state.asks),
                    to: connection
                )
                else { return }
            }
        }
    }

    /// Connect is stopping: every connection is closed, those still saying hello included.
    public func closeAll() {
        for connection in live.values {
            connection.close()
        }
    }

    /// Something changed on this Mac: every peer that has said hello hears what is different from what it was last
    /// told, if anything is.
    public func stateChanged() async {
        guard !subscribers.isEmpty else { return }
        let state = await host.state()
        for (id, var subscriber) in subscribers {
            // It may have left while this waited on the host.
            guard subscribers[id] != nil else { continue }
            let diff = state.diff(from: subscriber.sent)
            guard !diff.isEmpty else { continue }
            subscriber.seq += 1
            subscriber.sent = state
            subscribers[id] = subscriber
            if await !send(.diff(seq: subscriber.seq, diff), to: subscriber.connection) {
                subscribers[id]?.connection.close()
                subscribers[id] = nil
            }
        }
    }

    /// The level `[peers.<name>]` gives now; nil when the peer is gone from config.
    private func level(of name: String) -> PeerLevel? { peers()[name]?.level }

    private func send(_ event: PeerEvent, to connection: any PeerConnection) async -> Bool {
        guard let line = try? PeerCoding.line(event) else { return false }
        return await connection.send(line)
    }
}
