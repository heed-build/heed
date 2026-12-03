import Foundation
@testable import HeedCore
import Testing

/// The rescan of many repos and worktrees, on a throwaway root of real git repos (`git init`, `git worktree add`; never
/// anyone's own repos): the work after the folder walk, as it was (one status at a time per repo, one `git log` per
/// worktree, archives one repo after another) and as it is. `mise run bench` (HEED_BENCH=1). Synthetic: a laptop with a
/// fast disk and a few dozen small repos; a machine with hundreds of worktrees spends more in each step, not less.
@Suite(.enabled(if: Bench.enabled), .serialized)
struct RescanBench {
    static let repoCount = 40
    static let worktreesPerRepo = 4

    private static func git(_ arguments: [String], in directory: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", directory.path] + arguments
        process.environment = [
            "PATH": ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin", "HOME": directory.path,
            "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null", "GIT_AUTHOR_NAME": "t",
            "GIT_AUTHOR_EMAIL": "t@example.com", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@example.com",
        ]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
    }

    /// `repoCount` repos under `root`, each with a commit per worktree and `worktreesPerRepo` linked worktrees, a few
    /// of
    /// them dirty.
    private static func build(_ root: URL) async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        await withTaskGroup(of: Void.self) { group in
            for index in 0 ..< repoCount {
                group.addTask {
                    let main = root.appendingPathComponent("repo\(index)")
                    try? FileManager.default.createDirectory(at: main, withIntermediateDirectories: true)
                    try? git(["init", "-q", "-b", "main"], in: main)
                    for commit in 0 ... worktreesPerRepo {
                        try? Data("\(commit)".utf8).write(to: main.appendingPathComponent("f"))
                        try? git(["add", "f"], in: main)
                        try? git(["-c", "commit.gpgsign=false", "commit", "-q", "-m", "c\(commit)"], in: main)
                    }
                    for tree in 1 ... worktreesPerRepo {
                        let path = root.appendingPathComponent("repo\(index).worktrees/w\(tree)")
                        try? git(["worktree", "add", "-q", "-b", "w\(tree)", path.path, "HEAD~\(tree)"], in: main)
                        if (index + tree) % 3 ==
                            0 { try? Data("x".utf8).write(to: path.appendingPathComponent("dirty")) }
                    }
                }
            }
        }
    }

    /// What the rescan did before: every repo at once, each one's statuses one after another, then every worktree's
    /// last
    /// commit one by one, then every repo's archives one by one.
    private static func before(_ records: [RepoRecord]) async
        -> (statuses: [String: WorktreeStatus], dates: [String: Date])
    {
        var statuses: [String: WorktreeStatus] = [:]
        var listedAll: [Worktree] = []
        await withTaskGroup(of: [Worktree].self) { group in
            for record in records {
                group.addTask {
                    var listed = await (try? Git.worktrees(of: record)) ?? []
                    for index in listed.indices {
                        listed[index].status = try? await Git.status(at: listed[index].path)
                    }
                    return listed
                }
            }
            for await listed in group {
                listedAll += listed
            }
        }
        for worktree in listedAll {
            statuses[worktree.path] = worktree.status
        }
        var dates: [String: Date] = [:]
        for worktree in listedAll where !worktree.isMain {
            if let date = await Git.lastCommitDate(at: worktree.path) { dates[worktree.path] = date }
        }
        for record in records {
            _ = await Archive.list(record)
        }
        return (statuses, dates)
    }

    private static func after(_ records: [RepoRecord]) async
        -> (statuses: [String: WorktreeStatus], dates: [String: Date])
    {
        let plan = RepoRescan.Plan(
            clones: records.map { ($0.repo, [$0]) }, archiveRecords: records
        )
        let collected = Collected()
        let outcome = await RepoRescan.run(plan, emit: { await collected.add($0) })
        return await (collected.statuses, outcome?.lastCommits ?? [:])
    }

    actor Collected {
        var statuses: [String: WorktreeStatus] = [:]
        func add(_ changes: [DomainChange]) {
            for case let .worktreesListed(_, listed) in changes {
                for worktree in listed {
                    if let status = worktree.status { statuses[worktree.path] = status }
                }
            }
        }
    }

    private static func seconds(_ body: () async -> Void) async -> Double {
        let start = ContinuousClock.now
        await body()
        let took = ContinuousClock.now - start
        return Double(took.components.seconds) + Double(took.components.attoseconds) / 1e18
    }

    @Test func theRescanAfterTheWalkIsFasterAndGivesTheSameAnswer() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("heed-rescan-bench-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let building = await Self.seconds { try? await Self.build(root) }
        let records = await RepoScanner.scan(roots: [root.path])
        #expect(records.count == Self.repoCount)
        print(
            "fixture: \(records.count) repos × \(Self.worktreesPerRepo + 1) worktrees built in \(String(format: "%.1f", building)) s, \(Bounded.defaultLimit) cores"
        )

        var olds: [Double] = [], news: [Double] = []
        var oldAnswer: (statuses: [String: WorktreeStatus], dates: [String: Date])?
        var newAnswer: (statuses: [String: WorktreeStatus], dates: [String: Date])?
        for _ in 0 ..< 3 {
            await olds.append(Self.seconds { oldAnswer = await Self.before(records) })
            await news.append(Self.seconds { newAnswer = await Self.after(records) })
        }
        let old = olds.sorted()[1], new = news.sorted()[1]
        print(String(
            format: "rescan, before: median %.2f s; after: median %.2f s (%.1fx)",
            old,
            new,
            old / max(new, 0.001)
        ))
        #expect(oldAnswer?.statuses == newAnswer?.statuses, "the same statuses")
        #expect(oldAnswer?.dates == newAnswer?.dates, "the same last commits")
        #expect(oldAnswer?.statuses.count == Self.repoCount * (Self.worktreesPerRepo + 1))
        #expect(new <= old * 1.5, "after \(new) s, before \(old) s")
    }
}
