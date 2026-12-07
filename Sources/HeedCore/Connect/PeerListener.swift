import Foundation
import Network
import Synchronization

/// Connect's socket: TCP on one address, each connection handed to a `PeerService`. It binds to the address it is
/// given and nothing else, so with this Mac's tailnet address it is not reachable from the LAN or the internet.
public final class PeerListener: @unchecked Sendable {
    private let listener: NWListener
    private let requestedPort: UInt16
    private let queue = DispatchQueue(label: "heed.connect", qos: .userInitiated)

    /// Listens on `address` and `port` (0 picks one). Throws when the address cannot be bound.
    public init(address: String, port: UInt16, service: PeerService) throws {
        // Network accepts `100.64.0` (as 100.64.0.0), `0x64.64.0.7` and `100.64.0.07`: only the address written the way
        // it prints is taken, so it never binds an address other than the one it was given.
        guard let ip = IPv4Address(address), address == "\(ip)" else { throw PeerListenerError.notAnAddress(address) }
        requestedPort = port
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(ip), port: NWEndpoint.Port(rawValue: port) ?? .any)
        parameters.allowLocalEndpointReuse = true
        listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [queue] connection in
            let peer = NWPeerConnection(connection, queue: queue)
            Task { await service.serve(peer) }
        }
    }

    /// Starts listening; returns the port once it is bound. Throws when it cannot bind (the address is not this Mac's,
    /// or the network is not up): a listener that is waiting for the network is not listening, and says so.
    public func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { continuation in
            let resumed = Mutex(false)
            let requested = requestedPort
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready:
                    if resumed.withLock({ let was = $0; $0 = true; return !was }) {
                        // Asked for a port, it is that one; asked for any, only the listener knows.
                        let port = requested != 0 ? requested : listener.port?.rawValue ?? 0
                        if port == 0 {
                            continuation.resume(throwing: PeerListenerError.noPort)
                        } else {
                            continuation.resume(returning: port)
                        }
                    }
                case let .failed(error), let .waiting(error):
                    if resumed.withLock({ let was = $0; $0 = true; return !was }) {
                        continuation.resume(throwing: error)
                    }
                case .cancelled:
                    if resumed.withLock({ let was = $0; $0 = true; return !was }) {
                        continuation.resume(throwing: CancellationError())
                    }
                default: break
                }
            }
            listener.start(queue: queue)
        }
    }

    public func stop() {
        listener.cancel()
    }
}

public enum PeerListenerError: Error, Equatable, CustomStringConvertible {
    case notAnAddress(String)
    /// It is listening but cannot say on which port.
    case noPort

    public var description: String {
        switch self {
        case let .notAnAddress(text): "\"\(text)\" is not an IPv4 address Connect can listen on"
        case .noPort: "listening, but the port it got is not known"
        }
    }
}

/// An accepted TCP connection as lines: split on newlines, closed when one grows past `PeerProtocol.maxLine`.
final class NWPeerConnection: PeerConnection, @unchecked Sendable {
    let remoteAddress: String
    let lines: AsyncStream<Data>
    private let connection: NWConnection
    private let continuation: AsyncStream<Data>.Continuation
    private let queue: DispatchQueue
    private var buffer = Data()

    init(_ connection: NWConnection, queue: DispatchQueue) {
        self.connection = connection
        self.queue = queue
        remoteAddress = Self.address(of: connection.endpoint)
        var continuation: AsyncStream<Data>.Continuation!
        lines = AsyncStream(bufferingPolicy: .unbounded) { continuation = $0 }
        self.continuation = continuation
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.continuation.finish()
            default: break
            }
        }
        continuation.onTermination = { [connection] _ in connection.cancel() }
        connection.start(queue: queue)
        receive()
    }

    /// `100.64.0.7` out of `100.64.0.7:51234`, and an IPv6 address without its `%zone`.
    static func address(of endpoint: NWEndpoint) -> String {
        guard case let .hostPort(host, _) = endpoint else { return "" }
        let text = "\(host)"
        return String(text.split(separator: "%", maxSplits: 1).first ?? Substring(text))
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, complete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                buffer.append(data)
                while let newline = buffer.firstIndex(of: 0x0A) {
                    let line = Data(buffer[buffer.startIndex ..< newline])
                    buffer.removeSubrange(buffer.startIndex ... newline)
                    if line.count > PeerProtocol.maxLine { return finish() }
                    if !line.isEmpty { continuation.yield(line) }
                }
                if buffer.count > PeerProtocol.maxLine { return finish() }
            }
            if complete || error != nil { return finish() }
            receive()
        }
    }

    private func finish() {
        continuation.finish()
        connection.cancel()
    }

    func send(_ line: Data) async -> Bool {
        await withCheckedContinuation { continuation in
            connection.send(content: line, completion: .contentProcessed { continuation.resume(returning: $0 == nil) })
        }
    }

    func close() {
        finish()
    }
}
