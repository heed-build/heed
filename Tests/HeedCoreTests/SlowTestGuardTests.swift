import Foundation
import Testing

/// `scripts/slow-tests.sh` fails a test run when one test ran over the budget, reading the event stream
/// `swift test --event-stream-output-path` writes. Its streams here are made by hand.
struct SlowTestGuardTests {
    private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    private func event(_ kind: String, _ id: String, at time: Double) -> String {
        #"{"kind":"event","payload":{"instant":{"absolute":1,"since1970":\#(time)},"kind":"\#(kind)","messages":[],"testID":"\#(id)"},"version":"6.4.0"}"#
    }

    private func id(_ name: String) -> String { "HeedCoreTests.\(name)/F.swift:1:6" }

    /// Each test as (name, seconds), started at 1000 and ended after its seconds.
    private func stream(_ tests: [(String, Double)]) -> String {
        tests.flatMap { name, seconds in
            [event("testStarted", id(name), at: 1000), event("testEnded", id(name), at: 1000 + seconds)]
        }.joined(separator: "\n") + "\n"
    }

    private func run(
        _ stream: String,
        allow: String? = nil,
        budget: String? = nil,
        candidates: Bool = false
    ) throws -> (status: Int32, out: String) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("heed-slow-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let events = folder.appendingPathComponent("events.jsonl")
        try Data(stream.utf8).write(to: events)
        var arguments = [root.appendingPathComponent("scripts/slow-tests.sh").path, events.path]
        if candidates { arguments.insert("--candidates", at: 1) }
        if let allow {
            let file = folder.appendingPathComponent("allow")
            try Data(allow.utf8).write(to: file)
            arguments.append(file.path)
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        environment["HEED_TEST_BUDGET"] = budget
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    @Test func aTwelveSecondTestFailsTheRunAndIsNamed() throws {
        let result = try run(stream([("SuiteA/quick()", 0.2), ("SuiteA/slow()", 12.0)]))
        #expect(result.status == 1)
        #expect(result.out.contains("SLOW TEST: SuiteA/slow() took 12.0 s, the budget is 10 s"))
        #expect(!result.out.contains("SLOW TEST: SuiteA/quick()"))
    }

    @Test func aThreeSecondTestPasses() throws {
        let result = try run(stream([("SuiteA/three()", 3.0), ("SuiteA/ten()", 10.0)]))
        #expect(result.status == 0)
        #expect(result.out.contains("SuiteA/three()"))
        #expect(!result.out.contains("SLOW TEST"))
    }

    @Test func anAllowlistedSlowTestPassesWithItsReason() throws {
        let allow = "# why\nSuiteA/slow() | waits on the real clock\n"
        let result = try run(stream([("SuiteA/slow()", 12.0)]), allow: allow)
        #expect(result.status == 0)
        #expect(result.out.contains("slow but allowed: SuiteA/slow() (12.0 s)"))
    }

    @Test func anAllowlistLineWithoutAReasonAllowsNothing() throws {
        let result = try run(stream([("SuiteA/slow()", 12.0)]), allow: "SuiteA/slow()\nSuiteA/slow() | \n")
        #expect(result.status == 1)
    }

    @Test func theAllowlistNamesATestExactly() throws {
        let result = try run(stream([("SuiteA/slowOther()", 12.0)]), allow: "SuiteA/slow() | a reason\n")
        #expect(result.status == 1)
        let longer = try run(stream([("SuiteA/slow()", 12.0)]), allow: "SuiteA/slow()2 | a reason\n")
        #expect(longer.status == 1)
    }

    @Test func theBudgetComesFromTheEnvironment() throws {
        let tests = [("SuiteA/four()", 4.0)]
        #expect(try run(stream(tests), budget: "3").status == 1)
        #expect(try run(stream(tests), budget: "5").status == 0)
    }

    @Test func aParameterizedTestSpansItsFirstStartToItsLastEnd() throws {
        let name = id("SuiteA/cases(_:)")
        let lines = [
            event("testStarted", name, at: 1000),
            event("testStarted", name, at: 1001),
            event("testEnded", name, at: 1006),
            event("testEnded", name, at: 1013),
        ]
        let result = try run(lines.joined(separator: "\n"))
        #expect(result.status == 1)
        #expect(result.out.contains("SuiteA/cases(_:) took 13.0 s"))
    }

    /// A parameterized test is started (queued) long before its first case runs; the wait is not the test's.
    @Test func aParameterizedTestIsTimedFromItsFirstCaseNotFromBeingQueued() throws {
        let name = id("SuiteA/cases(_:)")
        let lines = [
            event("testStarted", name, at: 1000),
            event("testCaseStarted", name, at: 1040),
            event("testEnded", name, at: 1043),
        ]
        let result = try run(lines.joined(separator: "\n"))
        #expect(result.status == 0)
        #expect(result.out.contains("3.00 s  SuiteA/cases(_:)"))
    }

    @Test func suitesAndTestsThatNeverEndAreNotTimed() throws {
        let lines = [
            event("testStarted", "HeedCoreTests.SuiteA", at: 1000),
            event("testEnded", "HeedCoreTests.SuiteA", at: 1500),
            event("testStarted", id("SuiteA/hung()"), at: 1000),
        ]
        let result = try run(lines.joined(separator: "\n"))
        #expect(result.status == 0)
    }

    @Test func theSlowestFiveAreAlwaysListed() throws {
        let result = try run(stream((1 ... 7).map { ("SuiteA/t\($0)()", Double($0) / 10) }))
        #expect(result.status == 0)
        #expect(result.out.contains("SuiteA/t7()"))
        #expect(result.out.contains("SuiteA/t3()"))
        #expect(!result.out.contains("SuiteA/t2()"))
    }

    @Test func theSuspectsAreFilterRegexesForTheTestsOverTheBudgetThatAreNotAllowed() throws {
        let tests = [
            ("SuiteA/quick()", 0.5),
            ("SuiteA/slow()", 12.0),
            ("SuiteB/cases(_:)", 11.0),
            ("SuiteC/waits()", 30.0),
        ]
        let result = try run(stream(tests), allow: "SuiteC/waits() | a reason\n", candidates: true)
        #expect(result.status == 0)
        #expect(Set(result.out.split(separator: "\n")) == [#"SuiteA/slow\(\)"#, #"SuiteB/cases\(_:\)"#])
    }

    @Test func noSuspectsPrintsNothing() throws {
        let result = try run(stream([("SuiteA/quick()", 0.5)]), candidates: true)
        #expect(result.status == 0)
        #expect(result.out.isEmpty)
    }

    @Test func aMissingStreamIsAnError() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [root.appendingPathComponent("scripts/slow-tests.sh").path, "/nonexistent/events.jsonl"]
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 2)
    }
}
