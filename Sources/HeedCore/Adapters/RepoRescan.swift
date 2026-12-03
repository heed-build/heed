import Foundation

/// Runs `body` over `items` with at most `limit` at once (never unbounded: a rescan of hundreds of worktrees must not
/// start hundreds of git processes), and hands each result to `each` as it finishes, serially, in the caller's context.
/// Items are handed out in the order given (with a limit of one, they run in that order), and a cancelled task hands
/// out no more.
public enum Bounded {
    /// About the core count: git is CPU and disk bound.
    public static var defaultLimit: Int { max(2, ProcessInfo.processInfo.activeProcessorCount) }

    public static func forEach<Item: Sendable, Result: Sendable>(
        _ items: [Item], limit: Int = defaultLimit, isolation _: isolated (any Actor)? = #isolation,
        _ body: @escaping @Sendable (Item) async -> Result, each: (Int, Result) async -> Void
    ) async {
        guard !items.isEmpty else { return }
        await withTaskGroup(of: (Int, Result).self) { group in
            var next = 0
            func start(_ group: inout TaskGroup<(Int, Result)>) {
                guard next < items.count, !Task.isCancelled else { return }
                let index = next
                let item = items[index]
                next += 1
                group.addTask { await (index, body(item)) }
            }
            for _ in 0 ..< max(1, limit) {
                start(&group)
            }
            while let (index, result) = await group.next() {
                await each(index, result)
                start(&group)
            }
        }
    }

    /// The results in the order of `items`.
    public static func map<Item: Sendable, Result: Sendable>(
        _ items: [Item], limit: Int = defaultLimit, isolation: isolated (any Actor)? = #isolation,
        _ body: @escaping @Sendable (Item) async -> Result
    ) async -> [Result] {
        var results = [Result?](repeating: nil, count: items.count)
        await forEach(items, limit: limit, isolation: isolation, body) { index, result in results[index] = result }
        return results.compactMap(\.self)
    }
}

/// What a rescan asks of git and the disk, so a test can count and order the calls.
public struct RepoRescanner: Sendable {
    /// A record's worktrees and each one's full HEAD by path; nil when git could not list them.
    public var list: @Sendable (RepoRecord) async -> (worktrees: [Worktree], heads: [String: String])?
    /// A worktree's status (`withSize`: with how much it changed); nil when git did not answer.
    public var status: @Sendable (_ path: String, _ withSize: Bool) async -> WorktreeStatus?
    /// The committer date of each commit in one call; nil when git could not be asked.
    public var commitDates: @Sendable (_ record: RepoRecord, _ commits: [String]) async -> [String: Date]?
    /// One worktree's last commit date, asked on its own.
    public var lastCommit: @Sendable (_ path: String) async -> Date?
    public var archives: @Sendable (RepoRecord) async -> [ArchiveRef]?
    public var exists: @Sendable (_ path: String) -> Bool

    public init(
        list: @escaping @Sendable (RepoRecord) async -> (worktrees: [Worktree], heads: [String: String])?,
        status: @escaping @Sendable (String, Bool) async -> WorktreeStatus?,
        commitDates: @escaping @Sendable (RepoRecord, [String]) async -> [String: Date]?,
        lastCommit: @escaping @Sendable (String) async -> Date?,
        archives: @escaping @Sendable (RepoRecord) async -> [ArchiveRef]?,
        exists: @escaping @Sendable (String) -> Bool
    ) {
        self.list = list
        self.status = status
        self.commitDates = commitDates
        self.lastCommit = lastCommit
        self.archives = archives
        self.exists = exists
    }

    public static let live = RepoRescanner(
        list: { try? await Git.worktreesAndHeads(of: $0) },
        status: { path, withSize in try? await Git.status(at: path, withSize: withSize) },
        commitDates: { await Git.commitDates(of: $1, in: $0) },
        lastCommit: { await Git.lastCommitDate(at: $0) },
        archives: { await Archive.list($0) },
        exists: { FileManager.default.fileExists(atPath: $0) }
    )
}

/// The rescan of every repo's worktrees: what is listed, each worktree's status, last commits and archives. It works
/// from what heed already knows and commits only what changed, in an order that makes what is on screen fresh first,
/// and never has more than `limit` git processes going.
public enum RepoRescan {
    /// What one rescan needs to know.
    public struct Plan: Sendable {
        /// Every clone of each repo (a repo's list is the union of its clones' worktrees), in the order to merge them.
        public var clones: [(repo: Repo, records: [RepoRecord])]
        /// What the domain holds now, by repo: a listing or a status that matches it is not committed again.
        public var known: [Repo: [Worktree]]
        /// Paths of the open sessions' worktrees: their status is measured against the base too, and read first.
        public var sessionPaths: Set<String>
        /// The repos on screen (the repo or tab you are looking at): read after the open sessions', before the rest.
        public var visibleRepos: Set<Repo>
        /// When each worktree's status was last read (not kept across launches): the stalest go first in a tier.
        public var statusReadAt: [String: Date]
        /// The domain's worktrees, for the last-commit dates of repos that could not be listed this time.
        public var domainWorktrees: [Worktree]
        /// The local repos whose archives are listed after the statuses.
        public var archiveRecords: [RepoRecord]

        public init(
            clones: [(repo: Repo, records: [RepoRecord])], known: [Repo: [Worktree]] = [:],
            sessionPaths: Set<String> = [], visibleRepos: Set<Repo> = [], statusReadAt: [String: Date] = [:],
            domainWorktrees: [Worktree] = [], archiveRecords: [RepoRecord] = []
        ) {
            self.clones = clones
            self.known = known
            self.sessionPaths = sessionPaths
            self.visibleRepos = visibleRepos
            self.statusReadAt = statusReadAt
            self.domainWorktrees = domainWorktrees
            self.archiveRecords = archiveRecords
        }
    }

    public struct Outcome: Sendable {
        /// The last commit of each added worktree that has one, by path.
        public var lastCommits: [String: Date]
        /// When each status was read this time.
        public var statusReadAt: [String: Date]
    }

    /// How many results gather before they are committed together, besides at the end of each tier.
    static let flushEvery = 16

    /// Runs the rescan; `emit` receives the changes as they are ready (listings first, then statuses in priority order,
    /// then archives). Returns nil, committing nothing more, once the task is cancelled (a newer rescan took over).
    public static func run(
        _ plan: Plan, runner: RepoRescanner = .live, limit: Int = Bounded.defaultLimit,
        now: @escaping @Sendable () -> Date = { Date() }, emit: @escaping @Sendable ([DomainChange]) async -> Void
    ) async -> Outcome? {
        // 1. What each repo lists, and every added worktree's last commit in one call per clone.
        struct Listing: Sendable {
            var repo: Repo
            var worktrees: [Worktree]
            var dates: [String: Date]
        }
        let listings = await Perf.measure("repos.worktrees") {
            await Bounded.map(plan.clones, limit: limit) { clone -> Listing in
                var listed: [Worktree] = []
                var dates: [String: Date] = [:]
                for record in clone.records {
                    guard !Task.isCancelled, let answer = await runner.list(record) else { continue }
                    let fresh = answer.worktrees.filter { worktree in !listed.contains { $0.path == worktree.path } }
                    listed += fresh
                    await dates.merge(
                        lastCommits(of: fresh, heads: answer.heads, record: record, runner: runner)
                    ) { first, _ in first }
                }
                return Listing(repo: clone.repo, worktrees: listed, dates: dates)
            }
        }
        guard !Task.isCancelled else { return nil }
        var commits: [String: Date] = [:]
        var lists: [(repo: Repo, worktrees: [Worktree])] = []
        for listing in listings where !listing.worktrees.isEmpty {
            commits.merge(listing.dates) { first, _ in first }
            lists.append((listing.repo, listing.worktrees))
            if !matches(listing.worktrees, plan.known[listing.repo] ?? []) {
                await emit([.worktreesListed(repo: listing.repo, listing.worktrees)])
            }
        }
        // A repo git could not list keeps the worktrees heed has: their dates are asked one by one.
        let listedRepos = Set(lists.map(\.repo))
        let rest = plan.domainWorktrees.filter {
            $0.location.isLocal && !$0.isMain && !listedRepos.contains($0.repo) && runner.exists($0.path)
        }
        let fallback = await Perf.measure("repos.lastCommits") {
            await Bounded.map(rest, limit: limit) { worktree in
                await (worktree.path, runner.lastCommit(worktree.path))
            }
        }
        for (path, date) in fallback {
            if let date { commits[path] = date }
        }

        // 2. Statuses: the open sessions' worktrees first, then the repos on screen, then the rest, the stalest of each
        // first. Committed in small batches, so the first ones are on screen while the rest are read.
        struct Job: Sendable {
            var repo: Repo
            var path: String
            var tier: Int
        }
        var jobs: [Job] = []
        for entry in lists {
            for worktree in entry.worktrees {
                let tier = plan.sessionPaths.contains(worktree.path) ? 0 : plan.visibleRepos
                    .contains(entry.repo) ? 1 : 2
                jobs.append(Job(repo: entry.repo, path: worktree.path, tier: tier))
            }
        }
        jobs.sort {
            if $0.tier != $1.tier { return $0.tier < $1.tier }
            let lhs = plan.statusReadAt[$0.path] ?? .distantPast
            let rhs = plan.statusReadAt[$1.path] ?? .distantPast
            return lhs == rhs ? $0.path < $1.path : lhs < rhs
        }
        var current: [Repo: [Worktree]] = Dictionary(uniqueKeysWithValues: lists.map { ($0.repo, $0.worktrees) })
        var readAt = plan.statusReadAt
        var dirty: Set<Repo> = []
        var tierEnds: Set<Int> = []
        for (index, job) in jobs.enumerated() where index == jobs.count - 1 || jobs[index + 1].tier != job.tier {
            tierEnds.insert(index + 1)
        }
        func flush() async {
            let repos = dirty.sorted { $0.slug < $1.slug }
            dirty = []
            for repo in repos {
                await emit([.worktreesListed(repo: repo, current[repo] ?? [])])
            }
        }
        var done = 0
        let measure = Perf.begin("repos.status")
        await Bounded.forEach(jobs, limit: limit) { job -> WorktreeStatus? in
            await runner.status(job.path, plan.sessionPaths.contains(job.path))
        } each: { index, status in
            guard !Task.isCancelled else { return }
            let job = jobs[index]
            done += 1
            readAt[job.path] = now()
            // A status git did not give leaves the known one, as before.
            if let status, let at = current[job.repo]?.firstIndex(where: { $0.path == job.path }) {
                let known = plan.known[job.repo]?.first { $0.path == job.path }?.status
                current[job.repo]?[at].status = status
                if status != known { dirty.insert(job.repo) }
            }
            if done % flushEvery == 0 || tierEnds.contains(done) { await flush() }
        }
        measure.end()
        guard !Task.isCancelled else { return nil }
        await flush()

        // 3. The repos' archives.
        let archiving = Perf.begin("repos.archives")
        await Bounded.forEach(plan.archiveRecords, limit: limit) { record in
            await (record, runner.archives(record))
        } each: { _, answer in
            guard !Task.isCancelled, let archives = answer.1 else { return }
            await emit([.archivesListed(repo: answer.0.repo, location: .local, archives)])
        }
        archiving.end()
        guard !Task.isCancelled else { return nil }
        return Outcome(lastCommits: commits, statusReadAt: readAt)
    }

    /// The last commit of each added (not main) worktree of `fresh` that still exists on disk, from `heads` in one call
    /// (or, when git cannot answer that, one by one).
    static func lastCommits(
        of fresh: [Worktree], heads: [String: String], record: RepoRecord, runner: RepoRescanner
    ) async -> [String: Date] {
        let interval = Perf.begin("repos.lastCommits")
        defer { interval.end() }
        let wanted = fresh.filter { !$0.isMain && record.location.isLocal && runner.exists($0.path) }
        guard !wanted.isEmpty else { return [:] }
        let shas = wanted.compactMap { heads[$0.path] }
        if let dates = await runner.commitDates(record, shas) {
            var result: [String: Date] = [:]
            for worktree in wanted {
                if let sha = heads[worktree.path], let date = dates[sha] { result[worktree.path] = date }
            }
            return result
        }
        var result: [String: Date] = [:]
        for worktree in wanted {
            if let date = await runner.lastCommit(worktree.path) { result[worktree.path] = date }
        }
        return result
    }

    /// Whether `listed` is what the domain holds already (the same worktrees, branches and HEADs; statuses are kept
    /// apart): then listing again changes nothing.
    static func matches(_ listed: [Worktree], _ known: [Worktree]) -> Bool {
        guard listed.count == known.count else { return false }
        func key(_ worktree: Worktree) -> [String] {
            [
                worktree.path,
                worktree.branch ?? "",
                worktree.head,
                "\(worktree.isMain)",
                worktree.location.hostName ?? "",
            ]
        }
        return listed.map(key) == known.map(key)
    }
}
