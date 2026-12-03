import Foundation
@testable import HeedCore
import Testing

/// Counts what a rescan asks of git: how many calls of each kind, how many at once, and in what order.
private actor Calls {
    var statusOrder: [String] = []
    var running = 0
    var peak = 0
    var listed: [String] = []
    var dateCalls: [[String]] = []
    var singleDates: [String] = []
    var archived: [String] = []

    func listed(_ id: String) { listed.append(id) }
    func dates(_ shas: [String]) { dateCalls.append(shas) }
    func single(_ path: String) { singleDates.append(path) }
    func archive(_ id: String) { archived.append(id) }
    func begin(_ path: String) {
        statusOrder.append(path)
        running += 1
        peak = max(peak, running)
    }

    func end() { running -= 1 }
}

private let epoch = Date(timeIntervalSince1970: 1_800_000_000)

private func repo(_ name: String) -> Repo { Repo(org: "acme", name: name) }

private func record(_ name: String) -> RepoRecord { RepoRecord(repo: repo(name), path: "/code/\(name)") }

private func worktrees(_ name: String, _ count: Int) -> [Worktree] {
    (0 ..< count).map { index in
        Worktree(
            repo: repo(name), path: index == 0 ? "/code/\(name)" : "/wt/\(name)/w\(index)", branch: "b\(index)",
            head: "abcdef\(index)", isMain: index == 0
        )
    }
}

private func heads(_ list: [Worktree]) -> [String: String] {
    Dictionary(uniqueKeysWithValues: list.map { ($0.path, "sha-" + $0.path) })
}

private func runner(
    _ calls: Calls, repos: [String: [Worktree]], pause: Duration = .milliseconds(5),
    statuses: @escaping @Sendable (String) -> WorktreeStatus? = { _ in WorktreeStatus(changedFiles: 1) },
    batch: Bool = true, missing: Set<String> = []
) -> RepoRescanner {
    RepoRescanner(
        list: { record in
            await calls.listed(record.id)
            guard let list = repos[record.repo.name] else { return nil }
            return (list, heads(list))
        },
        status: { path, _ in
            await calls.begin(path)
            try? await Task.sleep(for: pause)
            await calls.end()
            return statuses(path)
        },
        commitDates: { _, shas in
            await calls.dates(shas)
            guard batch else { return nil }
            return Dictionary(uniqueKeysWithValues: shas.map { ($0, epoch.addingTimeInterval(Double($0.count))) })
        },
        lastCommit: { path in
            await calls.single(path)
            return epoch.addingTimeInterval(Double(("sha-" + path).count))
        },
        archives: { record in
            await calls.archive(record.id)
            return []
        },
        exists: { !missing.contains($0) }
    )
}

private actor Emitted {
    var changes: [DomainChange] = []
    func add(_ more: [DomainChange]) { changes += more }
    var listings: [Repo] {
        changes.compactMap { if case let .worktreesListed(repo, _) = $0 { repo } else { nil } }
    }
}

struct RepoRescanTests {
    private func plan(_ names: [String], count: Int = 4, sessions: Set<String> = [], visible: Set<Repo> = [])
        -> (RepoRescan.Plan, [String: [Worktree]])
    {
        let lists = Dictionary(uniqueKeysWithValues: names.map { ($0, worktrees($0, count)) })
        return (
            RepoRescan.Plan(
                clones: names.map { (repo($0), [record($0)]) }, sessionPaths: sessions, visibleRepos: visible
            ),
            lists
        )
    }

    @Test func neverMoreThanTheLimitAtOnce() async {
        let (plan, lists) = plan((0 ..< 8).map { "r\($0)" }, count: 6)
        let calls = Calls()
        let emitted = Emitted()
        _ = await RepoRescan.run(plan, runner: runner(calls, repos: lists), limit: 3, emit: { await emitted.add($0) })
        #expect(await calls.statusOrder.count == 48)
        #expect(await calls.peak <= 3)
        #expect(await calls.peak > 1, "it does use the room it has")
    }

    @Test func statusesAreReadSessionsFirstThenTheVisibleRepoThenTheRestStalestFirst() async {
        var (plan, lists) = plan(["a", "b", "c"], count: 3, sessions: ["/wt/c/w2"], visible: [repo("b")])
        plan.statusReadAt = ["/wt/a/w1": epoch, "/wt/a/w2": epoch.addingTimeInterval(-100)]
        let calls = Calls()
        _ = await RepoRescan.run(plan, runner: runner(calls, repos: lists, pause: .zero), limit: 1, emit: { _ in })
        let order = await calls.statusOrder
        #expect(order.first == "/wt/c/w2")
        let visible = order.filter { $0.hasPrefix("/wt/b") || $0 == "/code/b" }
        #expect(Array(order[1 ... 3]).sorted() == visible.sorted())
        // The rest: what was never read before what was, the older read first (a2 was read before a1).
        let rest = Array(order.dropFirst(4))
        #expect(rest.suffix(2) == ["/wt/a/w2", "/wt/a/w1"])
        #expect(Set(rest.prefix(rest.count - 2)).isDisjoint(with: ["/wt/a/w1", "/wt/a/w2"]))
    }

    @Test func lastCommitsComeInOneCallPerCloneAndLeaveOutMainAndMissingPaths() async {
        let (plan, lists) = plan(["a", "b"], count: 4)
        let calls = Calls()
        let outcome = await RepoRescan.run(
            plan, runner: runner(calls, repos: lists, missing: ["/wt/a/w2"]), emit: { _ in }
        )
        #expect(await calls.dateCalls.count == 2)
        #expect(await calls.singleDates.isEmpty)
        let dates = outcome?.lastCommits ?? [:]
        #expect(dates["/code/a"] == nil && dates["/code/b"] == nil, "the main checkout has no date")
        #expect(dates["/wt/a/w2"] == nil, "a worktree whose folder is gone has none")
        #expect(Set(dates.keys) == ["/wt/a/w1", "/wt/a/w3", "/wt/b/w1", "/wt/b/w2", "/wt/b/w3"])
        #expect(dates["/wt/b/w1"] == epoch.addingTimeInterval(Double("sha-/wt/b/w1".count)))
    }

    @Test func whenGitCannotAnswerTheBatchEachIsAskedOnItsOwn() async {
        let (plan, lists) = plan(["a"], count: 3)
        let calls = Calls()
        let outcome = await RepoRescan.run(plan, runner: runner(calls, repos: lists, batch: false), emit: { _ in })
        #expect(await Set(calls.singleDates) == ["/wt/a/w1", "/wt/a/w2"])
        #expect(outcome?.lastCommits.count == 2)
    }

    @Test func aRepoGitCannotListKeepsItsCachedWorktreesAndTheirDatesAreAskedOneByOne() async {
        var (plan, lists) = plan(["a", "gone"], count: 3)
        lists["gone"] = nil
        plan.domainWorktrees = worktrees("gone", 3)
        let calls = Calls()
        let emitted = Emitted()
        let outcome = await RepoRescan.run(plan, runner: runner(calls, repos: lists), emit: { await emitted.add($0) })
        #expect(
            await emitted.listings.allSatisfy { $0 == repo("a") },
            "nothing is committed for the repo git could not list"
        )
        #expect(await Set(calls.singleDates) == ["/wt/gone/w1", "/wt/gone/w2"])
        #expect(outcome?.lastCommits["/wt/gone/w1"] != nil)
    }

    @Test func whatHeedAlreadyHasIsNotCommittedAgain() async {
        var (plan, lists) = plan(["a", "b"], count: 3)
        // The domain holds a's listing and statuses exactly; b is new.
        plan.known = [repo("a"): worktrees("a", 3).map { worktree in
            var worktree = worktree
            worktree.status = WorktreeStatus(changedFiles: 1)
            return worktree
        }]
        let emitted = Emitted()
        _ = await RepoRescan.run(plan, runner: runner(Calls(), repos: lists), emit: { await emitted.add($0) })
        let listings = await emitted.listings
        #expect(!listings.contains(repo("a")), "same listing, same statuses: nothing to say")
        #expect(listings.contains(repo("b")))
    }

    @Test func aChangedStatusIsCommittedWithTheWholeList() async {
        var (plan, lists) = plan(["a"], count: 3)
        plan.known = [repo("a"): worktrees("a", 3)]
        let emitted = Emitted()
        _ = await RepoRescan.run(
            plan, runner: runner(
                Calls(),
                repos: lists,
                statuses: { $0 == "/wt/a/w1" ? WorktreeStatus(changedFiles: 4) : nil }
            ),
            emit: { await emitted.add($0) }
        )
        let last = await emitted.changes.last
        guard case let .worktreesListed(_, listed)? = last else {
            Issue.record("no listing: \(String(describing: last))")
            return
        }
        #expect(listed.count == 3 && listed.first { $0.path == "/wt/a/w1" }?.status?.changedFiles == 4)
        #expect(listed.first { $0.path == "/wt/a/w2" }?.status == nil, "a status git did not give leaves the known one")
    }

    @Test func aSupersededRescanStopsAndCommitsNothingMore() async {
        let (plan, lists) = plan((0 ..< 6).map { "r\($0)" }, count: 6)
        let calls = Calls()
        let emitted = Emitted()
        let task = Task {
            await RepoRescan.run(
                plan, runner: runner(calls, repos: lists, pause: .milliseconds(40)), limit: 2,
                emit: { await emitted.add($0) }
            )
        }
        try? await Task.sleep(for: .milliseconds(120))
        task.cancel()
        let outcome = await task.value
        #expect(outcome == nil)
        let started = await calls.statusOrder.count
        #expect(started < 36, "it did not go on through every worktree")
        let before = await emitted.changes.count
        try? await Task.sleep(for: .milliseconds(150))
        #expect(await emitted.changes.count == before)
    }

    @Test func archivesAreListedForEveryLocalRepoWithinTheBound() async {
        var (plan, lists) = plan(["a", "b", "c"], count: 2)
        plan.archiveRecords = ["a", "b", "c"].map(record)
        let calls = Calls()
        let emitted = Emitted()
        _ = await RepoRescan.run(plan, runner: runner(calls, repos: lists), emit: { await emitted.add($0) })
        #expect(await Set(calls.archived) == ["acme/a", "acme/b", "acme/c"])
        #expect(await emitted.changes.count { if case .archivesListed = $0 { true } else { false } } == 3)
    }

    @Test func boundedKeepsTheOrderOfResultsAndTheLimit() async {
        let calls = Calls()
        let results = await Bounded.map(Array(0 ..< 20), limit: 4) { number -> Int in
            await calls.begin("\(number)")
            try? await Task.sleep(for: .milliseconds(3))
            await calls.end()
            return number * 2
        }
        #expect(results == (0 ..< 20).map { $0 * 2 })
        #expect(await calls.peak <= 4)
        // One at a time, they go in the order given: what the priority order relies on.
        let single = Calls()
        _ = await Bounded.map(Array(0 ..< 10), limit: 1) { number -> Int in
            await single.begin("\(number)")
            await single.end()
            return number
        }
        #expect(await single.statusOrder == (0 ..< 10).map(String.init))
    }
}

/// One call with the real git, in a throwaway repo: the batch gives what `git log -1` gives in each worktree.
struct CommitDatesBatchTests {
    private func git(_ arguments: [String], in directory: URL, committed: String? = nil) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", directory.path] + arguments
        process.environment = [
            "PATH": ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin", "HOME": directory.path,
            "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null",
            "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@example.com", "GIT_COMMITTER_NAME": "t",
            "GIT_COMMITTER_EMAIL": "t@example.com",
        ].merging(committed.map { ["GIT_COMMITTER_DATE": $0] } ?? [:]) { first, _ in first }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }

    @Test func theBatchGivesTheDatesALogInEachWorktreeGives() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("heed-dates-\(UUID().uuidString)")
        let main = root.appendingPathComponent("main")
        try FileManager.default.createDirectory(at: main, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try git(["init", "-q", "-b", "main"], in: main)
        for (index, date) in ["2026-01-01T10:00:00", "2026-02-02T11:00:00", "2026-03-03T12:00:00"].enumerated() {
            try Data("\(index)".utf8).write(to: main.appendingPathComponent("f"))
            _ = try git(["add", "f"], in: main)
            _ = try git(
                ["-c", "commit.gpgsign=false", "commit", "-q", "-m", "c\(index)"],
                in: main,
                committed: date + "Z"
            )
        }
        var paths: [String] = []
        for index in 1 ... 3 {
            let path = root.appendingPathComponent("w\(index)")
            _ = try git(["worktree", "add", "-q", "-b", "b\(index)", path.path, "HEAD~\(index - 1)"], in: main)
            paths.append(path.path)
        }
        let porcelain = try git(["worktree", "list", "--porcelain"], in: main)
        let heads = Git.parseWorktreeHeads(porcelain)
        #expect(heads.count == 4)
        let record = RepoRecord(repo: Repo(org: "local", name: "main"), path: main.path)
        let dates = try #require(await Git.commitDates(of: Array(heads.values), in: record))
        for path in paths {
            let direct = try #require(await Git.lastCommitDate(at: path))
            // git may name the folder through a link (/var is /private/var): match by its last component.
            let sha = try #require(heads.first { $0.key.hasSuffix("/" + (path as NSString).lastPathComponent) }?.value)
            #expect(dates[sha] == direct, "\(path)")
        }
        #expect(Set(dates.values).count == 3, "three different commits, three dates")
    }

    @Test func anUnbornHeadIsLeftOutAndABadCommitFailsTheCallSoTheCallerFallsBack() {
        let porcelain = "worktree /a\nHEAD 0000000000000000000000000000000000000000\nbranch refs/heads/x\n\nworktree /b\nHEAD abc123\n"
        #expect(Git.parseWorktreeHeads(porcelain) == ["/b": "abc123"])
        #expect(Git.parseCommitDates("abc 100\nbroken\ndef 200\n") == [
            "abc": Date(timeIntervalSince1970: 100), "def": Date(timeIntervalSince1970: 200),
        ])
    }
}
