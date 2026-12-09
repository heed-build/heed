import Foundation
import Network

/// A loopback HTTP proxy that tunnels only to the hosts a run may reach: the one place a sandboxed agent's network is
/// narrowed to names. Seatbelt (`sandbox-exec`) can filter outbound connections by address and port only, and only
/// `*` or `localhost` as the host ("host must be * or localhost in network address", macOS 26), so the profile
/// (`OSSandbox`) allows one loopback port, this one, and nothing else leaves the machine. The agent is started with
/// `HTTPS_PROXY` pointing here; a program that ignores it has no route at all, and DNS is not reachable from inside
/// the sandbox, so a name cannot carry data out either.
///
/// It speaks `CONNECT host:port` and nothing else: a plain `GET http://…` through it is refused, as is a name or
/// port off the list. Every refusal is reported (`onBlocked`) so the run's feed can say what was stopped.
public final class EgressProxy: @unchecked Sendable {
    /// Which `host:port` pairs a run may reach. Entries are `host` (port 443) or `host:port`, lowercase; no wildcards.
    public struct Allowlist: Equatable, Sendable {
        public var entries: [String]

        public init(_ entries: [String]) { self.entries = entries.map { $0.lowercased() } }

        public func permits(host: String, port: Int) -> Bool {
            let host = host.lowercased()
            return entries.contains { entry in
                let parts = entry.split(separator: ":", maxSplits: 1).map(String.init)
                let entryPort = parts.count == 2 ? Int(parts[1]) : 443
                return parts[0] == host && entryPort == port
            }
        }
    }

    /// The first line of a request, read as a proxy reads it.
    public enum Request: Equatable, Sendable {
        case connect(host: String, port: Int, version: String = "1.1")
        /// Anything but `CONNECT host:port HTTP/1.x`.
        case other(String)

        public static func parse(_ head: String) -> Request {
            let line = head.split(separator: "\r\n", maxSplits: 1, omittingEmptySubsequences: false).first
                .map(String.init)
                ?? ""
            let words = line.split(separator: " ").map(String.init)
            guard words.count == 3, words[0] == "CONNECT", words[2].hasPrefix("HTTP/1.") else {
                return .other(String(line.prefix(120)))
            }
            let version = words[2] == "HTTP/1.0" ? "1.0" : "1.1"
            let target = words[1]
            // `[::1]:443` or `host:443`.
            if target.hasPrefix("[") {
                guard let close = target.firstIndex(of: "]") else { return .other(String(line.prefix(120))) }
                let host = String(target[target.index(after: target.startIndex) ..< close])
                let rest = target[target.index(after: close)...]
                guard rest.hasPrefix(":"), let port = Int(rest.dropFirst()), (1 ... 65535).contains(port)
                else { return .other(String(line.prefix(120))) }
                return .connect(host: host, port: port, version: version)
            }
            guard let colon = target.lastIndex(of: ":"), let port = Int(target[target.index(after: colon)...]),
                  (1 ... 65535).contains(port)
            else { return .other(String(line.prefix(120))) }
            let host = String(target[..<colon])
            guard !host.isEmpty, host.unicodeScalars.allSatisfy({ $0.value > 0x20 && $0.value < 0x7F }) else {
                return .other(String(line.prefix(120)))
            }
            return .connect(host: host, port: port, version: version)
        }
    }

    public let port: Int
    private let listener: NWListener
    private let queue = DispatchQueue(label: "heed.egress-proxy", qos: .utility)
    private let allowlist: Allowlist
    private let lock = NSLock()
    private var blockedHandler: (@Sendable (String) -> Void)?
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var stopped = false
    private var _tunnels = 0

    /// Called with `host:port` (or the request line) of every refused request.
    public var onBlocked: (@Sendable (String) -> Void)? {
        get { lock.withLock { blockedHandler } }
        set { lock.withLock { blockedHandler = newValue } }
    }

    /// How many tunnels were opened.
    public var tunnels: Int { lock.withLock { _tunnels } }

    /// Starts listening on 127.0.0.1, a port the system picks. Throws when it cannot.
    public static func start(allow: Allowlist) async throws -> EgressProxy {
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        let listener = try NWListener(using: parameters, on: .any)
        let ready = AsyncStream<NWListener.State>.makeStream()
        listener.stateUpdateHandler = { ready.continuation.yield($0) }
        let queue = DispatchQueue(label: "heed.egress-proxy.listen", qos: .utility)
        // The connection handler is set before the listener starts, and replaced by the proxy that owns it.
        listener.newConnectionHandler = { $0.cancel() }
        listener.start(queue: queue)
        for await state in ready.stream {
            switch state {
            case .ready:
                guard let port = listener.port?.rawValue else { throw EgressError.noPort }
                ready.continuation.finish()
                return EgressProxy(listener: listener, port: Int(port), allow: allow)
            case let .failed(error):
                throw EgressError.failed("\(error)")
            case .cancelled:
                throw EgressError.failed("cancelled")
            default: continue
            }
        }
        throw EgressError.noPort
    }

    public enum EgressError: Error, CustomStringConvertible {
        case noPort
        case failed(String)
        public var description: String {
            switch self {
            case .noPort: "the proxy got no port"
            case let .failed(why): "the proxy could not listen: \(why)"
            }
        }
    }

    private init(listener: NWListener, port: Int, allow: Allowlist) {
        self.listener = listener
        self.port = port
        allowlist = allow
        listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
    }

    public func stop() {
        let open = lock.withLock { () -> [NWConnection] in
            stopped = true
            let all = Array(connections.values)
            connections.removeAll()
            return all
        }
        listener.cancel()
        for connection in open {
            connection.cancel()
        }
    }

    deinit { listener.cancel() }

    // MARK: A connection

    private func track(_ connection: NWConnection) -> Bool {
        lock.withLock {
            guard !stopped else { return false }
            connections[ObjectIdentifier(connection)] = connection
            return true
        }
    }

    private func forget(_ connection: NWConnection) {
        _ = lock.withLock { connections.removeValue(forKey: ObjectIdentifier(connection)) }
        connection.cancel()
    }

    private func accept(_ client: NWConnection) {
        guard track(client) else { return client.cancel() }
        client.stateUpdateHandler = { [weak self, weak client] state in
            if case .failed = state, let client { self?.forget(client) }
        }
        client.start(queue: queue)
        readHead(client, buffered: Data())
    }

    /// Reads up to the end of the request's header (`\r\n\r\n`), at most 8 KB.
    private func readHead(_ client: NWConnection, buffered: Data) {
        client.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, complete, error in
            guard let self else { return }
            var buffer = buffered
            if let data { buffer.append(data) }
            if let end = buffer.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buffer[..<end.lowerBound], as: UTF8.self)
                let rest = Data(buffer[end.upperBound...])
                handle(client, head: head, rest: rest)
            } else if error != nil || complete || buffer.count > 8192 {
                forget(client)
            } else {
                readHead(client, buffered: buffer)
            }
        }
    }

    private func block(_ client: NWConnection, what: String, status: String = "403 Forbidden") {
        onBlocked?(what)
        let body = "heed's sandbox does not let this run reach \(what)\n"
        let reply = "HTTP/1.1 \(status)\r\nContent-Type: text/plain\r\nContent-Length: \(body.utf8.count)\r\n"
            + "Connection: close\r\n\r\n" + body
        client.send(content: Data(reply.utf8), completion: .contentProcessed { [weak self] _ in self?.forget(client) })
    }

    private func handle(_ client: NWConnection, head: String, rest: Data) {
        switch Request.parse(head) {
        case let .other(line):
            block(client, what: line.isEmpty ? "a request that is not CONNECT" : line, status: "405 Method Not Allowed")
        case let .connect(host, port, version):
            guard allowlist.permits(host: host, port: port) else { return block(client, what: "\(host):\(port)") }
            guard let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else { return block(
                client,
                what: "\(host):\(port)"
            ) }
            let upstream = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
            guard track(upstream) else { return forget(client) }
            upstream.stateUpdateHandler = { [weak self, weak upstream, weak client] state in
                guard let self, let upstream, let client else { return }
                switch state {
                case .ready:
                    lock.withLock { _tunnels += 1 }
                    // The version matters: macOS's `nc -X connect` (what ssh pushes through) asks with HTTP/1.0 and
                    // refuses an HTTP/1.1 answer; the words are the ones a Squid uses.
                    client.send(
                        content: Data("HTTP/\(version) 200 Connection established\r\n\r\n".utf8),
                        completion: .contentProcessed { [weak self] error in
                            guard let self else { return }
                            if error != nil { forget(client); forget(upstream); return }
                            if !rest.isEmpty { upstream.send(content: rest, completion: .contentProcessed { _ in }) }
                            pump(from: client, to: upstream)
                            pump(from: upstream, to: client)
                        }
                    )
                case .failed, .cancelled:
                    forget(client)
                    forget(upstream)
                default: break
                }
            }
            upstream.start(queue: queue)
        }
    }

    /// Copies bytes one way until either end closes, then closes both.
    private func pump(from source: NWConnection, to sink: NWConnection) {
        source.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, complete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                sink.send(content: data, completion: .contentProcessed { [weak self] sendError in
                    if sendError != nil { self?.forget(source); self?.forget(sink) } else {
                        if complete || error != nil { self?.forget(source); self?.forget(sink) } else {
                            self?.pump(from: source, to: sink)
                        }
                    }
                })
            } else {
                forget(source)
                forget(sink)
            }
        }
    }
}
