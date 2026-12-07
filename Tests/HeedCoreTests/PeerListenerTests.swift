import Foundation
@testable import HeedCore
import Network
import Synchronization
import Testing

/// The real socket, on loopback: a TCP client against `PeerListener`, with a fake tailnet that knows 127.0.0.1.
struct PeerListenerTests {
    /// A TCP client that reads whole lines.
    final class LineClient: @unchecked Sendable {
        private let connection: NWConnection
        private var buffer = Data()
        private let queue = DispatchQueue(label: "heed.test.client")

        init(port: UInt16) {
            connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        }

        /// Connects; the state it settled in (anything but `.ready` means it did not).
        func start() async -> String {
            await withCheckedContinuation { continuation in
                let once = Mutex(false)
                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready, .waiting, .failed, .cancelled:
                        if once.withLock({ let was = $0; $0 = true; return !was }) {
                            continuation.resume(returning: "\(state)")
                        }
                    default: break
                    }
                }
                connection.start(queue: queue)
            }
        }

        func send(_ data: Data) async {
            await withCheckedContinuation { continuation in
                connection.send(content: data, completion: .contentProcessed { _ in continuation.resume() })
            }
        }

        func send(_ request: PeerRequest) async {
            await send((try? PeerCoding.line(request)) ?? Data())
        }

        /// The next line the server sent, or nil when it closed the connection.
        func next() async -> PeerEvent? {
            while true {
                if let newline = buffer.firstIndex(of: 0x0A) {
                    let line = Data(buffer[buffer.startIndex ..< newline])
                    buffer.removeSubrange(buffer.startIndex ... newline)
                    return try? PeerCoding.decode(PeerEvent.self, line: line)
                }
                let chunk: Data? = await withCheckedContinuation { continuation in
                    connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, complete, error in
                        continuation
                            .resume(returning: (complete || error != nil) && (data ?? Data()).isEmpty ? nil : data)
                    }
                }
                guard let chunk else { return nil }
                buffer.append(chunk)
            }
        }

        func close() { connection.cancel() }
    }

    private static let mini = PeerIdentity(machine: "mini", dnsName: "mini.example-tailnet.ts.net", userID: 1001)
    private static let epoch = Date(timeIntervalSince1970: 0)

    /// A port nothing is listening on right now, found by binding port 0 and letting go of it: the tests name their
    /// port
    /// instead of asking the listener, because what a listener reports for port 0 differs between macOS versions.
    private static func freePort() throws -> UInt16 {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(descriptor) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = 0
        let size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, size) }
        }
        var length = size
        let named = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) }
        }
        guard bound == 0, named == 0 else { throw PeerListenerError.noPort }
        return UInt16(bigEndian: address.sin_port)
    }

    /// A client connected to `port`; nil, with the reason recorded, when it could not connect in time.
    private func connect(
        _ port: UInt16, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws -> LineClient? {
        let client = LineClient(port: port)
        let state = try await finished(Task<String, any Error> { await client.start() }, sourceLocation: sourceLocation)
        guard state == "ready" else {
            Issue.record("the client did not connect: \(state)", sourceLocation: sourceLocation)
            client.close()
            return nil
        }
        return client
    }

    private func listen(
        who: [String: PeerIdentity], host: PeerServiceTests.FakeHost = PeerServiceTests.FakeHost()
    ) async throws -> (PeerListener, UInt16, PeerServiceTests.FakeHost) {
        let service = PeerService(
            host: host, identifier: PeerServiceTests.FakeTailnet(who: who),
            peers: { ["mini": PeerConfig(name: "mini", level: .approveEdits)] }
        )
        let listener = try PeerListener(address: "127.0.0.1", port: Self.freePort(), service: service)
        let port = try await finished(Task<UInt16, any Error> { try await listener.start() })
        return (listener, port, host)
    }

    @Test func aPeerTalksToTheRealSocket() async throws {
        let host = PeerServiceTests.FakeHost()
        host.current = PeerState(asks: [PeerAsk(
            id: "a1", session: "s1", tool: "Edit", title: "Edit a file", subject: "x", needs: .approveEdits,
            askedAt: Self.epoch
        )])
        let (listener, port, _) = try await listen(who: ["127.0.0.1": Self.mini], host: host)
        defer { listener.stop() }
        #expect(port != 0)
        guard let client = try await connect(port) else { return }
        defer { client.close() }
        await client.send(.hello(id: 1, version: PeerProtocol.version, machine: "mini"))
        let greeting = try await finished(Task<PeerEvent?, any Error> { await client.next() })
        #expect(greeting == .hello(id: 1, version: 1, machine: "laptop", level: .approveEdits))
        let snapshot = try await finished(Task<PeerEvent?, any Error> { await client.next() })
        guard case let .snapshot(1, _, asks)? = snapshot
        else {
            Issue.record("no snapshot: \(String(describing: snapshot))")
            return
        }
        #expect(asks.map(\.id) == ["a1"])
        await client.send(.approve(id: 2, ask: "a1", allow: true))
        let reply = try await finished(Task<PeerEvent?, any Error> { await client.next() })
        #expect(reply == .reply(id: 2, PeerReply(.ok)))
        #expect(host.answered.map(\.ask) == ["a1"])
    }

    @Test func anAddressTheTailnetDoesNotKnowIsClosedAndToldNothing() async throws {
        let (listener, port, host) = try await listen(who: [:])
        defer { listener.stop() }
        guard let client = try await connect(port) else { return }
        defer { client.close() }
        await client.send(.hello(id: 1, version: 1, machine: "mini"))
        let heard = try await finished(Task<PeerEvent?, any Error> { await client.next() })
        #expect(heard == nil)
        #expect(host.answered.isEmpty)
    }

    @Test func aLineLongerThanTheLimitClosesTheConnection() async throws {
        let (listener, port, _) = try await listen(who: ["127.0.0.1": Self.mini])
        defer { listener.stop() }
        guard let client = try await connect(port) else { return }
        defer { client.close() }
        // Past hello, so only the limit can close it: the hello timeout is no longer running.
        await client.send(.hello(id: 1, version: PeerProtocol.version, machine: "mini"))
        for _ in 0 ..< 2 {
            let line = try await finished(Task<PeerEvent?, any Error> { await client.next() })
            #expect(line != nil)
        }
        await client.send(Data(repeating: UInt8(ascii: "x"), count: PeerProtocol.maxLine + 10))
        let heard = try await finished(Task<PeerEvent?, any Error> { await client.next() })
        #expect(heard == nil)
    }

    @Test func connectOnlyListensOnAnIPv4AddressItIsGiven() throws {
        let service = PeerService(
            host: PeerServiceTests.FakeHost(), identifier: PeerServiceTests.FakeTailnet(who: [:]), peers: { [:] }
        )
        for bad in [
            "", "localhost", "::1", "100.64.0", "not an address", "0.0.0.0/0", "0x64.64.0.7", "100.64.0.07",
            " 100.64.0.7",
            "100.64.0.7 ",
        ] {
            #expect(throws: PeerListenerError.self, "\(bad)") {
                _ = try PeerListener(address: bad, port: 0, service: service)
            }
        }
    }

    @Test func theRemoteAddressIsTheBareAddressWithoutPortOrZone() {
        let v4 = NWEndpoint.hostPort(host: .ipv4(IPv4Address("100.64.0.7")!), port: 51234)
        #expect(NWPeerConnection.address(of: v4) == "100.64.0.7")
        let v6 = NWEndpoint.hostPort(host: .ipv6(IPv6Address("fd7a:115c:a1e0::7%utun4")!), port: 1)
        #expect(NWPeerConnection.address(of: v6) == "fd7a:115c:a1e0::7")
        #expect(NWPeerConnection
            .address(of: .service(name: "x", type: "_y._tcp", domain: "local", interface: nil)) == "")
    }
}
