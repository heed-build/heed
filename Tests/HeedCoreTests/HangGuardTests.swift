import Foundation
import Testing

/// A run that hangs is a named failure: `scripts/limited.sh` kills a command at its limit and `scripts/test.sh` names
/// the
/// tests that started and never finished. The `swift` here is a script on the PATH, so no real run is touched.
struct HangGuardTests {
    private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("heed-hang-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func run(
        _ arguments: [String],
        environment: [String: String] = [:]
    ) throws -> (status: Int32, out: String, seconds: Double) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let started = Date()
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self), Date().timeIntervalSince(started))
    }

    private var limited: String { root.appendingPathComponent("scripts/limited.sh").path }

    @Test func aCommandWithinItsLimitKeepsItsStatus() throws {
        #expect(try run([limited, "20", "bash", "-c", "echo hi; exit 3"]).status == 3)
        #expect(try run([limited, "20", "true"]).status == 0)
    }

    @Test func aCommandOverItsLimitIsKilledAndSays124() throws {
        let result = try run([limited, "1", "sleep", "60"])
        #expect(result.status == 124)
        #expect(result.seconds < 30)
    }

    @Test func whatTheCommandStartedInAnotherSessionIsKilledToo() throws {
        let marker = "heed-hang-marker-\(UUID().uuidString)"
        let script = "perl -e 'use POSIX; setsid(); exec q(sleep), q(\(Int.random(in: 200 ... 900)).\(marker.count))' >/dev/null 2>&1 & wait"
        let result = try run([limited, "1", "bash", "-c", script])
        #expect(result.status == 124)
        let left = try run(["-c", "ps -axo command= | grep -c '[s]leep .*\\.\(marker.count)$' || true"])
        // Another test may run a sleep of its own: only a leftover of this one counts, which is the one with this tail.
        #expect(left.out.trimmingCharacters(in: .whitespacesAndNewlines) == "0", "left: \(left.out)")
    }

    @Test func theTestsThatStartedAndNeverEndedAreNamed() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let events = dir.appendingPathComponent("events.jsonl")
        func line(_ kind: String, _ id: String) -> String {
            #"{"kind":"event","payload":{"instant":{"absolute":1,"since1970":5},"kind":"\#(kind)","testID":"\#(id)"}}"#
        }
        let text = [
            line("testStarted", "M.Suite"),
            line("testStarted", "M.Suite/done()/F.swift:1:2"),
            line("testStarted", "M.Suite/stuck()/F.swift:3:4"),
            line("testEnded", "M.Suite/done()/F.swift:1:2"),
            #"{"kind":"event","payl"#,
        ].joined(separator: "\n")
        try Data(text.utf8).write(to: events)
        let result = try run([root.appendingPathComponent("scripts/slow-tests.sh").path, "--hung", events.path])
        #expect(result.status == 0)
        #expect(result.out == "Suite/stuck()\n")
    }

    /// A `swift` that starts a test and never finishes it: the run fails at its limit and names the test.
    @Test func aRunThatHangsFailsAndNamesTheTest() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let bin = dir.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let fake = bin.appendingPathComponent("swift")
        try Data(#"""
        #!/bin/bash
        while [ "$#" -gt 0 ]; do
          if [ "$1" = "--event-stream-output-path" ]; then out=$2; fi
          shift
        done
        echo '{"kind":"event","payload":{"instant":{"absolute":1,"since1970":5},"kind":"testStarted","testID":"M.HungSuite/neverEnds()/F.swift:1:2"}}' >"$out"
        sleep 600
        """#.utf8).write(to: fake)
        chmod(fake.path, 0o755)
        let result = try run(
            [root.appendingPathComponent("scripts/test.sh").path, "--skip-build"],
            environment: [
                "PATH": bin.path + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"),
                "HEED_TEST_LIMIT": "5",
                "HEED_TEST_OUT": dir.path,
            ]
        )
        #expect(result.status == 1)
        #expect(result.out.contains("HANG: HungSuite/neverEnds() started and never finished"))
        #expect(result.seconds < 60)
    }

    /// Thousands of slow suspects make one rerun with one filter, the slowest 400, and the rerun's verdict decides.
    @Test func manySuspectsAreRerunAsOneFilterOfAtMost400() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let bin = dir.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let fake = bin.appendingPathComponent("swift")
        try Data(#"""
        #!/bin/bash
        echo "$@" >>"$FAKE_LOG"
        while [ "$#" -gt 0 ]; do
          if [ "$1" = "--event-stream-output-path" ]; then out=$2; fi
          shift
        done
        : >"$out"
        awk 'BEGIN { for (i = 1; i <= 1500; i++) {
          id = "M.Suite/aTestWithAnAwfullyLongNameSoThatThePipeBetweenTheStepsHoldsMoreThanItsBuffer" i "()/F.swift:1:2"
          printf "{\"kind\":\"event\",\"payload\":{\"instant\":{\"since1970\":1000},\"kind\":\"testStarted\",\"testID\":\"%s\"}}\n", id
          printf "{\"kind\":\"event\",\"payload\":{\"instant\":{\"since1970\":%d},\"kind\":\"testEnded\",\"testID\":\"%s\"}}\n", 1011 + i % 5, id
        } }' >>"$out"
        """#.utf8).write(to: fake)
        chmod(fake.path, 0o755)
        let log = dir.appendingPathComponent("calls.log")
        let result = try run(
            [root.appendingPathComponent("scripts/test.sh").path, "--skip-build"],
            environment: [
                "PATH": bin.path + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"),
                "HEED_TEST_OUT": dir.path,
                "FAKE_LOG": log.path,
            ]
        )
        let calls = try String(contentsOf: log, encoding: .utf8).split(separator: "\n")
        #expect(calls.count == 2)
        #expect(calls.last?.contains("--no-parallel") == true)
        #expect(calls.last?.components(separatedBy: "--filter").count == 2)
        #expect(calls.last?.count(where: { $0 == "|" }) == 399)
        #expect(result.out.contains("running the slowest 400 again"))
        #expect(result.out.contains("SLOW TEST: Suite/aTestWith"))
        #expect(result.status == 1)
    }

    /// A run that finishes names nothing.
    @Test func aRunThatFinishesIsNotAHang() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let bin = dir.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let fake = bin.appendingPathComponent("swift")
        try Data("#!/bin/bash\nexit 0\n".utf8).write(to: fake)
        chmod(fake.path, 0o755)
        let result = try run(
            [root.appendingPathComponent("scripts/test.sh").path, "--skip-build"],
            environment: [
                "PATH": bin.path + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"),
                "HEED_TEST_OUT": dir.path,
            ]
        )
        #expect(result.status == 0)
        #expect(!result.out.contains("HANG"))
    }
}
