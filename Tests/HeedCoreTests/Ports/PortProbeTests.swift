import Darwin
import Foundation
@testable import HeedCore
import ImageIO
import Testing

/// A tiny HTTP server on a loopback port: replies from a table of path to raw response, and records requests.
final class LocalServer: @unchecked Sendable {
    let port: UInt16
    private let fd: Int32
    private let lock = NSLock()
    private var stopped = false
    private var seen: [String] = []
    private let routes: @Sendable (String, UInt16) -> Data

    var requests: [String] { lock.withLock { seen } }

    init(routes: @escaping @Sendable (_ path: String, _ port: UInt16) -> Data) throws {
        self.routes = routes
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        self.fd = fd
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(
                fd,
                $0,
                socklen_t(MemoryLayout<sockaddr_in>.size)
            ) }
        }
        guard bound == 0, listen(fd, 16) == 0 else { throw POSIXError(.EADDRINUSE) }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = getsockname(fd, $0, &length) }
        }
        port = UInt16(bigEndian: address.sin_port)
        let thread = Thread { [self] in serve() }
        thread.start()
    }

    deinit { stop() }

    /// How many times the listening descriptor was closed: once, however many times `stop` is called.
    var closures: Int { lock.withLock { closed } }
    private var closed = 0

    /// Closes the listening socket once. A second `close` of the same number (a test's `defer { stop() }` and then this
    /// object's `deinit`) closes whatever another test opened under that number in between: the "Bad file descriptor"
    /// a `git` spawn failed with, a probe's server that stopped answering, an agent's stdin that took a write.
    func stop() {
        let first = lock.withLock { () -> Bool in
            defer { stopped = true }
            return !stopped
        }
        guard first else { return }
        shutdown(fd, SHUT_RDWR)
        close(fd)
        lock.withLock { closed += 1 }
    }

    private func serve() {
        // Not once stopped: the descriptor number may be someone else's by then.
        while !lock.withLock({ stopped }) {
            let client = accept(fd, nil, nil)
            if client < 0 || lock.withLock({ stopped }) { return }
            var buffer = [UInt8](repeating: 0, count: 8192)
            let count = read(client, &buffer, buffer.count)
            let head = String(decoding: buffer.prefix(max(count, 0)), as: UTF8.self)
            let path = head.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
            lock.withLock { seen.append(head) }
            let reply = routes(path, port)
            reply.withUnsafeBytes { _ = write(client, $0.baseAddress, reply.count) }
            close(client)
        }
    }

    static func response(_ status: String, type: String, body: Data, extra: String = "") -> Data {
        Data(
            "HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\n\(extra)Connection: close\r\n\r\n"
                .utf8
        ) + body
    }
}

@Suite("Ports: probing a local server", .serialized)
struct PortProbeTests {
    @Test("A page answers with status, title and favicon; a cookie it sets is not kept")
    func page() async throws {
        let icon = try PNGMaker.png(side: 16)
        let server = try LocalServer { path, _ in
            switch path {
            case "/": LocalServer.response(
                    "200 OK",
                    type: "text/html; charset=utf-8",
                    body: Data("<title>Fixture app</title><link rel=icon href=/i.png>".utf8),
                    extra: "Set-Cookie: a=1\r\n"
                )
            case "/i.png": LocalServer.response("200 OK", type: "image/png", body: icon)
            default: LocalServer.response("404 Not Found", type: "text/plain", body: Data())
            }
        }
        defer { server.stop() }
        let probe = PortProbe.patient
        let answer = try #require(await probe.answered(host: "127.0.0.1", port: server.port))
        #expect(answer.kind == .page)
        #expect(answer.status == 200)
        #expect(answer.title?.display == "Fixture app")
        #expect(answer.favicon != nil)
        _ = await probe.probe(host: "127.0.0.1", port: server.port)
        #expect(!server.requests.contains { $0.lowercased().contains("cookie:") })
    }

    @Test("A JSON endpoint is an API, with no title, and /favicon.ico is not tried for it")
    func api() async throws {
        let server = try LocalServer { _, _ in LocalServer.response(
            "200 OK",
            type: "application/json",
            body: Data("{}".utf8)
        ) }
        defer { server.stop() }
        let answer = try #require(await PortProbe.patient.answered(host: "127.0.0.1", port: server.port))
        #expect(answer.kind == .api)
        #expect(answer.title == nil)
        #expect(!server.requests.contains { $0.contains("favicon.ico") })
    }

    @Test("An icon link off the page's host or port is never fetched")
    func iconOffHost() async throws {
        let other = try LocalServer { _, _ in LocalServer.response(
            "200 OK",
            type: "image/png",
            body: (try? PNGMaker.png(side: 16)) ?? Data()
        ) }
        defer { other.stop() }
        let server = try LocalServer { path, _ in
            path == "/" ? LocalServer.response(
                "200 OK",
                type: "text/html",
                body: Data("<title>t</title><link rel=icon href='http://127.0.0.1:\(other.port)/x.png'>".utf8)
            )
                : LocalServer.response("404 Not Found", type: "text/plain", body: Data())
        }
        defer { server.stop() }
        let answer = try #require(await PortProbe.patient.answered(host: "127.0.0.1", port: server.port))
        #expect(answer.favicon == nil)
        #expect(other.requests.isEmpty)
    }

    @Test("A redirect to another port is not followed; the redirect is the answer")
    func redirectOffHost() async throws {
        let target = try LocalServer { _, _ in LocalServer.response(
            "200 OK",
            type: "text/html",
            body: Data("<title>elsewhere</title>".utf8)
        ) }
        defer { target.stop() }
        let server = try LocalServer { _, _ in
            LocalServer.response(
                "302 Found",
                type: "text/plain",
                body: Data(),
                extra: "Location: http://127.0.0.1:\(target.port)/\r\n"
            )
        }
        defer { server.stop() }
        let answer = try #require(await PortProbe.patient.answered(host: "127.0.0.1", port: server.port))
        #expect(answer.status == 302)
        #expect(answer.title == nil)
        #expect(target.requests.isEmpty)
    }

    @Test("A redirect on the same host and port is followed")
    func redirectSame() async throws {
        let server = try LocalServer { path, _ in
            path == "/" ? LocalServer.response(
                "302 Found",
                type: "text/plain",
                body: Data(),
                extra: "Location: /home\r\n"
            )
                : LocalServer.response("200 OK", type: "text/html", body: Data("<title>Home</title>".utf8))
        }
        defer { server.stop() }
        let answer = try #require(await PortProbe.patient.answered(host: "127.0.0.1", port: server.port))
        #expect(answer.status == 200)
        #expect(answer.title?.display == "Home")
    }

    @Test("A huge body is cut, and a port that does not speak HTTP gives nothing")
    func capsAndSilence() async throws {
        let big = Data("<title>Big</title>".utf8) + Data(repeating: 0x61, count: 4 * 1024 * 1024)
        let server = try LocalServer { _, _ in LocalServer.response("200 OK", type: "text/html", body: big) }
        defer { server.stop() }
        let answer = try #require(await PortProbe.patient.answered(host: "127.0.0.1", port: server.port))
        #expect(answer.title?.display == "Big")
        let silent = try LocalServer { _, _ in Data("not http at all\r\n".utf8) }
        defer { silent.stop() }
        #expect(await PortProbe.patient.probe(host: "127.0.0.1", port: silent.port) == nil)
    }

    @Test("Stopping a server twice closes its socket once")
    func stopIsIdempotent() throws {
        let server = try LocalServer { _, _ in Data() }
        server.stop()
        server.stop()
        #expect(server.closures == 1)
    }

    @Test("The production timeout is one second")
    func productionTimeout() {
        #expect(LoopbackFetcher().timeout == 1)
    }

    @Test("A host that is not loopback is refused before any request")
    func notLoopback() async {
        #expect(await PortProbe.patient.probe(host: "example.com", port: 80) == nil)
        #expect(await LoopbackFetcher().get(URL(string: "http://192.168.1.1/")!, maxBytes: 10) == nil)
    }
}

extension PortProbe {
    /// The real fetcher with a timeout that a loaded runner does not miss; production uses one second.
    static let patient = PortProbe(fetcher: LoopbackFetcher(timeout: 8))

    /// Probes until something answers or ten seconds pass: the server may still be starting.
    func answered(host: String, port: UInt16) async -> PortAnswer? {
        let deadline = Date().addingTimeInterval(10)
        while true {
            if let answer = await probe(host: host, port: port) { return answer }
            if Date() > deadline { return nil }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}

enum PNGMaker {
    static func png(side: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 0, green: 0.5, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }
}
