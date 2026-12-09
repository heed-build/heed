import Foundation

/// GitHub, only through `gh`, projected into the domain. Every call runs off the main actor; raw JSON never leaves
/// this file. GraphQL answers can be partial (SAML-protected orgs the token is not authorized for): those items are
/// skipped and counted, never fatal.
public enum GitHub {
    public struct Fetched<Value: Sendable>: Sendable {
        public var value: Value
        /// Items GitHub withheld (SAML).
        public var hidden: Int
        /// Tracked PRs the fetch could not read, each with why (a call that failed, an answer that left it out).
        public var unrefreshed: [PullRef: String] = [:]
    }

    public struct Failure: Error, CustomStringConvertible {
        public let description: String
    }

    // MARK: Sync

    /// A sync of `parts` (all of them by default): your open PRs (plus `tracked` ones) and the issues assigned to you
    /// or mentioning you, fetched concurrently. The parts not asked for keep their `previous` data; the login is
    /// fetched once, and again on a full sync. Throws only when gh itself is unusable (missing, signed out, offline).
    public static func sync(
        parts: Set<GitHubPart> = Set(GitHubPart.allCases),
        tracked: [PullRef],
        previous: GitHubState,
        maxAgeDays: Int = 0,
        now: Date = Date(),
        caller: String
    ) async throws -> GitHubState {
        let full = parts == Set(GitHubPart.allCases)
        async let viewer = fetch(full || previous.viewer == nil) { try await viewer(caller: caller) }
        async let pulls = fetch(parts.contains(.pulls)) { try await pullRequests(
            tracked: tracked, maxAgeDays: maxAgeDays, now: now, caller: caller
        ) }
        async let issues = fetch(parts.contains(.issues)) { try await self.issues(
            maxAgeDays: maxAgeDays, now: now, caller: caller
        ) }
        let login = try await viewer ?? previous.viewer
        let fetchedPulls = try await pulls
        let fetchedIssues = try await issues
        let hidden = (fetchedPulls?.hidden ?? 0) + (fetchedIssues?.hidden ?? 0)
        let unrefreshed = fetchedPulls?.unrefreshed ?? [:]
        // A partial sync that saw nothing hidden says nothing about the parts it skipped.
        let status: SyncStatus = if hidden > 0 || !unrefreshed.isEmpty {
            .partial(hidden: hidden, note: partialNote(hidden: hidden, unrefreshed: unrefreshed))
        } else if !full, case .partial = previous.status {
            previous.status
        } else {
            .ok
        }
        var state = GitHubState(
            viewer: login, issues: fetchedIssues?.value ?? previous.issues,
            pulls: fetchedPulls.map { keeping(tracked, from: previous.pulls, in: $0.value) } ?? previous.pulls,
            syncedAt: now, status: status
        )
        // Each summary says when it was read: the ones this fetch brought now, the ones it kept when they were.
        let read = Set(fetchedPulls?.value.map(\.ref) ?? [])
        for pull in state.pulls {
            let key = pull.ref.description
            if read.contains(pull.ref) { state.pullSyncedAt[key] = now } else if let was = previous.pullSyncedAt[key] {
                state.pullSyncedAt[key] = was
            }
        }
        return state
    }

    static func partialNote(hidden: Int, unrefreshed: [PullRef: String]) -> String {
        var notes: [String] = []
        if hidden > 0 {
            notes.append(
                "\(hidden) item\(hidden == 1 ? "" : "s") hidden by SAML: authorize the GitHub CLI for that org (gh auth refresh, or github.com/settings/applications)"
            )
        }
        if !unrefreshed.isEmpty {
            let why = Set(unrefreshed.values).sorted().prefix(2).joined(separator: "; ")
            notes.append(
                "\(unrefreshed.count) tracked PR\(unrefreshed.count == 1 ? "" : "s") not refreshed (showing what was last read): \(why)"
            )
        }
        return notes.joined(separator: ". ")
    }

    /// `pulls` with the summaries `previous` holds of the `tracked` PRs the fetch did not bring: a stale card beats a
    /// bare one, and a detail fetch refreshes it.
    static func keeping(_ tracked: [PullRef], from previous: [PullRequest], in pulls: [PullRequest]) -> [PullRequest] {
        let have = Set(pulls.map(\.ref))
        let wanted = Set(tracked)
        return pulls + previous.filter { wanted.contains($0.ref) && !have.contains($0.ref) }
    }

    private static func fetch<T: Sendable>(_ wanted: Bool, _ body: () async throws -> T) async throws -> T? {
        wanted ? try await body() : nil
    }

    public static func viewer(caller: String) async throws -> String {
        let result = try await gh(
            ["api", "user", "--jq", ".login"], operation: "GET user", timeout: .seconds(20), caller: caller
        )
        guard result.succeeded else { throw Failure(description: Self.explain(result)) }
        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The search for your open PRs. It never carries the age cap: these PRs also feed sessions' rails, goals and
    /// the pilot, so an old open PR of yours must still be fetched.
    static func pullSearchText(maxAgeDays _: Int, now _: Date) -> String {
        "is:open is:pr author:@me archived:false"
    }

    static func searchText(_ base: String, maxAgeDays: Int, now: Date) -> String {
        AttentionAge.qualifier(days: maxAgeDays, now: now).map { "\(base) \($0)" } ?? base
    }

    /// How many tracked PRs one query asks for.
    static let trackedChunk = 10

    private struct TrackedAnswer: Sendable {
        let refs: [PullRef]
        let data: Data?
        let failure: String?
    }

    public static func pullRequests(
        tracked: [PullRef], maxAgeDays: Int = 0, now: Date = Date(), caller: String
    ) async throws -> Fetched<[PullRequest]> {
        let mine = try await graphql(
            pullSearchQuery, operation: "pullSearch",
            variables: ["q": pullSearchText(maxAgeDays: maxAgeDays, now: now)],
            caller: caller
        )
        var (pulls, hidden) = parsePullSearch(mine)
        let found = Set(pulls.map(\.ref))
        var seen = Set<PullRef>()
        let missing = tracked.filter { !found.contains($0) && seen.insert($0).inserted }
        var unrefreshed: [PullRef: String] = [:]
        if !missing.isEmpty {
            // A merged or closed PR is not in the open search, so this is the only read of it. One query for all of
            // them is one failure for all of them (a timeout, one repo gh cannot see): ask in small chunks, and
            // name what no chunk could read, instead of leaving it open in the cache and saying nothing.
            let perf = Perf.begin("github.trackedPulls")
            defer { perf.end() }
            let chunks = stride(from: 0, to: missing.count, by: trackedChunk).map {
                Array(missing[$0 ..< min($0 + trackedChunk, missing.count)])
            }
            let answers = await withTaskGroup(of: TrackedAnswer.self) { group in
                for refs in chunks {
                    group.addTask {
                        do {
                            let data = try await graphql(
                                trackedPullsQuery(refs), operation: "trackedPulls", variables: [:], caller: caller
                            )
                            return TrackedAnswer(refs: refs, data: data, failure: nil)
                        } catch {
                            return TrackedAnswer(refs: refs, data: nil, failure: "\(error)")
                        }
                    }
                }
                var all: [TrackedAnswer] = []
                for await answer in group {
                    all.append(answer)
                }
                return all
            }
            for answer in answers {
                guard let data = answer.data else {
                    for ref in answer.refs {
                        unrefreshed[ref] = answer.failure ?? "no answer"
                    }
                    continue
                }
                let (extra, extraHidden) = parseTrackedPulls(data, refs: answer.refs)
                pulls += extra
                hidden += extraHidden
                let got = Set(extra.map(\.ref))
                for ref in answer.refs where !got.contains(ref) {
                    unrefreshed[ref] = "GitHub left it out of its answer (deleted, or a repo gh cannot see)"
                }
            }
        }
        return Fetched(value: pulls.sorted { $0.updatedAt > $1.updatedAt }, hidden: hidden, unrefreshed: unrefreshed)
    }

    /// How many issues one search reads at most (four pages of 50), newest update first.
    public static let issueSearchCap = 200

    /// Issues assigned to you or mentioning you, anywhere.
    public static func issues(
        maxAgeDays: Int = 0, now: Date = Date(), caller: String
    ) async throws -> Fetched<[Issue]> {
        let base = issueSearchBase(maxAgeDays: maxAgeDays, now: now)
        async let assigned = search("\(base) assignee:@me", caller: caller)
        async let mentioned = search("\(base) mentions:@me", caller: caller)
        let mine = try await assigned
        let mentions = try await mentioned
        let merged = mergeIssues(assigned: mine.issues, mentioned: mentions.issues)
        return Fetched(value: merged, hidden: mine.hidden + mentions.hidden)
    }

    static func issueSearchBase(maxAgeDays: Int, now: Date) -> String {
        searchText("is:open is:issue archived:false", maxAgeDays: maxAgeDays, now: now)
    }

    struct SearchResult {
        var issues: [Issue] = []
        var hidden = 0
        var total: Int?
        var capped = false
    }

    /// One issue search, page after page (`after:` the last cursor) up to `cap`, newest update first.
    static func search(_ query: String, cap: Int = issueSearchCap, caller: String) async throws -> SearchResult {
        try await searchPages(cap: cap) { cursor in
            var variables = ["q": "\(query) sort:updated-desc"]
            if let cursor { variables["after"] = cursor }
            return try await graphql(issueSearchQuery, operation: "issueSearch", variables: variables, caller: caller)
        }
    }

    /// Asks `page` for the first page, then for the one after each cursor, until there is none or `cap` issues are in.
    static func searchPages(cap: Int, _ page: (String?) async throws -> Data) async throws -> SearchResult {
        var result = SearchResult()
        var cursor: String?
        repeat {
            let data = try await page(cursor)
            let (issues, hidden) = parseIssueSearch(data)
            let info = searchPage(data)
            result.issues += issues
            result.hidden += hidden
            result.total = info.total ?? result.total
            cursor = info.next
        } while cursor != nil && result.issues.count < cap
        result.capped = cursor != nil
        result.issues = Array(result.issues.prefix(cap))
        return result
    }

    /// A search answer's `issueCount`, and the cursor of the next page when there is one.
    static func searchPage(_ data: Data) -> (total: Int?, next: String?) {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let search = (json?["data"] as? [String: Any])?["search"] as? [String: Any]
        let info = search?["pageInfo"] as? [String: Any]
        let next = info?["hasNextPage"] as? Bool == true ? info?["endCursor"] as? String : nil
        return (search?["issueCount"] as? Int, next)
    }

    /// One entry per issue, flagged with how it involves you; newest first.
    static func mergeIssues(assigned: [Issue], mentioned: [Issue]) -> [Issue] {
        var byID: [String: Issue] = [:]
        for issue in mentioned {
            var merged = byID[issue.id] ?? issue
            merged.mentioned = true
            byID[issue.id] = merged
        }
        for issue in assigned {
            var merged = byID[issue.id] ?? issue
            merged.assigned = true
            byID[issue.id] = merged
        }
        return byID.values.sorted { $0.updatedAt == $1.updatedAt ? $0.id < $1.id : $0.updatedAt > $1.updatedAt }
    }

    /// Comments on an issue or PR (they share the issue comments API).
    public static func comment(repo: Repo, number: Int, body: String, caller: String) async throws {
        let result = try await gh(
            ["api", "-X", "POST", "repos/\(repo.slug)/issues/\(number)/comments", "-f", "body=\(body)"],
            operation: "POST issues/comments", write: true, shown: [
                "api", "-X", "POST", "repos/\(repo.slug)/issues/\(number)/comments", "-f", "body=…",
            ], timeout: .seconds(30), caller: caller
        )
        guard result.succeeded else { throw Failure(description: Self.explain(result)) }
    }

    /// Runs a GraphQL query. gh exits non-zero when the answer carries errors, even with data; the data is returned
    /// as long as there is some.
    ///
    /// Every query also asks for its `rateLimit` (cost and what remains), which the call log keeps; `operation` names
    /// it there, in place of the query text.
    ///
    /// `note` is kept with the call beside the variables (`CallRetry`: the page size, and which retry it was).
    static func graphql(
        _ query: String, operation: String, variables: [String: String], caller: String, note: [String: String] = [:],
        rateLimit: GitHubRateLimit = .shared
    ) async throws -> Data {
        var fields: [String] = []
        for (key, value) in variables.sorted(by: { $0.key < $1.key }) {
            // -F sends a typed field, so `number` reaches GraphQL as an Int; -f keeps strings strings.
            fields += [key == "number" ? "-F" : "-f", "\(key)=\(value)"]
        }
        let result = try await gh(
            ["api", "graphql", "-f", "query=\(withRateLimit(query))"] + fields, operation: "graphql \(operation)",
            shown: ["api", "graphql", "-f", "query=@\(operation)"] + fields,
            variables: variables.merging(note) { variable, _ in variable },
            timeout: .seconds(45), caller: caller, counts: graphqlCounts
        )
        let data = Data(result.stdout.utf8)
        await rateLimit.saw(remaining: graphqlCounts(result.stdout).rateRemaining)
        // `"data": null` is no answer either: GitHub puts a timeout there, with the error beside it.
        if !result.succeeded,
           !((try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["data"] is [String: Any])
        {
            throw Failure(description: Self.explain(result))
        }
        return data
    }

    /// The query with `rateLimit { cost remaining }` added to its top-level selection (the first `{`: variable
    /// definitions are in parentheses).
    static func withRateLimit(_ query: String) -> String {
        guard let brace = query.firstIndex(of: "{") else { return query }
        return query.replacingCharacters(in: brace ... brace, with: "{ rateLimit { cost remaining }")
    }

    /// What a GraphQL answer says for the call log: items (the nodes of a search, else each aliased field that
    /// answered), SAML-withheld entries, and the rate limit.
    static func graphqlCounts(_ stdout: String) -> GitHubCounts {
        guard let json = try? JSONSerialization.jsonObject(with: Data(stdout.utf8)) as? [String: Any] else {
            return GitHubCounts()
        }
        let data = json["data"] as? [String: Any] ?? [:]
        let rate = data["rateLimit"] as? [String: Any]
        let items = data.filter { $0.key != "rateLimit" }.values.reduce(0) { total, value in
            guard let field = value as? [String: Any] else { return total }
            return total + ((field["nodes"] as? [Any])?.count ?? 1)
        }
        return GitHubCounts(
            items: items, hidden: hiddenCount(json), rateCost: rate?["cost"] as? Int,
            rateRemaining: rate?["remaining"] as? Int, answered: json["data"] is [String: Any]
        )
    }

    /// Runs gh, and records it in the call log as a GitHub call (not as a shell call: one row per call). `shown` is
    /// the command as the log keeps it, when the real one is too long to keep (a GraphQL query's text).
    static func gh(
        _ arguments: [String], operation: String, write: Bool = false, shown: [String]? = nil,
        variables: [String: String] = [:], timeout: Duration, caller: String,
        items: @escaping @Sendable (String) -> Int? = { _ in nil },
        counts: (@Sendable (String) -> GitHubCounts)? = nil
    ) async throws -> ProcessResult {
        let started = Date()
        func record(_ result: ProcessResult?, _ error: String?) {
            let found = result.map { counts?($0.stdout) ?? GitHubCounts(items: items($0.stdout)) } ?? GitHubCounts()
            // gh exits non-zero when a GraphQL answer carries errors (SAML-withheld items), even with data: answered.
            let failed = result.map { !$0.succeeded && !found.answered } ?? true
            CallLog.record(LoggedCall(
                at: started, kind: .github, caller: caller,
                command: (["gh"] + (shown ?? arguments)).map(ShellQuote.quote).joined(separator: " "),
                duration: Date().timeIntervalSince(started), exitCode: result.map { Int($0.status) }, failed: failed,
                stdout: failed ? LoggedCall.truncated(result?.stdout) : nil,
                stderr: LoggedCall.truncated(error ?? result?.stderr), operation: operation, write: write,
                items: found.items, hidden: found.hidden, rateCost: found.rateCost, rateRemaining: found.rateRemaining,
                detail: variables
            ))
        }
        do {
            let result = try await ProcessRunner.execute(executable, arguments, timeout: timeout)
            record(result, nil)
            return result
        } catch let error as ProcessError {
            record(error.result, error.reason)
            // gh itself could not be run: a person's words, not the process error's.
            if error.result == nil, let missing = notInstalled(error.reason) { throw Failure(description: missing) }
            throw error
        } catch {
            record(nil, "\(error)")
            throw error
        }
    }

    /// The gh to run: `gh`, found as every tool is; tests point it at a stand-in.
    @TaskLocal static var executable = "gh"

    /// What a gh that answers "gh auth login" means for an app: a token that lives only in the shell's startup files
    /// (`GH_TOKEN` in `.zshrc`) is not there when heed is opened from Finder or the Dock. Said only when heed's own
    /// environment has no token either.
    static var signedOut: String {
        let environment = ProcessInfo.processInfo.environment
        let hasToken = ["GH_TOKEN", "GITHUB_TOKEN"].contains { environment[$0]?.isEmpty == false }
        return "gh is not signed in (gh auth login)" + (hasToken ? "" : ". If your token is only set in your shell's "
            + "startup files, heed was launched without your shell environment: gh auth login keeps it in the "
            + "keychain, where heed can read it")
    }

    /// The words for gh that cannot be run: it was not found (the message `ProcessRunner` gives for a tool that is on
    /// no path, `gh not found (set [tools] gh in config.toml)`) or the system would not start it.
    static func notInstalled(_ text: String) -> String? {
        guard text.contains("could not start") || text.contains("not found (set [tools]") else { return nil }
        return "gh is not installed (brew install gh), or its place is not set: [tools] gh in config.toml"
    }

    public static func explain(_ result: ProcessResult) -> String {
        let text = (result.stderr.isEmpty ? result.stdout : result.stderr)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if text.contains("gh auth login") || text.contains("not logged") { return signedOut }
        if let missing = notInstalled(text) { return missing }
        // A 502 or a timeout is never shown as the HTML or JSON GitHub answered with.
        if case let .transient(code) = BrowseFetchPolicy.classify(text) {
            return "GitHub did not answer" + (code.map { " (HTTP \($0))" } ?? " in time")
        }
        return text.split(separator: "\n").first.map(String.init) ?? "gh failed (exit \(result.status))"
    }

    /// The reader's view of one PR.
    public static func pullDetail(_ ref: PullRef, now: Date = Date(), caller: String) async throws -> PullDetail {
        let data = try await graphql(
            pullDetailQuery, operation: "pullDetail",
            variables: ["owner": ref.repo.org, "name": ref.repo.name, "number": String(ref.number)], caller: caller
        )
        guard let detail = parsePullDetail(data, ref: ref, now: now) else {
            throw Failure(description: "\(ref) is not visible to gh")
        }
        // Organisation members count as able to write only once gh says so (`PullTrust`).
        return await withWriters(detail) { repo, login in try await canWrite(repo, login: login, caller: caller) }
    }

    /// The Actions job behind a check's details URL (`…/actions/runs/123/job/456` → `456`); nil for other checks.
    public static func jobID(fromDetailsURL url: String?) -> String? {
        guard let url, let range = url.range(of: #"/actions/runs/\d+/job/(\d+)"#, options: .regularExpression)
        else { return nil }
        return url[range].split(separator: "/").last.map(String.init)
    }

    /// The last `lines` of an Actions job's failed steps (`gh run view --job <id> --log-failed`).
    public static func failedLog(repo: Repo, job: String, lines: Int = 80, caller: String) async throws -> String {
        let result = try await gh(
            ["run", "view", "--job", job, "--log-failed", "-R", repo.slug], operation: "run view --log-failed",
            timeout: .seconds(60), caller: caller
        )
        guard result.succeeded else {
            throw await Failure(description: GHVersion.shared.explainFailure(of: ["run", "view", "--log-failed"])
                ?? Self.explain(result))
        }
        return result.stdout.split(separator: "\n", omittingEmptySubsequences: false).suffix(lines)
            .map { cleanLogLine(String($0)) }.joined(separator: "\n")
    }

    /// `gh pr merge --auto --<method>`: auto-merge on, or a merge right away when GitHub has nothing left to wait for.
    public static func enableAutoMerge(_ ref: PullRef, method: String, caller: String) async throws {
        try await pr(["merge", "\(ref.number)", "--auto", "--\(method)", "-R", ref.repo.slug], caller: caller)
    }

    public static func disableAutoMerge(_ ref: PullRef, caller: String) async throws {
        try await pr(["merge", "\(ref.number)", "--disable-auto", "-R", ref.repo.slug], caller: caller)
    }

    /// `gh pr edit --base`: a stacked PR goes against a new base once the PR it stacked on merged. Only the base
    /// changes; nothing is pushed.
    public static func retarget(_ ref: PullRef, base: String, caller: String) async throws {
        try await pr(["edit", "\(ref.number)", "--base", base, "-R", ref.repo.slug], caller: caller)
    }

    /// `gh pr update-branch`: merges the base into a PR that fell behind.
    public static func updateBranch(_ ref: PullRef, caller: String) async throws {
        try await pr(["update-branch", "\(ref.number)", "-R", ref.repo.slug], caller: caller)
    }

    /// Whether GitHub's Copilot coding agent can be assigned in a repo: it is among the repo's suggested actors. They
    /// come 100 a page, and Copilot is not always on the first: pages are read until it is found or `copilotPages` are.
    public static func copilotAvailable(_ repo: Repo, caller: String) async throws -> Bool {
        let query = """
        query($owner: String!, $name: String!, $after: String) { repository(owner: $owner, name: $name) {
          suggestedActors(capabilities: [CAN_BE_ASSIGNED], first: 100, after: $after) {
            pageInfo { hasNextPage endCursor } nodes { login } } } }
        """
        var after: String?
        for _ in 0 ..< copilotPages {
            var variables = ["owner": repo.org, "name": repo.name]
            if let after { variables["after"] = after }
            let data = try await graphql(query, operation: "suggestedActors", variables: variables, caller: caller)
            if parseCopilotAvailable(data) { return true }
            guard let next = copilotNextPage(data) else { return false }
            after = next
        }
        return false
    }

    static let copilotPages = 5

    static func copilotNextPage(_ data: Data) -> String? {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let actors = ((json?["data"] as? [String: Any])?["repository"] as? [String: Any])?["suggestedActors"]
            as? [String: Any]
        let info = actors?["pageInfo"] as? [String: Any]
        return info?["hasNextPage"] as? Bool == true ? info?["endCursor"] as? String : nil
    }

    static func parseCopilotAvailable(_ data: Data) -> Bool {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let actors = GraphQLNodes
            .objects((((json?["data"] as? [String: Any])?["repository"] as? [String: Any])?["suggestedActors"]
                    as? [String: Any])?["nodes"]) ?? []
        return actors.contains { $0["login"] as? String == CopilotAsk.login }
    }

    /// `gh pr edit --add-reviewer`: logins, `org/team`, or `@copilot`.
    public static func requestReviews(_ ref: PullRef, from reviewers: [String], caller: String) async throws {
        try await pr(
            ["edit", "\(ref.number)", "--add-reviewer", reviewers.joined(separator: ","), "-R", ref.repo.slug],
            caller: caller
        )
    }

    /// `gh pr merge --<method> --match-head-commit <sha>`: merges only the commit the rules were checked on.
    public static func merge(
        _ ref: PullRef, method: String, head: String, admin: Bool = false, caller: String
    ) async throws {
        try await pr(
            ["merge", "\(ref.number)", "--\(method)", "--match-head-commit", head, "-R", ref.repo.slug]
                + (admin ? ["--admin"] : []),
            caller: caller
        )
    }

    /// `gh pr diff`.
    public static func diff(_ ref: PullRef, caller: String) async throws -> String {
        let result = try await gh(
            ["pr", "diff", "\(ref.number)", "-R", ref.repo.slug], operation: "pr diff", timeout: .seconds(60),
            caller: caller
        )
        guard result.succeeded else { throw Failure(description: Self.explain(result)) }
        return result.stdout
    }

    /// The diff of `head` (a commit) against where it left `base` (a branch): what a PR whose head is that commit
    /// changes, however the PR's head has moved since. `gh api repos/{owner}/{repo}/compare/{base}...{head}` as a diff.
    public static func compareDiff(_ repo: Repo, base: String, head: String, caller: String) async throws -> String {
        let result = try await gh(
            compareDiffArguments(repo, base: base, head: head), operation: "GET compare", timeout: .seconds(60),
            caller: caller
        )
        guard result.succeeded else { throw Failure(description: Self.explain(result)) }
        return result.stdout
    }

    static func compareDiffArguments(_ repo: Repo, base: String, head: String) -> [String] {
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "?#"))
        let encoded = base.addingPercentEncoding(withAllowedCharacters: allowed) ?? base
        return ["api", "-H", "Accept: application/vnd.github.diff", "repos/\(repo.slug)/compare/\(encoded)...\(head)"]
    }

    /// `gh pr comment`.
    public static func comment(_ ref: PullRef, body: String, caller: String) async throws {
        try await pr(["comment", "\(ref.number)", "--body", body, "-R", ref.repo.slug], caller: caller)
    }

    /// The repo's latest releases and deployments (read only), for Audit; none when gh cannot say.
    public static func releases(_ repo: Repo, caller: String) async -> [GitHubRelease] {
        var found: [GitHubRelease] = []
        for kind in [GitHubRelease.Kind.release, .deployment] {
            let path = "repos/\(repo.slug)/\(kind == .release ? "releases" : "deployments")?per_page=10"
            guard let result = try? await gh(
                ["api", path], operation: "GET \(kind.rawValue)s", timeout: .seconds(20), caller: caller,
                items: { GitHubRelease.parse(Data($0.utf8), kind: kind, repo: repo.slug).count }
            ), result.succeeded else { continue }
            found += GitHubRelease.parse(Data(result.stdout.utf8), kind: kind, repo: repo.slug)
        }
        return found
    }

    /// Whether GitHub has `repo` (read only, `gh repo view`): found as GitHub spells it, missing, or why it could not
    /// be asked.
    public static func lookUpRepo(_ repo: Repo, caller: String) async -> RepoEntry.Lookup {
        do {
            let result = try await gh(
                ["repo", "view", repo.slug, "--json", "nameWithOwner", "-q", ".nameWithOwner"],
                operation: "repo view", timeout: .seconds(20), caller: caller
            )
            return lookup(result)
        } catch let error as ProcessError {
            return lookup(error.result)
        } catch {
            return .failed("\(error)")
        }
    }

    /// The repos an owner has on GitHub (`gh repo list`, read only), newest push first; the signed-in account's own
    /// with no owner. The words why when gh could not answer.
    public static func listRepos(owner: String?, caller: String) async -> Result<[RepoListing], Failure> {
        do {
            let result = try await gh(
                RepoListing.listArguments(owner: owner), operation: "repo list", timeout: .seconds(30), caller: caller,
                items: { RepoListing.parse(Data($0.utf8))?.count }
            )
            guard result.succeeded else { return .failure(Failure(description: explain(result))) }
            guard let listings = RepoListing.parse(Data(result.stdout.utf8)) else {
                return .failure(Failure(description: "gh repo list answered something heed cannot read"))
            }
            return .success(listings)
        } catch {
            return .failure(Failure(description: "\(error)"))
        }
    }

    /// The orgs the signed-in account belongs to (`gh api user/orgs --paginate`: GitHub answers 30 a page; read only);
    /// empty when gh cannot say.
    public static func orgs(caller: String) async -> [String] {
        guard let result = try? await gh(
            ["api", "user/orgs", "--paginate", "--jq", ".[].login"], operation: "user orgs", timeout: .seconds(40),
            caller: caller
        ), result.succeeded else { return [] }
        return result.stdout.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// The teams the signed-in account is in, as lowercased `org/team` (`gh api user/teams --paginate`, which needs
    /// `read:org`); empty when gh cannot say.
    public static func viewerTeams(caller: String) async -> Set<String> {
        guard let result = try? await gh(
            ["api", "user/teams", "--paginate", "--jq", #".[] | "\(.organization.login)/\(.slug)""#],
            operation: "user teams", timeout: .seconds(40), caller: caller
        ), result.succeeded else { return [] }
        return Set(result.stdout.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { $0.contains("/") })
    }

    static func lookup(_ result: ProcessResult?) -> RepoEntry.Lookup {
        guard let result else { return .failed("gh did not answer") }
        if result.succeeded, let found = RepoEntry.parseView(result.stdout) { return .found(found) }
        let text = (result.stderr + result.stdout).lowercased()
        if text.contains("could not resolve to a repository") || text.contains("not found") { return .missing }
        return .failed(explain(result))
    }

    private static func pr(_ arguments: [String], caller: String) async throws {
        // Every `gh pr` heed runs changes the PR (merge, edit, comment, update-branch).
        let result = try await gh(
            ["pr"] + arguments, operation: "pr \(arguments.first ?? "")", write: true, timeout: .seconds(60),
            caller: caller
        )
        guard result.succeeded else {
            // A flag an old gh lacks fails in ways nobody can read: say which gh it is and what to do.
            throw await Failure(description: GHVersion.shared.explainFailure(of: ["pr"] + arguments)
                ?? Self.explain(result))
        }
    }

    /// `build<TAB>Run tests<TAB>2026-10-13T18:44:48.5Z text` → `Run tests: text`.
    static func cleanLogLine(_ line: String) -> String {
        let fields = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
        guard fields.count == 3 else { return line }
        let text = fields[2].split(separator: " ", maxSplits: 1).last.map(String.init) ?? ""
        return "\(fields[1]): \(text)"
    }

    // MARK: Queries

    static let pullDetailQuery = """
    query($owner: String!, $name: String!, $number: Int!) { repository(owner: $owner, name: $name) {
      autoMergeAllowed squashMergeAllowed mergeCommitAllowed rebaseMergeAllowed viewerPermission
      pullRequest(number: $number) {
      number title body author { login __typename } authorAssociation isCrossRepository baseRefName headRefName
      additions deletions
      baseRef { refUpdateRule { requiresLinearHistory } target { ... on Commit { statusCheckRollup {
        contexts(first: 100) { nodes { __typename ... on CheckRun { name checkSuite { app { slug } } }
          ... on StatusContext { context creator { login } } } } } } } }
      state isDraft mergeable mergeStateStatus reviewDecision
      autoMergeRequest { enabledAt mergeMethod } labels(first: 20) { nodes { name } }
      commits(last: 1) { totalCount nodes { commit { oid committedDate statusCheckRollup { contexts(first: 100) { nodes {
        __typename ... on CheckRun { name status conclusion startedAt title summary detailsUrl
          isRequired(pullRequestNumber: $number) checkSuite { app { slug } } }
        ... on StatusContext { context state description targetUrl isRequired(pullRequestNumber: $number)
          creator { login __typename } }
      } } } } } }
      reviews(last: 30) { nodes { author { login __typename } authorAssociation state submittedAt commit { oid } } }
      timelineItems(itemTypes: [CROSS_REFERENCED_EVENT], last: 20) { nodes { ... on CrossReferencedEvent {
        source { ... on PullRequest { number title state createdAt author { login } repository { nameWithOwner } } }
      } } }
      closingIssuesReferences(first: 10) { nodes { number repository { nameWithOwner } } }
      reviewThreads(first: 100) { nodes { id isResolved path line
        comments(first: 30) { totalCount nodes { author { login __typename } authorAssociation body diffHunk url } } } }
    } } }
    """

    static let pullFields = """
    number title url isDraft state headRefName updatedAt
    repository { nameWithOwner }
    reviewDecision
    reviewThreads(first: 100) { nodes { isResolved } }
    commits(last: 1) { nodes { commit { statusCheckRollup { contexts(first: 100) { nodes {
      __typename ... on CheckRun { name status conclusion startedAt } ... on StatusContext { context state }
    } } } } } }
    """

    static let pullSearchQuery = """
    query($q: String!) { search(query: $q, type: ISSUE, first: 50) { issueCount nodes { ... on PullRequest { \(
        pullFields
    ) } } } }
    """

    /// Titles and states of the issues sessions link to, at most 50 a call. A number that turns out to be a PR is left
    /// out.
    public static func issueInfo(_ refs: [IssueRef], caller: String) async throws -> [IssueRef: IssueInfo] {
        guard !refs.isEmpty else { return [:] }
        // Every ref, 50 a call: a session linking more than 50 issues used to read only the first 50 of them, the
        // rest keeping what they were when first read (open) for good. Throws only when no call answered.
        var result: [IssueRef: IssueInfo] = [:]
        var failure: Error?
        var answered = false
        for start in stride(from: 0, to: refs.count, by: 50) {
            let batch = Array(refs[start ..< min(start + 50, refs.count)])
            do {
                let data = try await graphql(
                    linkedIssuesQuery(batch), operation: "linkedIssues", variables: [:], caller: caller
                )
                result.merge(parseLinkedIssues(data, refs: batch)) { _, new in new }
                answered = true
            } catch {
                failure = error
            }
        }
        if !answered, let failure { throw failure }
        return result
    }

    static func linkedIssuesQuery(_ refs: [IssueRef]) -> String {
        let parts = refs.enumerated().map { index, ref in
            "i\(index): repository(owner: \"\(ref.repo.org)\", name: \"\(ref.repo.name)\") { issueOrPullRequest(number: \(ref.number)) { __typename ... on Issue { title state bodyText updatedAt author { login } labels(first: 10) { nodes { name } } } } }"
        }
        return "query { \(parts.joined(separator: "\n")) }"
    }

    static func parseLinkedIssues(_ data: Data, refs: [IssueRef]) -> [IssueRef: IssueInfo] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let root = json["data"] as? [String: Any]
        else { return [:] }
        var result: [IssueRef: IssueInfo] = [:]
        for (index, ref) in refs.enumerated() {
            guard let node = (root["i\(index)"] as? [String: Any])?["issueOrPullRequest"] as? [String: Any],
                  node["__typename"] as? String == "Issue"
            else { continue }
            let labels = (GraphQLNodes.objects((node["labels"] as? [String: Any])?["nodes"]))?
                .compactMap { $0["name"] as? String } ?? []
            result[ref] = IssueInfo(
                title: node["title"] as? String ?? "", closed: node["state"] as? String == "CLOSED",
                body: node["bodyText"] as? String ?? "", labels: labels,
                author: (node["author"] as? [String: Any])?["login"] as? String,
                updatedAt: date(node["updatedAt"] as? String)
            )
        }
        return result
    }

    static func trackedPullsQuery(_ refs: [PullRef]) -> String {
        let parts = refs.enumerated().map { index, ref in
            "p\(index): repository(owner: \"\(ref.repo.org)\", name: \"\(ref.repo.name)\") { pullRequest(number: \(ref.number)) { \(pullFields) } }"
        }
        return "query { \(parts.joined(separator: "\n")) }"
    }

    static let issueSearchQuery = """
    query($q: String!, $after: String) { search(query: $q, type: ISSUE, first: 50, after: $after) {
      issueCount pageInfo { hasNextPage endCursor } nodes { ... on Issue {
      number title url bodyText updatedAt repository { nameWithOwner } author { login __typename } authorAssociation
      labels(first: 10) { nodes { name } } createdAt
    } } } }
    """

    // MARK: Parsing (pure, tested)

    static func date(_ text: String?) -> Date {
        text.flatMap { try? Date($0, strategy: .iso8601) } ?? .distantPast
    }

    static func repo(_ nameWithOwner: String?) -> Repo? {
        guard let parts = nameWithOwner?.split(separator: "/"), parts.count == 2 else { return nil }
        return Repo(org: String(parts[0]), name: String(parts[1]))
    }

    /// Counts the entries GitHub withheld from a GraphQL answer: an organisation's SAML enforcement
    /// (`saml_failure`) or its IP allow list (`ip_allow_list_failure`).
    static func hiddenCount(_ json: [String: Any]) -> Int {
        let kinds = withheldKinds(json)
        return kinds.saml + kinds.ipAllowList
    }

    /// The same count by why GitHub withheld the entry.
    static func withheldKinds(_ json: [String: Any]) -> (saml: Int, ipAllowList: Int) {
        let extensions = (json["errors"] as? [[String: Any]])?.map { $0["extensions"] as? [String: Any] } ?? []
        return (
            extensions.count { ($0?["saml_failure"] as? Bool) == true },
            extensions.count { ($0?["ip_allow_list_failure"] as? Bool) == true }
        )
    }

    static func parsePullSearch(_ data: Data) -> ([PullRequest], Int) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return ([], 0) }
        let nodes = (((json["data"] as? [String: Any])?["search"] as? [String: Any])?["nodes"] as? [Any]) ?? []
        return (nodes.compactMap { ($0 as? [String: Any]).flatMap(parsePull) }, hiddenCount(json))
    }

    static func parseTrackedPulls(_ data: Data, refs: [PullRef]) -> ([PullRequest], Int) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let root = json["data"] as? [String: Any]
        else { return ([], 0) }
        let pulls = refs.indices.compactMap { index in
            ((root["p\(index)"] as? [String: Any])?["pullRequest"] as? [String: Any]).flatMap(parsePull)
        }
        return (pulls, hiddenCount(json))
    }

    static func parsePull(_ node: [String: Any]) -> PullRequest? {
        guard let number = node["number"] as? Int,
              let repo = repo((node["repository"] as? [String: Any])?["nameWithOwner"] as? String)
        else { return nil }
        let threads = (GraphQLNodes.objects((node["reviewThreads"] as? [String: Any])?["nodes"])) ?? []
        let commit = ((GraphQLNodes.objects((node["commits"] as? [String: Any])?["nodes"]))?.first?["commit"]
            as? [String: Any])
        let contexts = latest((((commit?["statusCheckRollup"] as? [String: Any])?["contexts"] as? [String: Any])?[
            "nodes"
        ] as? [[String: Any]]) ?? [])
        return PullRequest(
            ref: PullRef(repo: repo, number: number), title: node["title"] as? String ?? "",
            url: node["url"] as? String ?? PullRef(repo: repo, number: number).url,
            state: PullRequest.State(rawValue: node["state"] as? String ?? "") ?? .open,
            isDraft: node["isDraft"] as? Bool ?? false, headBranch: node["headRefName"] as? String ?? "",
            review: (node["reviewDecision"] as? String).flatMap(ReviewDecision.init(rawValue:)),
            checks: checkSummary(contexts), unresolvedThreads: threads.count { ($0["isResolved"] as? Bool) == false },
            updatedAt: date(node["updatedAt"] as? String)
        )
    }

    /// One run per check: a re-run, or a check that runs again on the same commit (a label added), leaves the earlier
    /// run in the rollup, and GitHub itself shows only the newest.
    static func latest(_ contexts: [[String: Any]]) -> [[String: Any]] {
        var newest: [String: Int] = [:]
        for (index, context) in contexts.enumerated() where context["__typename"] as? String == "CheckRun" {
            // The newest run per name and app: a check of the same name from another app is a check of its own.
            let name = (context["name"] as? String ?? "") + "\u{0}" + (checkApp(context) ?? "")
            if let seen = newest[name],
               (contexts[seen]["startedAt"] as? String ?? "") > (context["startedAt"] as? String ?? "")
            {
                continue
            }
            newest[name] = index
        }
        let kept = Set(newest.values)
        return contexts.enumerated().filter { index, context in
            context["__typename"] as? String != "CheckRun" || kept.contains(index)
        }.map(\.element)
    }

    /// Who reported a check: a check run's app slug, a status's creator.
    static func checkApp(_ context: [String: Any]) -> String? {
        if context["__typename"] as? String == "StatusContext" {
            return (context["creator"] as? [String: Any])?["login"] as? String
        }
        return ((context["checkSuite"] as? [String: Any])?["app"] as? [String: Any])?["slug"] as? String
    }

    static func checkOrigin(_ context: [String: Any]) -> PullDetail.CheckOrigin? {
        guard let name = (context["name"] ?? context["context"]) as? String else { return nil }
        return PullDetail.CheckOrigin(name: name, app: checkApp(context))
    }

    static func checkSummary(_ contexts: [[String: Any]]) -> CheckSummary {
        var summary = CheckSummary()
        for context in contexts {
            if context["__typename"] as? String == "StatusContext" {
                switch context["state"] as? String {
                case "SUCCESS": summary.passed += 1
                case "FAILURE", "ERROR":
                    summary.failed += 1
                    summary.failedNames.append(context["context"] as? String ?? "status")
                default:
                    summary.pending += 1
                    summary.pendingNames.append(context["context"] as? String ?? "status")
                }
                continue
            }
            guard context["status"] as? String == "COMPLETED" else {
                summary.pending += 1
                summary.pendingNames.append(context["name"] as? String ?? "check")
                continue
            }
            switch context["conclusion"] as? String {
            case "SUCCESS", "NEUTRAL": summary.passed += 1
            case "SKIPPED": summary.skipped += 1
            case "FAILURE", "TIMED_OUT", "ACTION_REQUIRED", "STARTUP_FAILURE", "CANCELLED":
                summary.failed += 1
                summary.failedNames.append(context["name"] as? String ?? "check")
            default: summary.passed += 1
            }
        }
        return summary
    }

    static func parsePullDetail(_ data: Data, ref: PullRef, now: Date) -> PullDetail? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let repository = (json["data"] as? [String: Any])?["repository"] as? [String: Any],
              let node = repository["pullRequest"] as? [String: Any]
        else { return nil }
        let commits = node["commits"] as? [String: Any]
        let commit = ((GraphQLNodes.objects(commits?["nodes"]))?.first?["commit"] as? [String: Any])
        let contexts = latest((((commit?["statusCheckRollup"] as? [String: Any])?["contexts"] as? [String: Any])?[
            "nodes"
        ] as? [[String: Any]]) ?? [])
        let failing = contexts.compactMap { context -> PullDetail.FailingCheck? in
            if context["__typename"] as? String == "StatusContext" {
                guard ["FAILURE", "ERROR"].contains(context["state"] as? String ?? "") else { return nil }
                return PullDetail.FailingCheck(
                    name: context["context"] as? String ?? "status",
                    summary: ExternalText(
                        context["description"] as? String ?? "", source: .checkSummary,
                        author: .github(context["creator"] as? [String: Any], association: nil)
                    ),
                    url: context["targetUrl"] as? String
                )
            }
            guard context["status"] as? String == "COMPLETED",
                  ["FAILURE", "TIMED_OUT", "ACTION_REQUIRED", "STARTUP_FAILURE", "CANCELLED"]
                  .contains(context["conclusion"] as? String ?? "")
            else { return nil }
            let summary = (context["title"] as? String) ?? (context["summary"] as? String) ?? ""
            // A check run's text is its app's: a bot, named by the app's slug.
            let app = ((context["checkSuite"] as? [String: Any])?["app"] as? [String: Any])?["slug"] as? String
            return PullDetail.FailingCheck(
                name: context["name"] as? String ?? "check",
                summary: ExternalText(
                    summary, source: .checkSummary, author: ExternalText.Author(login: app, trust: .bot)
                ).firstLine(),
                url: context["detailsUrl"] as? String
            )
        }
        let threadNodes = (GraphQLNodes.objects((node["reviewThreads"] as? [String: Any])?["nodes"])) ?? []
        let threads = threadNodes.compactMap { thread -> ReviewThread? in
            guard let id = thread["id"] as? String else { return nil }
            let comments = thread["comments"] as? [String: Any]
            let first = (GraphQLNodes.objects(comments?["nodes"]))?.first
            let hunk = (first?["diffHunk"] as? String ?? "").split(separator: "\n", omittingEmptySubsequences: false)
            let author = ExternalText.Author.github(
                first?["author"] as? [String: Any], association: first?["authorAssociation"] as? String
            )
            return ReviewThread(
                id: id, isResolved: thread["isResolved"] as? Bool ?? false, path: thread["path"] as? String ?? "",
                line: thread["line"] as? Int, author: author.login ?? "ghost", body: first?["body"] as? String ?? "",
                diff: hunk.suffix(6).map(String.init), replies: max((comments?["totalCount"] as? Int ?? 1) - 1, 0),
                url: first?["url"] as? String, trust: author.trust
            )
        }
        let reviewNodes = (GraphQLNodes.objects((node["reviews"] as? [String: Any])?["nodes"])) ?? []
        let reviews = reviewNodes.compactMap { review -> PullDetail.Review? in
            guard let author = (review["author"] as? [String: Any])?["login"] as? String,
                  let state = review["state"] as? String
            else { return nil }
            return PullDetail.Review(
                author: author, state: state, submittedAt: date(review["submittedAt"] as? String),
                commit: (review["commit"] as? [String: Any])?["oid"] as? String,
                trust: ExternalText.Author.github(
                    review["author"] as? [String: Any], association: review["authorAssociation"] as? String
                ).trust
            )
        }
        let closes = ((GraphQLNodes.objects((node["closingIssuesReferences"] as? [String: Any])?["nodes"])) ?? [])
            .compactMap { issue -> PullRef? in
                guard let number = issue["number"] as? Int,
                      let repo = repo((issue["repository"] as? [String: Any])?["nameWithOwner"] as? String)
                else { return nil }
                return PullRef(repo: repo, number: number)
            }
        var detail = PullDetail(
            ref: ref, title: node["title"] as? String ?? "", body: node["body"] as? String ?? "",
            author: (node["author"] as? [String: Any])?["login"] as? String,
            baseBranch: node["baseRefName"] as? String ?? "", headBranch: node["headRefName"] as? String ?? "",
            additions: node["additions"] as? Int ?? 0, deletions: node["deletions"] as? Int ?? 0,
            commitCount: commits?["totalCount"] as? Int ?? 0, headSHA: commit?["oid"] as? String ?? "",
            reviews: reviews, threads: threads, failingChecks: failing, checks: checkSummary(contexts), closes: closes,
            fetchedAt: now,
            authorTrust: ExternalText.Author.github(
                node["author"] as? [String: Any], association: node["authorAssociation"] as? String
            ).trust
        )
        detail.state = node["state"] as? String
        detail.crossRepository = node["isCrossRepository"] as? Bool
        detail.isDraft = node["isDraft"] as? Bool
        detail.mergeable = node["mergeable"] as? String
        detail.mergeState = node["mergeStateStatus"] as? String
        detail.reviewDecision = node["reviewDecision"] as? String
        detail.requiredChecks = contexts.filter { $0["isRequired"] as? Bool == true }
            .compactMap { ($0["name"] ?? $0["context"]) as? String }
        let autoMerge = node["autoMergeRequest"] as? [String: Any]
        detail.autoMergeEnabled = autoMerge != nil
        detail.autoMergeMethod = (autoMerge?["mergeMethod"] as? String)?.lowercased()
        detail.labels = (GraphQLNodes.objects((node["labels"] as? [String: Any])?["nodes"]))?
            .compactMap { $0["name"] as? String }
        detail.repoAllowsAutoMerge = repository["autoMergeAllowed"] as? Bool
        let methods: [(String, String)] = [
            ("squash", "squashMergeAllowed"), ("merge", "mergeCommitAllowed"), ("rebase", "rebaseMergeAllowed"),
        ]
        detail.repoMergeMethods = methods.filter { repository[$0.1] as? Bool == true }.map(\.0)
        detail.viewerPermission = repository["viewerPermission"] as? String
        detail.repoRequiresLinearHistory = ((node["baseRef"] as? [String: Any])?["refUpdateRule"] as? [String: Any])?[
            "requiresLinearHistory"
        ] as? Bool
        detail.headCommittedAt = date(commit?["committedDate"] as? String)
        let crossReferences = (GraphQLNodes.objects((node["timelineItems"] as? [String: Any])?["nodes"])) ?? []
        detail.references = crossReferences.compactMap { event -> PullDetail.Reference? in
            guard let source = event["source"] as? [String: Any], let number = source["number"] as? Int,
                  let repo = repo((source["repository"] as? [String: Any])?["nameWithOwner"] as? String)
            else { return nil }
            let ref = PullRef(repo: repo, number: number)
            guard ref != detail.ref else { return nil }
            return PullDetail.Reference(
                ref: ref, title: source["title"] as? String ?? "",
                author: (source["author"] as? [String: Any])?["login"] as? String,
                state: source["state"] as? String ?? "OPEN",
                createdAt: (source["createdAt"] as? String).map { date($0) }
            )
        }
        let passed = contexts.filter { context in
            context["__typename"] as? String == "StatusContext" ? context["state"] as? String == "SUCCESS"
                : context["status"] as? String == "COMPLETED"
                && ["SUCCESS", "NEUTRAL", "SKIPPED"].contains(context["conclusion"] as? String ?? "")
        }
        detail.passedChecks = passed.compactMap { ($0["name"] ?? $0["context"]) as? String }
        detail.passedRuns = passed.compactMap(checkOrigin)
        let baseRollup = (((node["baseRef"] as? [String: Any])?["target"] as? [String: Any])?["statusCheckRollup"]
            as? [String: Any])?["contexts"] as? [String: Any]
        detail.baseChecks = ((GraphQLNodes.objects(baseRollup?["nodes"])) ?? []).compactMap(checkOrigin)
        return detail
    }

    static func parseIssueSearch(_ data: Data) -> ([Issue], Int) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return ([], 0) }
        let nodes = (((json["data"] as? [String: Any])?["search"] as? [String: Any])?["nodes"] as? [Any]) ?? []
        let issues = nodes.compactMap { raw -> Issue? in
            guard let node = raw as? [String: Any], let number = node["number"] as? Int,
                  let repo = repo((node["repository"] as? [String: Any])?["nameWithOwner"] as? String)
            else { return nil }
            let labels = (GraphQLNodes.objects((node["labels"] as? [String: Any])?["nodes"]))?.compactMap {
                $0["name"] as? String
            } ?? []
            var issue = Issue(
                repo: repo, number: number, title: node["title"] as? String ?? "", url: node["url"] as? String ?? "",
                body: String((node["bodyText"] as? String ?? "").prefix(4000)), labels: labels,
                author: (node["author"] as? [String: Any])?["login"] as? String,
                updatedAt: date(node["updatedAt"] as? String),
                createdAt: (node["createdAt"] as? String).map { date($0) }
            )
            issue.authorTrust = ExternalText.Author.github(
                node["author"] as? [String: Any], association: node["authorAssociation"] as? String
            ).trust
            return issue
        }
        return (issues, hiddenCount(json))
    }
}

/// What the call log keeps of a GitHub answer.
public struct GitHubCounts: Equatable, Sendable {
    public var items: Int?
    public var hidden: Int?
    public var rateCost: Int?
    public var rateRemaining: Int?
    /// A GraphQL answer with data, whatever gh's exit code.
    public var answered: Bool

    public init(
        items: Int? = nil, hidden: Int? = nil, rateCost: Int? = nil, rateRemaining: Int? = nil, answered: Bool = false
    ) {
        self.items = items
        self.hidden = hidden
        self.rateCost = rateCost
        self.rateRemaining = rateRemaining
        self.answered = answered
    }
}
