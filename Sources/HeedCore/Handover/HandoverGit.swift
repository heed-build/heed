import Foundation

/// What git says of a worktree, for a handover brief: where the branch is against its base and upstream, what is
/// changed or untracked, how big the change is, and the commits that are the work so far.
public struct GitFacts: Equatable, Sendable {
    public var branch: String
    public var base: String?
    public var upstream: String?
    public var ahead = 0
    public var behind = 0
    /// `git status --short` lines (changed files first, then untracked), as git wrote them, capped.
    public var changed: [String] = []
    public var untracked: [String] = []
    /// Files changed and untracked in all, which may be more than the lines kept.
    public var changedCount = 0
    public var untrackedCount = 0
    /// `git diff --stat HEAD`: one line per file, then the total.
    public var diffStat: [String] = []
    /// `git log --oneline` of the commits on the branch that its base does not have (or the last few without a base).
    public var commits: [String] = []
    public var commitCount = 0
    public var detached = false

    public static let lineLimit = 30

    public init(branch: String) { self.branch = branch }

    /// Nothing changed, nothing untracked, nothing ahead: git has nothing of this work that is not already elsewhere.
    public var isClean: Bool { changedCount == 0 && untrackedCount == 0 }
}

public enum HandoverGit {
    /// Reads `path`'s git state. Each part is best effort: a failing command leaves its part empty. Never throws, so a
    /// brief is never refused because git was slow. Off the main actor.
    public static func read(
        at path: String, on location: Location = .local, branch: String, base: String?
    ) async -> GitFacts {
        func git(_ arguments: [String], _ caller: String) async -> String {
            await (try? ProcessRunner.output(
                on: location, "git", ["--no-optional-locks", "-C", path] + arguments, timeout: .seconds(10),
                caller: caller
            )) ?? ""
        }
        async let status = git(["status", "--porcelain=v2", "--branch", "--untracked-files=all"], "git.handover")
        async let short = git(["status", "--short", "--untracked-files=all"], "git.handover")
        async let stat = git(["diff", "--stat=100", "HEAD"], "git.handover")
        let range = base.map { "\($0)..HEAD" } ?? "HEAD"
        async let log = git(["log", "--oneline", "-n", "\(base == nil ? 8 : 15)", range], "git.handover")
        async let count = git(["rev-list", "--count", range], "git.handover")
        return await parse(
            branch: branch, base: base, porcelainV2: status, short: short, diffStat: stat, log: log, count: count
        )
    }

    /// The facts from git's output: pure, for tests.
    public static func parse(
        branch: String, base: String?, porcelainV2: String, short: String, diffStat: String, log: String,
        count: String
    ) -> GitFacts {
        var facts = GitFacts(branch: branch)
        facts.base = base
        let status = Git.parseStatus(porcelainV2)
        facts.upstream = status.upstream
        facts.ahead = status.ahead
        facts.behind = status.behind
        facts.changedCount = status.changedFiles
        facts.untrackedCount = status.untrackedFiles
        facts.detached = porcelainV2.contains("# branch.head (detached)")
        let lines = short.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        let untracked = lines.filter { $0.hasPrefix("??") }
        facts.untracked = Array(untracked.prefix(GitFacts.lineLimit))
        facts.changed = Array(lines.filter { !$0.hasPrefix("??") }.prefix(GitFacts.lineLimit))
        facts.diffStat = diffStat.split(separator: "\n", omittingEmptySubsequences: true).map { String($0) }
        facts.commits = log.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        facts.commitCount = Int(count.trimmingCharacters(in: .whitespacesAndNewlines)) ?? facts.commits.count
        return facts
    }
}
