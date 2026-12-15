import Foundation
@testable import HeedCore
import Testing

/// `goal.delete`: an archived goal goes for good, with its rows and its folder, and what was on it is left unassigned.
struct GoalDeleteTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func make() throws -> (GoalOps, URL, String) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("heed-delete-\(UUID().uuidString)")
        let path = dir.appendingPathComponent("goals.sqlite").path
        let ops = try GoalOps(path: path, files: GoalFiles(root: dir.appendingPathComponent("goals")))
        return (ops, dir, path)
    }

    private func rows(_ path: String, _ table: String) throws -> Int {
        try SQLiteDatabase(path: path).scalar("SELECT COUNT(*) FROM \(table)")?.int ?? -1
    }

    @Test func aGoalThatIsNotArchivedIsNeverDeleted() async throws {
        let (ops, dir, _) = try make()
        defer { try? FileManager.default.removeItem(at: dir) }
        let goal = try await ops.create(title: "Still going", statement: "x", now: now)
        await #expect(throws: GoalOpError.notArchived("Still going")) { try await ops.delete(goal: goal.id) }
        #expect(try await ops.snapshot().goal(goal.id) != nil)
        #expect(FileManager.default.fileExists(atPath: ops.files.doc(goal.id).path))
        // Done is not archived either.
        try await ops.setStatus(goal: goal.id, .done, now: now)
        await #expect(throws: GoalOpError.notArchived("Still going")) { try await ops.delete(goal: goal.id) }
        let facts = try await ops.deletion(of: goal.id)
        #expect(!facts.allowed)
    }

    @Test func anArchivedGoalGoesWithEverythingButWhatWasOnItSurvivesUnassigned() async throws {
        let (ops, dir, path) = try make()
        defer { try? FileManager.default.removeItem(at: dir) }
        let keep = try await ops.create(title: "Keep me", statement: "stays", now: now)
        let goal = try await ops.create(title: "Throw away", statement: "gone", now: now)
        try await ops.addItem(goal: goal.id, title: "doomed item", source: .you, now: now)
        try await ops.addItem(goal: keep.id, title: "kept item", source: .you, now: now)
        try await ops.attach(GoalLink(goal: goal.id, kind: .session, target: "s1", at: now))
        try await ops.attach(GoalLink(goal: keep.id, kind: .session, target: "s2", at: now))
        try await ops.save(goal: goal.id, text: "# Throw away\n\nsecond version\n", now: now)
        try await ops.save(wizard: GoalWizard(goal: goal.id, at: now))
        try await ops.save(wizard: GoalWizard(goal: keep.id, at: now))
        try await ops.startSwarm(goal: goal.id, settings: SwarmSettings(repos: []), now: now)
        try await ops.archive(goal: goal.id, now: now)

        let facts = try await ops.deletion(of: goal.id)
        #expect(facts.allowed && facts.detached == 1 && facts.items == 1 && facts.swarms == 1 && facts.versions == 2)
        #expect(facts.kept.joined().contains("unassigned"))
        #expect(try await ops.delete(goal: goal.id) == facts)

        let snapshot = try await ops.snapshot()
        #expect(snapshot.goals.map(\.id) == [keep.id])
        #expect(snapshot.items.map(\.goal) == [keep.id])
        #expect(snapshot.links.map(\.target) == ["s2"])
        #expect(snapshot.swarms.isEmpty)
        #expect(try await ops.wizards().keys.sorted() == [keep.id])
        #expect(try await ops.versions(of: goal.id).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: ops.files.folder(goal.id).path))
        #expect(FileManager.default.fileExists(atPath: ops.files.doc(keep.id).path))
        // No orphaned rows under the goal's id, in any table that keys by it.
        for table in ["goal_plans", "goal_steering", "goal_swarms"] {
            #expect(try rows(path, table) == 0, "\(table)")
        }
        for table in ["goal_versions", "goal_links", "goal_items", "goal_wizards"] {
            let count = try SQLiteDatabase(path: path)
                .scalar("SELECT COUNT(*) FROM \(table) WHERE goal = ?", [.text(goal.id)])?.int
            #expect(count == 0, "\(table)")
        }
    }

    @Test func aDeletedGoalDoesNotComeBack() async throws {
        let (ops, dir, path) = try make()
        defer { try? FileManager.default.removeItem(at: dir) }
        let goal = try await ops.create(title: "Gone", statement: "x", now: now)
        try await ops.attach(GoalLink(goal: goal.id, kind: .session, target: "s1", at: now))
        try await ops.archive(goal: goal.id, now: now)
        try await ops.delete(goal: goal.id)

        // Nothing re-creates it: not another goal's operation, not a link to it, not a reopened store.
        let other = try await ops.create(title: "Other", statement: "x", now: now)
        try await ops.attach(GoalLink(goal: other.id, kind: .session, target: "s1", at: now))
        await #expect(throws: GoalOpError.unknownGoal(goal.id)) {
            try await ops.attach(GoalLink(goal: goal.id, kind: .chat, target: "c1", at: now))
        }
        #expect(!FileManager.default.fileExists(atPath: ops.files.folder(goal.id).path))
        let reopened = try GoalOps(path: path, files: ops.files)
        #expect(try await reopened.snapshot().goals.map(\.id) == [other.id])
        // The same title is a fresh goal with the same slug, with nothing of the old one in it.
        let again = try await reopened.create(title: "Gone", statement: "y", now: now)
        #expect(again.id == goal.id)
        #expect(try await reopened.snapshot().links.filter { $0.goal == again.id }.isEmpty)
    }

    @Test func theMirrorIsLeftAloneOnGitHub() async throws {
        let (ops, dir, _) = try make()
        defer { try? FileManager.default.removeItem(at: dir) }
        let goal = try await ops.create(title: "Mirrored", statement: "x", now: now)
        try await ops.setTracker(goal: goal.id, repo: "acme/tracker", now: now)
        try await ops.recordNumbers(
            goal: goal.id, state: GoalMirrorState(
                on: false,
                repo: "acme/tracker",
                meta: MirroredIssue(number: 12, id: 1, title: "Mirrored", body: "")
            )
        )
        try await ops.archive(goal: goal.id, now: now)
        let facts = try await ops.deletion(of: goal.id)
        #expect(facts.issue == "acme/tracker#12")
        #expect(facts.kept.joined().contains("never deletes on GitHub"))
        try await ops.delete(goal: goal.id)
        #expect(try await ops.snapshot().goals.isEmpty)
    }

    @Test func theStoreRefusesToDeleteSwarmRowsOfALiveGoal() async throws {
        let (ops, dir, path) = try make()
        defer { try? FileManager.default.removeItem(at: dir) }
        let goal = try await ops.create(title: "Swarmed", statement: "x", now: now)
        try await ops.startSwarm(goal: goal.id, settings: SwarmSettings(repos: []), now: now)
        let db = try SQLiteDatabase(path: path)
        #expect(throws: (any Error).self) { try db.run("DELETE FROM goal_steering WHERE goal = ?", [.text(goal.id)]) }
        try await ops.archive(goal: goal.id, now: now)
        try await ops.delete(goal: goal.id)
    }
}
