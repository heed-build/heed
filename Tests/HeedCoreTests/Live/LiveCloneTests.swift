import Foundation
@testable import HeedCore
import Testing

/// A session's clone step against GitHub, through the HeedCore pieces the app uses (no UI): the real `gh repo clone`,
/// its progress, the worktree after it, a repo that is not there, and a clone stopped half way. `HEED_LIVE_CLONE=1`
/// (it needs the network and gh's login, and clones `cli/go-gh` and starts, then stops, a clone of `cli/cli`).
@Suite(
    .enabled(
        if: ProcessInfo.processInfo.environment["HEED_LIVE_CLONE"] == "1",
        "live: HEED_LIVE_CLONE=1 clones from GitHub"
    ),
    .serialized
)
struct LiveCloneTests {
    private final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var fractions: [Double] = []
        private var snapshots: [BootstrapJob.Snapshot] = []
        func add(_ snapshot: BootstrapJob.Snapshot) {
            lock.withLock {
                snapshots.append(snapshot)
                if let fraction = snapshot.plan.steps.compactMap(\.progress).first { fractions.append(fraction) }
            }
        }

        var progress: [Double] { lock.withLock { fractions } }
        var arrived: [String] { lock.withLock { snapshots.flatMap(\.arrived).map(\.repo.slug) } }
        var logs: [String] { lock.withLock { snapshots.flatMap { $0.plan.steps.map(\.log) }.filter { !$0.isEmpty } } }
    }

    private func job(_ repo: Repo, parent: URL, root: URL, seen: Seen) -> BootstrapJob {
        let spec = CloneSpec(repo: repo, parent: parent.path)
        var settings = WorkSettings.default
        settings.worktreeRoot = root.path
        var start = StartWorkPlan(
            prompt: "p", repos: [RepoRecord(repo: repo, path: spec.destination)], name: "heed-live-clone", agent: nil
        )
        start.clones = [spec]
        let plan = ToolchainPlan(steps: BootstrapPlanner.steps(specs: [spec], repos: [repo], branch: start.name))
        return BootstrapJob(start: start, plan: plan, commands: .live(settings: settings, hosts: [:])) { seen.add($0) }
    }

    private func temp(_ name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("heed-live-clone-\(name)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test(.timeLimit(.minutes(3))) func aRealCloneReportsProgressMakesTheWorktreeAndIsAdoptedNextTime() async throws {
        let parent = try temp("parent"), root = try temp("wt")
        defer { try? FileManager.default.removeItem(at: parent); try? FileManager.default.removeItem(at: root) }
        let repo = Repo(org: "cli", name: "go-gh")
        let seen = Seen()
        let first = job(repo, parent: parent, root: root, seen: seen)
        await first.run()
        let plan = await first.plan
        #expect(plan.state(.clone("cli/go-gh")) == .done(nil), "\(plan.steps.map(\.state))")
        #expect(plan.state(.worktree("cli/go-gh")) == .done(nil), "\(plan.steps.map(\.state))")
        #expect(await first.isComplete)
        // Git's own progress came through, and its lines are what Show output keeps.
        print("LIVE progress:", seen.progress.map { String(format: "%.2f", $0) }.joined(separator: " "))
        #expect(!seen.progress.isEmpty)
        #expect(seen.logs.contains { $0.contains("Receiving objects") })
        #expect(seen.arrived == ["cli/go-gh"])
        let destination = parent.appendingPathComponent("go-gh").path
        #expect(FileManager.default.fileExists(atPath: destination + "/.git"))
        let record = try #require(await Git.record(at: destination))
        #expect(record.repo.slug.lowercased() == "cli/go-gh")
        let worktrees = await first.worktrees
        #expect(worktrees.count == 1 && FileManager.default.fileExists(atPath: worktrees[0].path + "/.git"))
        #expect(worktrees[0].branch == "heed-live-clone")

        // The same repo again, in the same place: adopted, not cloned.
        let again = try job(repo, parent: parent, root: temp("wt2"), seen: Seen())
        await again.run()
        #expect(await again.plan.state(.clone("cli/go-gh")) == .done("already here"))
    }

    @Test(.timeLimit(.minutes(2))) func aRepoThatIsNotThereFailsInPlainWordsAndLeavesNothing() async throws {
        let parent = try temp("parent"), root = try temp("wt")
        defer { try? FileManager.default.removeItem(at: parent); try? FileManager.default.removeItem(at: root) }
        let seen = Seen()
        let missing = job(Repo(org: "Mpdreamz", name: "does-not-exist"), parent: parent, root: root, seen: seen)
        await missing.run()
        let plan = await missing.plan
        guard case let .failed(failure)? = plan.state(.clone("Mpdreamz/does-not-exist")) else {
            Issue.record("expected a failed clone: \(plan.steps.map(\.state))")
            return
        }
        print("LIVE failure:", plan.steps[0].title, "|", failure.reason, "|", failure.firstLine ?? "-")
        #expect(failure.reason == "repository not found")
        #expect(plan.steps[0].title == "Clone failed: repository not found")
        #expect(plan.state(.worktree("Mpdreamz/does-not-exist")) == .pending)
        #expect(plan.bootstrapStuck)
        #expect(!FileManager.default.fileExists(atPath: parent.appendingPathComponent("does-not-exist").path))
        #expect(!failure.output.contains("ghp_") && !failure.output.contains("gho_"))
    }

    @Test(.timeLimit(.minutes(3))) func cancellingMidCloneRemovesOnlyWhatHeedMade() async throws {
        let parent = try temp("parent"), root = try temp("wt")
        defer { try? FileManager.default.removeItem(at: parent); try? FileManager.default.removeItem(at: root) }
        // A folder that was there before, beside the clone: it must be there after.
        let neighbour = parent.appendingPathComponent("mine")
        try FileManager.default.createDirectory(at: neighbour, withIntermediateDirectories: true)
        try "keep".write(to: neighbour.appendingPathComponent("note.txt"), atomically: true, encoding: .utf8)
        let seen = Seen()
        let big = job(Repo(org: "cli", name: "cli"), parent: parent, root: root, seen: seen)
        let running = Task { await big.run() }
        // Until git has said something: the clone is under way.
        for _ in 0 ..< 200 where seen.logs.isEmpty {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(!seen.logs.isEmpty)
        #expect(FileManager.default.fileExists(atPath: parent.appendingPathComponent("cli").path))
        await big.cancel()
        await running.value
        let plan = await big.plan
        print("LIVE cancel:", plan.steps.map { "\($0.id.rawValue)=\($0.state)" }.joined(separator: ", "))
        #expect(plan.bootstrapSteps.allSatisfy { $0.state == .skipped("cancelled") })
        #expect(!FileManager.default.fileExists(atPath: parent.appendingPathComponent("cli").path))
        #expect(FileManager.default.fileExists(atPath: neighbour.appendingPathComponent("note.txt").path))
        #expect(FileManager.default.fileExists(atPath: parent.path))
        // No git is left running for it.
        try await Task.sleep(for: .milliseconds(500))
        let table = try await ProcessRunner.output("ps", ["-axo", "command="], caller: "test.live-clone")
        #expect(!table.contains(parent.path), "a process still holds the clone folder")
    }
}
