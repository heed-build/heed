import Foundation
@testable import HeedCore
import Network
import Testing

struct EgressProxyTests {
    @Test func theAllowlistMatchesHostAndPortExactly() {
        let list = EgressProxy.Allowlist(["API.anthropic.com", "github.com:22", "localhost:8443"])
        #expect(list.permits(host: "api.anthropic.com", port: 443))
        #expect(!list.permits(host: "api.anthropic.com", port: 80))
        #expect(list.permits(host: "github.com", port: 22))
        #expect(!list.permits(host: "github.com", port: 443))
        #expect(!list.permits(host: "evil.api.anthropic.com", port: 443))
        #expect(!list.permits(host: "api.anthropic.com.evil.com", port: 443))
        #expect(list.permits(host: "LOCALHOST", port: 8443))
    }

    @Test(arguments: [
        (
            "CONNECT api.anthropic.com:443 HTTP/1.1\r\nHost: api.anthropic.com:443",
            EgressProxy.Request.connect(host: "api.anthropic.com", port: 443)
        ),
        ("CONNECT [::1]:8080 HTTP/1.1", .connect(host: "::1", port: 8080)),
        ("CONNECT github.com:22 HTTP/1.0", .connect(host: "github.com", port: 22, version: "1.0")),
        ("GET http://example.com/ HTTP/1.1", .other("GET http://example.com/ HTTP/1.1")),
        ("CONNECT nohost HTTP/1.1", .other("CONNECT nohost HTTP/1.1")),
        ("CONNECT a:0 HTTP/1.1", .other("CONNECT a:0 HTTP/1.1")),
        ("CONNECT a:99999 HTTP/1.1", .other("CONNECT a:99999 HTTP/1.1")),
        ("CONNECT :443 HTTP/1.1", .other("CONNECT :443 HTTP/1.1")),
        ("CONNECT a:443 SMTP", .other("CONNECT a:443 SMTP")),
    ])
    func aRequestLineIsRead(_ row: (String, EgressProxy.Request)) {
        #expect(EgressProxy.Request.parse(row.0) == row.1)
    }

    /// An origin on loopback that answers with a fixed line once connected.
    final class Origin: @unchecked Sendable {
        let listener: NWListener
        let port: Int
        static func start() async throws -> Origin {
            let listener = try NWListener(using: .tcp, on: .any)
            let ready = AsyncStream<NWListener.State>.makeStream()
            listener.stateUpdateHandler = { ready.continuation.yield($0) }
            listener.newConnectionHandler = { connection in
                connection.start(queue: .global())
                connection.receive(minimumIncompleteLength: 1, maximumLength: 100) { data, _, _, _ in
                    guard let data else { return connection.cancel() }
                    connection.send(
                        content: Data("origin got ".utf8) + data,
                        completion: .contentProcessed { _ in connection.cancel() }
                    )
                }
            }
            listener.start(queue: .global())
            for await state in ready.stream {
                if case .ready = state { break }
            }
            return Origin(listener: listener, port: Int(listener.port!.rawValue))
        }

        init(listener: NWListener, port: Int) { self.listener = listener; self.port = port }
    }

    /// Sends bytes to `port` on loopback and returns what comes back until it closes.
    static func exchange(port: Int, send text: String, then follow: String? = nil) async throws -> String {
        let connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: UInt16(port))!, using: .tcp)
        let states = AsyncStream<NWConnection.State>.makeStream()
        connection.stateUpdateHandler = { states.continuation.yield($0) }
        connection.start(queue: .global())
        for await state in states.stream {
            if case .ready = state { break }
            switch state {
            case .failed, .waiting, .cancelled:
                connection.cancel()
                throw CancellationError()
            default: break
            }
        }
        connection.send(content: Data(text.utf8), completion: .contentProcessed { _ in })
        var reply = Data()
        var sentFollow = follow == nil
        while true {
            let chunk: Data? = await withCheckedContinuation { continuation in
                connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { data, _, complete, error in
                    continuation.resume(returning: (error != nil || (data == nil && complete)) ? nil : (data ?? Data()))
                }
            }
            guard let chunk else { break }
            reply.append(chunk)
            if !sentFollow, String(decoding: reply, as: UTF8.self).contains("200 Connection established") {
                sentFollow = true
                connection.send(content: Data((follow ?? "").utf8), completion: .contentProcessed { _ in })
            }
        }
        connection.cancel()
        return String(decoding: reply, as: UTF8.self)
    }

    @Test(.timeLimit(.minutes(1))) func anAllowedHostIsTunnelledAndAnythingElseIsRefusedAndReported() async throws {
        let origin = try await Origin.start()
        defer { origin.listener.cancel() }
        let proxy = try await EgressProxy.start(allow: .init(["127.0.0.1:\(origin.port)"]))
        defer { proxy.stop() }
        let blocked = EgressLog<[String]>([])
        proxy.onBlocked = { what in blocked.update { $0.append(what) } }

        let ok = try await Self.exchange(
            port: proxy.port, send: "CONNECT 127.0.0.1:\(origin.port) HTTP/1.1\r\nHost: x\r\n\r\n", then: "ping"
        )
        // nc's HTTP/1.0 gets an HTTP/1.0 answer.
        let old = try await Self.exchange(
            port: proxy.port, send: "CONNECT 127.0.0.1:\(origin.port) HTTP/1.0\r\n\r\n", then: "ping"
        )
        #expect(old.hasPrefix("HTTP/1.0 200 Connection established"), "\(old)")
        #expect(ok.contains("200 Connection established"), "\(ok)")
        #expect(ok.contains("origin got ping"), "\(ok)")
        #expect(proxy.tunnels == 2)

        let refused = try await Self.exchange(port: proxy.port, send: "CONNECT evil.example.com:443 HTTP/1.1\r\n\r\n")
        #expect(refused.contains("403 Forbidden"), "\(refused)")
        #expect(refused.contains("heed's sandbox does not let this run reach evil.example.com:443"))
        let wrongPort = try await Self.exchange(port: proxy.port, send: "CONNECT 127.0.0.1:1 HTTP/1.1\r\n\r\n")
        #expect(wrongPort.contains("403"))
        let plain = try await Self.exchange(
            port: proxy.port,
            send: "GET http://127.0.0.1:\(origin.port)/ HTTP/1.1\r\n\r\n"
        )
        #expect(plain.contains("405"), "\(plain)")
        #expect(blocked.value == [
            "evil.example.com:443",
            "127.0.0.1:1",
            "GET http://127.0.0.1:\(origin.port)/ HTTP/1.1",
        ])
        #expect(proxy.tunnels == 2, "a refused request opens no tunnel")
    }

    @Test(.timeLimit(.minutes(1))) func stoppingClosesThePort() async throws {
        let proxy = try await EgressProxy.start(allow: .init([]))
        let port = proxy.port
        proxy.stop()
        try await Task.sleep(for: .milliseconds(200))
        await #expect(throws: (any Error).self) { _ = try await Self.exchange(port: port, send: "x") }
    }
}

final class EgressLog<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value { lock.withLock { stored } }
    func update(_ body: (inout Value) -> Void) { lock.withLock { body(&stored) } }
}
