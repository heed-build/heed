import Foundation
@testable import HeedCore
import Testing

/// The ledger keeps the latest entry; its versions keep what it said before. Which writes make one, how they read, and
/// that an old store migrates with its history started.
final class LedgerVersionsTests {
    private let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("heed-ledgerv-\(UUID().uuidString)")
    /// Ten days ago, so what the store writes now (at the clock) comes after what the entries say.
    private let start = Date().addingTimeInterval(-864_000)

    deinit { try? FileManager.default.removeItem(at: root) }

    private func path() throws -> String {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root.appendingPathComponent("heed.sqlite").path
    }

    private func entry(
        _ id: String = "s1", title: String = "Fix anchors", summary: String? = "Anchors are checked.",
        decisions: [String] = [], followUps: [String] = [], trigger: String? = "PR opened", failure: String? = nil,
        source: LedgerEntry.Source? = .model, outcome: String = "PR open"
    ) -> LedgerEntry {
        LedgerEntry(
            id: id, title: title, startedAt: start, outcome: outcome, summary: summary, decisions: decisions,
            followUps: followUps, source: source, trigger: trigger, summarizedAt: start.addingTimeInterval(60),
            failure: failure
        )
    }

    // MARK: What makes a version

    @Test func aFirstSummaryMakesAVersionAndAnIdenticalRewriteDoesNot() {
        let first = entry()
        #expect(LedgerVersioning.shouldWrite(first, after: nil))
        #expect(!LedgerVersioning.shouldWrite(first, after: first))
        // Facts that move on their own are not what a version holds.
        #expect(!LedgerVersioning.shouldWrite(entry(outcome: "merged"), after: first))
    }

    @Test func anyChangeOfTitleSummaryDecisionsOrFollowUpsMakesOne() {
        let first = entry(decisions: ["a"], followUps: ["x"])
        #expect(LedgerVersioning.shouldWrite(
            entry(title: "Fix anchors in redirects", decisions: ["a"], followUps: ["x"]),
            after: first
        ))
        #expect(LedgerVersioning.shouldWrite(
            entry(summary: "Rewritten.", decisions: ["a"], followUps: ["x"]),
            after: first
        ))
        #expect(LedgerVersioning.shouldWrite(entry(decisions: ["a", "b"], followUps: ["x"]), after: first))
        #expect(LedgerVersioning.shouldWrite(entry(decisions: ["a"], followUps: []), after: first))
    }

    @Test func aFailedAttemptOrAnEntryWithNoSummaryNeverMakesOne() {
        #expect(!LedgerVersioning.shouldWrite(entry(failure: "no agent logged in"), after: nil))
        #expect(!LedgerVersioning.shouldWrite(entry(summary: nil), after: nil))
        #expect(!LedgerVersioning.shouldWrite(entry(summary: ""), after: nil))
        // Not even one that carries a changed title with the earlier summary.
        #expect(!LedgerVersioning.shouldWrite(entry(title: "New", failure: "daily cap"), after: entry()))
    }

    @Test func aVersionSaysWhyItWasWritten() {
        let first = entry()
        #expect(LedgerVersioning.trigger(of: first, after: nil) == "PR opened")
        #expect(LedgerVersioning.trigger(of: entry(title: "Renamed", trigger: "PR opened"), after: first) == "renamed")
        #expect(LedgerVersioning.trigger(of: entry(summary: "Mine.", source: .edited), after: first) == "edited")
        #expect(LedgerVersioning
            .trigger(of: entry(summary: "Again.", trigger: "on demand"), after: first) == "on demand")
    }

    @Test func theChangeFromOneVersionToTheNextIsInWords() {
        let before = entry(decisions: ["a", "b"], followUps: ["x"])
        let after = entry(
            title: "Fix anchors in redirects", summary: "Rewritten.", decisions: ["a", "c"], followUps: []
        )
        let change = LedgerVersioning.change(from: before, to: after)
        #expect(change.lines == [
            "Title: Fix anchors → Fix anchors in redirects", "Summary rewritten", "+ Decision: c", "− Decision: b",
            "− Follow-up: x",
        ])
        #expect(LedgerVersioning.change(from: nil, to: after).lines == ["First version"])
        #expect(LedgerVersioning.change(from: before, to: before).lines == ["Nothing that a version holds changed"])
        #expect(LedgerVersioning.count(1) == "1 version" && LedgerVersioning.count(3) == "3 versions")
    }

    // MARK: The store

    @Test func theLogWritesAVersionWithTheEntryAndReadsThemBackOldestFirst() async throws {
        let log = try EventLog(path: path())
        await log.write([.ledger(entry(decisions: ["a"]))])
        await log.write([.ledger(entry(summary: "Second.", decisions: ["a"], trigger: "on demand"))])
        // The same content again, and a failure: nothing piles up.
        await log.write([.ledger(entry(summary: "Second.", decisions: ["a"], trigger: "on demand", outcome: "merged"))])
        await log.write([.ledger(entry(summary: "Second.", decisions: ["a"], failure: "daily cap"))])
        let versions = try await log.ledgerVersions(of: "s1")
        #expect(versions.map(\.entry.summary) == ["Anchors are checked.", "Second."])
        #expect(versions.map(\.trigger) == ["PR opened", "on demand"])
        #expect(try await log.ledgerVersionCounts() == ["s1": 2])
        // The ledger itself is the latest entry, as before.
        let latest = try await log.ledger()
        #expect(latest.count == 1 && latest[0].failure == "daily cap" && latest[0].outcome == "PR open")
        #expect(try await log.ledgerVersions(of: "other").isEmpty)
    }

    @Test func aRenameIsAVersionWithItsTitle() async throws {
        let log = try EventLog(path: path())
        await log.write([.ledger(entry())])
        await log.write([.ledger(entry(title: "Fix anchors in redirects"))])
        let versions = try await log.ledgerVersions(of: "s1")
        #expect(versions.map(\.entry.title) == ["Fix anchors", "Fix anchors in redirects"])
        #expect(versions.last?.trigger == "renamed")
    }

    @Test func versionsSinceATimeAreTheWeeksAndOtherSessionsKeepTheirOwn() async throws {
        let log = try EventLog(path: path())
        await log.write([.ledger(entry("a")), .ledger(entry("b", summary: "B."))])
        let all = try await log.ledgerVersions(since: .distantPast)
        #expect(Set(all.map(\.session)) == ["a", "b"])
        #expect(try await log.ledgerVersions(since: Clock.now.addingTimeInterval(3600)).isEmpty)
    }

    @Test func aStoreFromBeforeMigratesAndItsHistoryStartsFromTheLedger() async throws {
        let file = try path()
        let log = try EventLog(path: file)
        await log.write([
            .ledger(entry("a", summary: "A.")), .ledger(entry("b", summary: nil)),
            .ledger(entry("c", summary: "C.", failure: "daily cap")),
        ])
        // Make it the store of the build before: no versions table, the schema one step back.
        let database = try SQLiteDatabase(path: file)
        let version = try database.query("PRAGMA user_version") { $0[0].int ?? 0 }[0]
        // (Agent plans came after it: their tables go too, and the version steps back past both.)
        for table in ["plan_events", "plan_steps", "plans", "ledger_versions"] {
            try database.run("DROP TABLE \(table)")
        }
        try database.run("PRAGMA user_version = \(version - 2)")
        let reopened = try EventLog(path: file)
        let counts = try await reopened.ledgerVersionCounts()
        // One version for each entry that has a summary; none for the one without.
        #expect(counts == ["a": 1, "c": 1])
        #expect(try await reopened.ledger().count == 3)
        // And a rewrite after the migration adds to it.
        await reopened.write([.ledger(entry("a", summary: "A again."))])
        #expect(try await reopened.ledgerVersions(of: "a").map(\.entry.summary) == ["A.", "A again."])
    }
}
