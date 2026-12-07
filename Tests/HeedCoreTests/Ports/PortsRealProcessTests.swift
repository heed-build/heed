import Foundation
@testable import HeedCore
import Testing

@Suite("Ports: a real process", .serialized)
struct PortsRealProcessTests {
    private static let python = "/usr/bin/python3"

    /// Serves a folder with `python3 -m http.server` as a child that carries a pane's environment, as a dev server
    /// started from a heed pane does, and returns the process, the port it printed and a stream that ends when it has
    /// exited.
    private func serve(folder: URL, environment: [String: String]) throws -> (Process, UInt16, AsyncStream<Void>) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Self.python)
        process.arguments = ["-I", "-u", "-m", "http.server", "0", "--bind", "127.0.0.1", "--directory", folder.path]
        var base = ProcessInfo.processInfo.environment
        base[HeedEnvironment.sessionID] = nil
        base[HeedEnvironment.pane] = nil
        process.environment = base.merging(environment) { _, new in new }
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        let exited = AsyncStream<Void> { continuation in
            process.terminationHandler = { _ in
                continuation.yield()
                continuation.finish()
            }
        }
        try process.run()
        var text = ""
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, !text.contains("port") {
            let chunk = out.fileHandleForReading.availableData
            text += String(decoding: chunk, as: UTF8.self)
        }
        guard let range = text.range(of: #"port (\d+)"#, options: .regularExpression),
              let port = UInt16(text[range].dropFirst(5))
        else { throw CocoaError(.fileReadUnknown) }
        return (process, port, exited)
    }

    @Test("libproc finds a python http.server under a pane, the probe reads its title, and the port goes when it stops")
    func python() async throws {
        try #require(FileManager.default.isExecutableFile(atPath: Self.python))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("heed-ports-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("<title>Real fixture</title>".utf8).write(to: folder.appendingPathComponent("index.html"))
        let session = "session-\(UUID().uuidString)"
        let (process, port, exited) = try serve(
            folder: folder,
            environment: [HeedEnvironment.sessionID: session, HeedEnvironment.pane: "pane-1"]
        )
        defer { if process.isRunning { process.terminate() } }

        let found = PortFinder().scan().filter { $0.session == session }
        let mine = try #require(found.first { $0.port == port })
        #expect(mine.pid == process.processIdentifier)
        #expect(mine.pane == "pane-1")
        #expect(Date().timeIntervalSince(mine.started) < 60)

        let answer = try #require(await PortProbe.patient.answered(host: mine.loopbackHost ?? "127.0.0.1", port: port))
        #expect(answer.kind == .page)
        #expect(answer.title?.display == "Real fixture")

        // Awaited, not waited on: `waitUntilExit` hears of the exit through the run loop of the thread that started the
        // process, and after the awaits above this test resumes on another one, which never does. It hung the whole
        // run.
        process.terminate()
        for await _ in exited {}
        #expect(!PortFinder().scan().contains { $0.session == session })
    }

    @Test("A listener without a pane's environment is not listed")
    func foreign() async throws {
        try #require(FileManager.default.isExecutableFile(atPath: Self.python))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("heed-ports-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let (process, port, _) = try serve(folder: folder, environment: [:])
        defer { process.terminate() }
        #expect(!PortFinder().scan().contains { $0.port == port })
    }
}
