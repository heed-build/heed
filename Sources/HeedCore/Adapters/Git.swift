import Foundation

/// git, projected into the domain. Every call runs `git` off the main actor and returns domain values; raw output
/// never leaves this file.
public enum Git {
    // MARK: Reading

    /// The repo behind a checkout: `org/name` from the `origin` remote, else `local/<directory>`.
    public static func repo(at path: String, on location: Location = .local) async -> Repo {
        await repoAndHost(at: path, on: location).repo
    }

    /// The repo behind a checkout, and the host of its `origin` when that is not github.com (`BrowseHost`).
    public static func repoAndHost(
        at path: String,
        on location: Location = .local
    ) async -> (repo: Repo, otherHost: String?) {
        let url = try? await ProcessRunner.output(
            on: location, "git",
            ["-C", path, "remote", "get-url", "origin"],
            timeout: .seconds(5), caller: "git.repo"
        )
        let repo = url.flatMap { parseRemote($0) }
            ?? Repo(org: "local", name: URL(fileURLWithPath: path).lastPathComponent)
        return (repo, url.flatMap { BrowseHost.otherHost(of: $0) })
    }

    /// The repo a clone was forked from, when it has an `upstream` remote (the usual name for it); nil otherwise.
    public static func upstream(at path: String, on location: Location = .local) async -> Repo? {
        let url = try? await ProcessRunner.output(
            on: location, "git", ["-C", path, "remote", "get-url", "upstream"], timeout: .seconds(5),
            caller: "git.upstream"
        )
        return url.flatMap { parseRemote($0) }
    }

    /// `main` from `origin/HEAD`, falling back to `main`.
    public static func defaultBranch(at path: String, on location: Location = .local) async -> String {
        let ref = try? await ProcessRunner.output(
            on: location, "git", ["-C", path, "symbolic-ref", "--short", "refs/remotes/origin/HEAD"],
            timeout: .seconds(5), caller: "git.defaultBranch"
        )
        let name = ref?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "main" : String(name.split(separator: "/", maxSplits: 1).last ?? "main")
    }

    /// A record for the checkout at `path`, or nil when it is not a git repository's main checkout.
    public static func record(at path: String, on location: Location = .local) async -> RepoRecord? {
        guard let top = try? await ProcessRunner.output(
            on: location, "git", ["-C", path, "rev-parse", "--show-toplevel"], timeout: .seconds(5),
            caller: "git.record"
        ) else { return nil }
        let root = top.trimmingCharacters(in: .whitespacesAndNewlines)
        async let found = repoAndHost(at: root, on: location)
        async let branch = defaultBranch(at: root, on: location)
        let (repo, otherHost) = await found
        return await RepoRecord(
            repo: repo, path: root, defaultBranch: branch, location: location, otherHost: otherHost
        )
    }

    /// The repo and worktree a path is in, whichever worktree that is (a linked one resolves to its repo's main
    /// checkout through the shared git dir). Nil when the path is not inside a git worktree.
    public static func locate(_ path: String) async -> (record: RepoRecord, worktree: Worktree, all: [Worktree])? {
        guard let top = try? await ProcessRunner.output(
            "git", ["-C", path, "rev-parse", "--show-toplevel"], timeout: .seconds(5), caller: "git.locate"
        ), let common = try? await ProcessRunner.output(
            "git", ["-C", path, "rev-parse", "--path-format=absolute", "--git-common-dir"], timeout: .seconds(5),
            caller: "git.locate"
        ) else { return nil }
        let root = URL(fileURLWithPath: top.trimmingCharacters(in: .whitespacesAndNewlines)).standardizedFileURL.path
        let shared = URL(fileURLWithPath: common.trimmingCharacters(in: .whitespacesAndNewlines)).standardizedFileURL
        let main = shared.lastPathComponent == ".git" ? shared.deletingLastPathComponent().path : shared.path
        guard let record = await record(at: main), let all = try? await worktrees(of: record),
              let worktree = all.first(where: {
                  URL(fileURLWithPath: $0.path).standardizedFileURL.resolvingSymlinksInPath().path
                      == URL(fileURLWithPath: root).resolvingSymlinksInPath().path
              })
        else { return nil }
        return (record, worktree, all)
    }

    public static func worktrees(of record: RepoRecord) async throws -> [Worktree] {
        let output = try await ProcessRunner.output(
            on: record.location, "git", ["-C", record.path, "worktree", "list", "--porcelain"], caller: "git.worktrees"
        )
        return parseWorktrees(output, repo: record.repo).map { worktree in
            var worktree = worktree
            worktree.location = record.location
            return worktree
        }
    }

    /// The worktrees as `worktrees(of:)` lists them, and each one's full HEAD commit by path (`worktree list
    /// --porcelain`
    /// gives both in one call), for `commitDates`.
    public static func worktreesAndHeads(of record: RepoRecord) async throws
        -> (worktrees: [Worktree], heads: [String: String])
    {
        let output = try await ProcessRunner.output(
            on: record.location, "git", ["-C", record.path, "worktree", "list", "--porcelain"], caller: "git.worktrees"
        )
        let worktrees = parseWorktrees(output, repo: record.repo).map { worktree in
            var worktree = worktree
            worktree.location = record.location
            return worktree
        }
        return (worktrees, parseWorktreeHeads(output))
    }

    /// `worktree <path>` and `HEAD <sha>` of each block of `worktree list --porcelain`, by path. An unborn HEAD (all
    /// zeros) has no commit and is left out.
    public static func parseWorktreeHeads(_ porcelain: String) -> [String: String] {
        var heads: [String: String] = [:]
        for block in porcelain.components(separatedBy: "\n\n") {
            var path: String?
            var head: String?
            for line in block.split(separator: "\n") {
                if line.hasPrefix("worktree ") { path = String(line.dropFirst(9)) }
                if line.hasPrefix("HEAD ") { head = String(line.dropFirst(5)) }
            }
            if let path, let head, !head.allSatisfy({ $0 == "0" }) { heads[path] = head }
        }
        return heads
    }

    /// The committer date of each of `commits` (full hashes) in one call: what `git log -1 --format=%ct` says in a
    /// worktree whose HEAD it is. Nil when git could not be asked (a commit it does not have fails the whole call).
    public static func commitDates(of commits: [String], in record: RepoRecord) async -> [String: Date]? {
        let wanted = Array(Set(commits)).sorted()
        guard !wanted.isEmpty else { return [:] }
        guard let text = try? await ProcessRunner.output(
            on: record.location, "git", ["-C", record.path, "log", "--no-walk", "--format=%H %ct"] + wanted,
            timeout: .seconds(15), caller: "git.commitDates"
        ) else { return nil }
        return parseCommitDates(text)
    }

    /// `<hash> <unix seconds>` lines.
    public static func parseCommitDates(_ text: String) -> [String: Date] {
        var dates: [String: Date] = [:]
        for line in text.split(separator: "\n") {
            let fields = line.split(separator: " ")
            guard fields.count == 2, let seconds = TimeInterval(fields[1]) else { continue }
            dates[String(fields[0])] = Date(timeIntervalSince1970: seconds)
        }
        return dates
    }

    /// `withSize`: also how much it changed against its base (one more git call, so only for open sessions'
    /// worktrees).
    public static func status(
        at path: String, on location: Location = .local, withSize: Bool = false
    ) async throws -> WorktreeStatus {
        let output = try await ProcessRunner.output(
            on: location, "git", ["--no-optional-locks", "-C", path, "status", "--porcelain=v2", "--branch"],
            timeout: .seconds(10),
            caller: "git.status"
        )
        var status = parseStatus(output)
        if withSize, let stat = try? await ProcessRunner.output(
            on: location, "git", ["-C", path, "diff", "--numstat", "--merge-base", "origin/HEAD"],
            timeout: .seconds(10), caller: "git.size"
        ) {
            let size = parseNumStat(stat)
            status.files = size.paths.count
            status.added = size.added
            status.removed = size.removed
            status.paths = Array(size.paths.prefix(WorktreeStatus.pathLimit))
        }
        return status
    }

    /// `120\t8\tdocs/a.md` a line: lines added, removed, the path (`-` for a binary file's counts).
    public static func parseNumStat(_ text: String) -> (added: Int, removed: Int, paths: [String]) {
        var added = 0, removed = 0
        var paths: [String] = []
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3 else { continue }
            added += Int(parts[0]) ?? 0
            removed += Int(parts[1]) ?? 0
            paths.append(String(parts[2]))
        }
        return (added, removed, paths)
    }

    /// ` 3 files changed, 120 insertions(+), 8 deletions(-)`; nothing changed reads as zeros.
    public static func parseShortStat(_ text: String) -> (files: Int, added: Int, removed: Int) {
        func number(before word: String) -> Int {
            guard let range = text.range(of: #"(\d+) "# + word, options: .regularExpression) else { return 0 }
            return Int(text[range].prefix { $0.isNumber }) ?? 0
        }
        return (number(before: "file"), number(before: "insertion"), number(before: "deletion"))
    }

    /// What is uncommitted in a worktree and its commit (`FileActivity`): a swarm worker's progress, polled.
    public static func fileActivity(at path: String, on location: Location = .local) async throws -> FileActivity {
        async let status = ProcessRunner.output(
            on: location, "git", ["-C", path, "status", "--porcelain"], timeout: .seconds(10), caller: "git.activity"
        )
        async let stat = ProcessRunner.output(
            on: location, "git", ["-C", path, "diff", "--stat", "HEAD"], timeout: .seconds(10), caller: "git.activity"
        )
        let head = try? await ProcessRunner.output(
            on: location, "git", ["-C", path, "rev-parse", "HEAD"], timeout: .seconds(5), caller: "git.activity"
        )
        return try await FileActivity.parse(status: status, diffStat: stat, head: head)
    }

    // MARK: Changing

    /// Adds a worktree on a new branch `branch` from `origin/<base>` (fetched first, best effort, so the branch starts
    /// from what is on GitHub rather than a stale local ref).
    public static func addWorktree(
        _ record: RepoRecord, path: String, branch: String, base: String
    ) async throws -> Worktree {
        let location = record.location
        _ = try? await ProcessRunner.run(
            on: location,
            "git",
            ["-C", record.path, "fetch", "origin", base],
            timeout: .seconds(30), caller: "git.addWorktree"
        )
        let hasRemote = await (try? ProcessRunner.run(
            on: location, "git", ["-C", record.path, "rev-parse", "--verify", "--quiet", "origin/\(base)"],
            timeout: .seconds(5), caller: "git.addWorktree"
        ))?.succeeded ?? false
        let parent = (path as NSString).deletingLastPathComponent
        if location.isLocal {
            try FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
        } else {
            _ = try await ProcessRunner.output(on: location, "mkdir", ["-p", parent], caller: "git.addWorktree")
        }
        _ = try await ProcessRunner.output(
            on: location, "git",
            ["-C", record.path, "worktree", "add", "-b", branch, path, hasRemote ? "origin/\(base)" : base],
            caller: "git.addWorktree"
        )
        // On a host `path` may start with ~: keep the worktree's real path.
        let top = try await ProcessRunner.output(
            on: location,
            "git",
            ["-C", path, "rev-parse", "--show-toplevel"],
            caller: "git.addWorktree"
        )
        let head = try await ProcessRunner.output(
            on: location,
            "git",
            ["-C", path, "rev-parse", "--short", "HEAD"],
            caller: "git.addWorktree"
        )
        return Worktree(
            repo: record.repo, path: top.trimmingCharacters(in: .whitespacesAndNewlines), branch: branch,
            head: head.trimmingCharacters(in: .whitespacesAndNewlines), isMain: false, status: WorktreeStatus(),
            location: location
        )
    }

    /// A run's worktree, on its own branch `runBranch` (`heed/get-it-green/<branch>`: git checks a branch out once,
    /// and the PR's is in the session's worktree), started at the remote's tip of `branch` and tracking it. The run
    /// pushes to the PR's branch with `git push origin HEAD:<branch>`. Returns its real path.
    /// `foreign`: the branch was written by someone heed does not trust (`ExternalGate`), so everything git does with
    /// it
    /// runs under `foreignTreeConfig` (no hooks, no file system monitor, no LFS) with links written as plain files, and
    /// the tree is made with `--no-checkout` and checked out after, as `addPullWorktree` does. A trusted branch keeps
    /// git's normal behaviour.
    public static func addRunWorktree(
        _ record: RepoRecord, path: String, branch: String, runBranch: String, foreign: Bool = false
    ) async throws -> String {
        let location = record.location
        let safe = foreign ? foreignTreeConfig + ["-c", "core.symlinks=false"] : []
        _ = try? await ProcessRunner.run(
            on: location, "git", safe + ["-C", record.path, "fetch", "origin", branch], timeout: .seconds(30),
            caller: "git.addRunWorktree"
        )
        let hasRemote = await (try? ProcessRunner.run(
            on: location, "git", ["-C", record.path, "rev-parse", "--verify", "--quiet", "origin/\(branch)"],
            timeout: .seconds(5), caller: "git.addRunWorktree"
        ))?.succeeded ?? false
        let parent = (path as NSString).deletingLastPathComponent
        if location.isLocal {
            try FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
        } else {
            _ = try await ProcessRunner.output(on: location, "mkdir", ["-p", parent], caller: "git.addRunWorktree")
        }
        _ = try await ProcessRunner.output(
            on: location, "git",
            // -B: a branch left behind by an earlier helper starts over.
            safe + ["-C", record.path, "worktree", "add"] + (foreign ? ["--no-checkout"] : [])
                + ["-B", runBranch, path, hasRemote ? "origin/\(branch)" : branch],
            caller: "git.addRunWorktree"
        )
        if foreign {
            _ = try await ProcessRunner.output(
                on: location, "git", safe + ["-C", path, "checkout", "--quiet", "--force", "HEAD"],
                timeout: .seconds(120), caller: "git.addRunWorktree"
            )
        }
        if hasRemote {
            _ = try? await ProcessRunner.run(
                on: location, "git", ["-C", path, "branch", "--set-upstream-to", "origin/\(branch)"],
                timeout: .seconds(5), caller: "git.addRunWorktree"
            )
        }
        let top = try await ProcessRunner.output(
            on: location,
            "git",
            ["-C", path, "rev-parse", "--show-toplevel"],
            caller: "git.addRunWorktree"
        )
        return top.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The git words that fetch a PR's head from GitHub's own ref for it (`refs/pull/<n>/head`), which holds the PR's
    /// code whether it is on a branch of the repo or of a fork.
    public static func pullFetchArguments(clone: String, number: Int, remote: String = "origin") -> [String] {
        ["-C", clone, "fetch", "--quiet", remote, "+refs/pull/\(number)/head"]
    }

    /// The remotes of a clone with the repo each one's address names: `name url` per `remote.<name>.url`.
    public static func remotes(at path: String, on location: Location = .local) async -> [(name: String, repo: Repo)] {
        guard let lines = try? await ProcessRunner.output(
            on: location, "git", ["-C", path, "config", "--get-regexp", #"^remote\..*\.url$"#], timeout: .seconds(5),
            caller: "git.remotes"
        ) else { return [] }
        return lines.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
            guard parts.count == 2, parts[0].hasPrefix("remote."), parts[0].hasSuffix(".url"),
                  let repo = parseRemote(parts[1]) else { return nil }
            return (String(parts[0].dropFirst("remote.".count).dropLast(".url".count)), repo)
        }
    }

    /// The remote to fetch a pull request of `pull` from: `origin` when it is that repo (or when nothing says which
    /// repo the pull request is in), else the remote whose address is that repo (a fork's `upstream`). Throws, in plain
    /// words, when `origin` is another repo and no remote is the pull request's.
    public static func pullRemote(for pull: Repo?, in record: RepoRecord) async throws -> String {
        guard let pull, !sameRepo(pull, record.repo) else { return "origin" }
        let remotes = await remotes(at: record.path, on: record.location)
        if let found = remotes.first(where: { sameRepo($0.repo, pull) }) { return found.name }
        throw GitHub.Failure(
            description: "origin is \(record.repo.slug), the pull request is in \(pull.slug): add that remote "
                + "(git remote add upstream https://github.com/\(pull.slug).git)"
        )
    }

    private static func sameRepo(_ a: Repo, _ b: Repo) -> Bool {
        a.org.caseInsensitiveCompare(b.org) == .orderedSame && a.name.caseInsensitiveCompare(b.name) == .orderedSame
    }

    /// What git is told, for every command that fetches or checks out a pull request's head, which is someone else's
    /// tree: no hook runs (a `core.hooksPath` of `.husky` or `.githooks` is read from the tree being checked out), no
    /// file system monitor starts, the wire protocol is the one with fewer surprises, and LFS neither smudges nor
    /// reaches the host its `.lfsconfig` names.
    public static let foreignTreeConfig = [
        "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false", "-c", "protocol.version=2",
        "-c", "filter.lfs.smudge=", "-c", "filter.lfs.process=", "-c", "filter.lfs.required=false",
    ]

    /// A run's worktree at a PR's head as GitHub has it (`refs/pull/<n>/head`, fetched), on its own branch
    /// `runBranch`, tracking nothing: a review reads it and pushes nowhere. Returns its real path. The tree is made
    /// with `--no-checkout` and checked out after, both under `foreignTreeConfig`; `untrusted` also makes git write a
    /// symlink as a plain file holding its target (`core.symlinks=false`), so a head from a stranger that commits
    /// `../../.ssh/id_rsa` as a link has nothing to follow.
    public static func addPullWorktree(
        _ record: RepoRecord, path: String, number: Int, runBranch: String, untrusted: Bool = false,
        pinnedHead: String? = nil, pullRepo: Repo? = nil
    ) async throws -> String {
        let location = record.location
        let safe = foreignTreeConfig + (untrusted ? ["-c", "core.symlinks=false"] : [])
        // `origin` is the repo that owns the pull request unless the checkout is a fork of it: then its own remote is.
        let remote = try await pullRemote(for: pullRepo, in: record)
        _ = try await ProcessRunner.output(
            on: location, "git",
            foreignTreeConfig + pullFetchArguments(clone: record.path, number: number, remote: remote),
            timeout: .seconds(60), caller: "git.addPullWorktree"
        )
        let head = try await ProcessRunner.output(
            on: location, "git", ["-C", record.path, "rev-parse", "FETCH_HEAD"], caller: "git.addPullWorktree"
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        // Trust was decided on one commit: a head pushed since then is someone's new code, not what was checked.
        if let pinnedHead, !pinnedHead.isEmpty, head != pinnedHead {
            throw GitHub.Failure(
                description: "the pull request changed since heed checked who wrote it (\(pinnedHead.prefix(7)) became "
                    + "\(head.prefix(7))): start again"
            )
        }
        let parent = (path as NSString).deletingLastPathComponent
        if location.isLocal {
            try FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
        } else {
            _ = try await ProcessRunner.output(on: location, "mkdir", ["-p", parent], caller: "git.addPullWorktree")
        }
        _ = try await ProcessRunner.output(
            on: location, "git",
            safe + ["-C", record.path, "worktree", "add", "--no-checkout", "-B", runBranch, path, head],
            timeout: .seconds(60), caller: "git.addPullWorktree"
        )
        _ = try await ProcessRunner.output(
            on: location, "git", safe + ["-C", path, "checkout", "--quiet", "--force", "HEAD"], timeout: .seconds(120),
            caller: "git.addPullWorktree"
        )
        let top = try await ProcessRunner.output(
            on: location, "git", ["-C", path, "rev-parse", "--show-toplevel"], caller: "git.addPullWorktree"
        )
        return top.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Removes a worktree heed made for itself (a run's), changes and all, and its branch. Nothing is archived
    /// (`Archive`): a run's work is on the pull request's branch, and `RunCleanup` keeps a leftover that has any other.
    /// Returns why the worktree could not be removed, or nil when it is gone (a missing path counts as gone).
    @discardableResult
    public static func removeWorktree(_ record: RepoRecord, path: String, branch: String? = nil) async -> String? {
        let result = try? await ProcessRunner.run(
            on: record.location, "git", ["-C", record.path, "worktree", "remove", "--force", path],
            timeout: .seconds(30), caller: "git.removeWorktree"
        )
        var problem: String?
        if result?.succeeded != true, !record.location.isLocal || FileManager.default.fileExists(atPath: path) {
            let said = result.map { $0.stderr.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            problem = said.isEmpty ? "git did not remove it" : said
        }
        // A worktree that is still there keeps its branch checked out: deleting the branch would only fail.
        if problem == nil, let branch {
            _ = try? await ProcessRunner.run(
                on: record.location, "git", ["-C", record.path, "branch", "-D", branch], timeout: .seconds(10),
                caller: "git.removeWorktree"
            )
        }
        return problem
    }

    /// The remote's commit for `branch`, fetched fresh; nil when it has none.
    public static func remoteSHA(_ record: RepoRecord, branch: String) async -> String? {
        _ = try? await ProcessRunner.run(
            on: record.location, "git", ["-C", record.path, "fetch", "origin", branch], timeout: .seconds(30),
            caller: "git.remoteSHA"
        )
        let sha = try? await ProcessRunner.output(
            on: record.location, "git", ["-C", record.path, "rev-parse", "--verify", "--quiet", "origin/\(branch)"],
            caller: "git.remoteSHA"
        )
        return sha?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    /// Commits in `to` that are not in `from`.
    public static func commitCount(_ record: RepoRecord, from: String, to: String) async -> Int {
        let text = try? await ProcessRunner.output(
            on: record.location, "git", ["-C", record.path, "rev-list", "--count", "\(from)..\(to)"],
            caller: "git.commitCount"
        )
        return Int(text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
    }

    /// Commits on `branch` made since it was created that no remote has: the work that would be lost with it. The
    /// branch's
    /// first reflog entry is where it started (for a pull request's worktree, the pull request's own head).
    public static func unpushedSinceCreation(_ record: RepoRecord, branch: String) async -> Int {
        let log = await (try? ProcessRunner.output(
            on: record.location, "git", ["-C", record.path, "reflog", "show", "--format=%H", branch],
            caller: "git.unpushed"
        )) ?? ""
        let start = log.split(separator: "\n").last.map(String.init)?.trimmingCharacters(in: .whitespaces)
        var arguments = ["-C", record.path, "rev-list", "--count", branch]
        if let start, !start.isEmpty { arguments.append(contentsOf: ["^" + start]) }
        arguments.append(contentsOf: ["--not", "--remotes"])
        let text = try? await ProcessRunner.output(on: record.location, "git", arguments, caller: "git.unpushed")
        return Int(text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
    }

    /// Branches a run made (`heed/get-it-green/*`, `heed/get-it-merged/*`), with the worktree each is checked out in.
    public static func runBranches(_ record: RepoRecord) async -> [(branch: String, worktree: String?)] {
        let refs = await (try? ProcessRunner.output(
            on: record.location, "git",
            ["-C", record.path, "for-each-ref", "--format=%(refname:short)", "refs/heads/heed/"],
            caller: "git.runBranches"
        )) ?? ""
        let porcelain = await (try? ProcessRunner.output(
            on: record.location, "git", ["-C", record.path, "worktree", "list", "--porcelain"],
            caller: "git.runBranches"
        )) ?? ""
        var checkedOut: [String: String] = [:]
        var path: String?
        for line in porcelain.split(separator: "\n").map(String.init) {
            if line.hasPrefix("worktree ") { path = String(line.dropFirst("worktree ".count)) }
            if line.hasPrefix("branch refs/heads/"),
               let path { checkedOut[String(line.dropFirst("branch refs/heads/".count))] = path }
        }
        return refs.split(separator: "\n").map(String.init).filter(Runs.isRunBranch).map { ($0, checkedOut[$0]) }
    }

    /// Brings a worktree up to its upstream when it has no changes of its own and can fast-forward (after a helper
    /// pushed to its branch). True when it moved.
    @discardableResult
    public static func fastForwardIfClean(at path: String, on location: Location = .local) async -> Bool {
        guard let status = try? await self.status(at: path, on: location),
              status.changedFiles == 0, status.untrackedFiles == 0, status.ahead == 0
        else { return false }
        _ = try? await ProcessRunner.run(
            on: location,
            "git",
            ["-C", path, "fetch"],
            timeout: .seconds(30),
            caller: "git.fastForward"
        )
        let result = try? await ProcessRunner.run(
            on: location, "git", ["-C", path, "merge", "--ff-only", "@{u}"], timeout: .seconds(30),
            caller: "git.fastForward"
        )
        return result?.succeeded ?? false
    }

    /// What the worktree menu's two actions answer: it worked, or why git said no (its own words, one line).
    public enum Outcome: Equatable, Sendable {
        case done(String)
        case refused(String)
    }

    /// Brings a worktree to its upstream by a fast-forward and nothing else: a branch that has diverged is refused, not
    /// merged, and local changes git cannot carry over stop it. The user asked for it (the worktree menu).
    public static func updateFromUpstream(at path: String, on location: Location = .local) async -> Outcome {
        _ = try? await ProcessRunner.run(
            on: location, "git", ["-C", path, "fetch"], timeout: .seconds(60), caller: "git.update"
        )
        guard let result = try? await ProcessRunner.run(
            on: location, "git", WorktreeMenu.updateArguments(path: path), timeout: .seconds(60), caller: "git.update"
        ) else { return .refused("git did not answer") }
        return result.succeeded ? .done("up to date with its upstream") : .refused(oneLine(
            result.stderr,
            "could not fast-forward"
        ))
    }

    /// Pushes the branch to its own name on `origin`, never forced; the first push sets its upstream.
    public static func pushOwnBranch(
        at path: String, branch: String, hasUpstream: Bool, on location: Location = .local
    ) async -> Outcome {
        guard let result = try? await ProcessRunner.run(
            on: location, "git", WorktreeMenu.pushArguments(path: path, branch: branch, hasUpstream: hasUpstream),
            timeout: .seconds(120), caller: "git.push"
        ) else { return .refused("git did not answer") }
        return result.succeeded ? .done("pushed \(branch)") : .refused(oneLine(result.stderr, "could not push"))
    }

    /// The last line git wrote that says something, for a message that has room for one.
    static func oneLine(_ text: String, _ fallback: String) -> String {
        text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .last { !$0.isEmpty && !$0.hasPrefix("hint:") } ?? fallback
    }

    /// A worktree brought back for a reopened session, and what it was made from.
    public struct Restored: Sendable {
        public var worktree: Worktree
        /// `heed/archive/<branch>` when the branch was gone and its archive brought it back; nil from the branch.
        public var archive: String?
        /// The archive's uncommitted changes were put back.
        public var changes: Bool
    }

    /// Re-adds a worktree on `branch` for a reopened session whose worktree was removed, where its repo lives: from the
    /// local branch when it is still there, else from its archive ref (`refs/heed/archive/<branch>`, the branch made
    /// again there), else from the remote's branch. The archive's uncommitted changes come back as changes when they
    /// were saved on top of what is checked out.
    /// `foreign`: the session started from an external contributor's work, so its branch may hold their commits: git
    /// runs with no hooks, no file system monitor, no LFS and links written as plain files (`foreignTreeConfig`), as
    /// when a pull request's head is checked out.
    public static func restoreWorktree(
        _ record: RepoRecord, path: String, branch: String, foreign: Bool = false
    ) async throws -> Restored {
        let location = record.location
        let config = foreign ? foreignTreeConfig + ["-c", "core.symlinks=false"] : []
        func git(_ directory: String, _ arguments: [String]) async throws -> String {
            try await ProcessRunner.output(
                on: location, "git", config + ["-C", directory] + arguments, caller: "git.restoreWorktree"
            ).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func exists(_ ref: String) async -> String? {
            try? await git(record.path, ["rev-parse", "--verify", "--quiet", ref]).nilIfEmpty
        }
        let parent = (path as NSString).deletingLastPathComponent
        if location.isLocal {
            try FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
        } else {
            _ = try await ProcessRunner.output(on: location, "mkdir", ["-p", parent], caller: "git.restoreWorktree")
        }
        let archiveRef = Archive.refName(for: branch)
        var archive: String?
        if await exists("refs/heads/\(branch)") != nil {
            _ = try await git(record.path, ["worktree", "add", path, branch])
        } else if let saved = await exists(archiveRef + "^{commit}") {
            _ = try await git(record.path, ["worktree", "add", "-b", branch, path, saved])
            if await exists("refs/remotes/origin/\(branch)") != nil {
                _ = try? await git(path, ["branch", "--set-upstream-to", "origin/\(branch)"])
            }
            archive = "heed/archive/\(branch)"
        } else {
            // git makes the branch from origin's when there is one.
            _ = try await git(record.path, ["worktree", "add", path, branch])
        }
        // On a host `path` may start with ~: keep the worktree's real path.
        let top = location.isLocal ? path : try await git(path, ["rev-parse", "--show-toplevel"])
        let head = try await git(path, ["rev-parse", "HEAD"])
        var changes = false
        if let wip = await exists(archiveRef + Archive.wipSuffix + "^{commit}"),
           await exists(wip + "^") == head
        {
            // Two-tree merge from HEAD to the snapshot (deletions too), then the index back to HEAD: the work is
            // uncommitted again, as it was.
            _ = try await git(path, ["read-tree", "-m", "-u", "HEAD", wip])
            _ = try await git(path, ["reset", "-q"])
            changes = true
        }
        let worktree = Worktree(
            repo: record.repo, path: top, branch: branch, head: String(head.prefix(7)), isMain: false,
            status: WorktreeStatus(), location: location
        )
        return Restored(worktree: worktree, archive: archive, changes: changes)
    }

    // MARK: Parsing (pure, tested)

    /// `git@github.com:org/name.git`, `https://github.com/org/name(.git)`, `ssh://git@host/org/name`.
    public static func parseRemote(_ url: String) -> Repo? {
        var text = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasSuffix(".git") { text.removeLast(4) }
        if text.hasSuffix("/") { text.removeLast() }
        let path: Substring
        if let range = text.range(of: "://") {
            let afterScheme = text[range.upperBound...]
            guard let slash = afterScheme.firstIndex(of: "/") else { return nil }
            path = afterScheme[afterScheme.index(after: slash)...]
        } else if let colon = text.firstIndex(of: ":") {
            path = text[text.index(after: colon)...]
        } else {
            return nil
        }
        let parts = path.split(separator: "/")
        guard parts.count >= 2 else { return nil }
        return Repo(org: String(parts[parts.count - 2]), name: String(parts[parts.count - 1]))
    }

    public static func parseWorktrees(_ porcelain: String, repo: Repo) -> [Worktree] {
        var result: [Worktree] = []
        // git lists the main worktree first; a bare repo has none, and its first linked worktree is not it.
        for (index, block) in porcelain.components(separatedBy: "\n\n").enumerated() {
            var path: String?
            var head = ""
            var branch: String?
            var bare = false
            for line in block.split(separator: "\n") {
                if line.hasPrefix("worktree ") {
                    path = String(line.dropFirst(9))
                } else if line.hasPrefix("HEAD ") {
                    head = String(line.dropFirst(5).prefix(7))
                } else if line.hasPrefix("branch ") {
                    branch = String(line.dropFirst(7)).replacingOccurrences(of: "refs/heads/", with: "")
                } else if line == "bare" {
                    bare = true
                }
            }
            guard let path, !bare else { continue }
            result.append(Worktree(repo: repo, path: path, branch: branch, head: head, isMain: index == 0))
        }
        return result
    }

    public static func parseStatus(_ porcelain: String) -> WorktreeStatus {
        var status = WorktreeStatus()
        for line in porcelain.split(separator: "\n") {
            if line.hasPrefix("# branch.upstream ") {
                status.upstream = String(line.dropFirst(18))
            } else if line.hasPrefix("# branch.ab ") {
                for part in line.dropFirst(12).split(separator: " ") {
                    if part.hasPrefix("+") { status.ahead = Int(part.dropFirst()) ?? 0 }
                    if part.hasPrefix("-") { status.behind = Int(part.dropFirst()) ?? 0 }
                }
            } else if line.hasPrefix("1 ") || line.hasPrefix("2 ") || line.hasPrefix("u ") {
                status.changedFiles += 1
            } else if line.hasPrefix("? ") {
                status.untrackedFiles += 1
            }
        }
        return status
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
