import Foundation

/// Everything Heed knows from GitHub, as domain values. Cached with the rest of the domain, so the PRs view draws
/// instantly on launch and keeps working offline. A cache from before Attention went also holds the notifications, the
/// teams and what each fetch brought: they are not read, and are not written again.
public struct GitHubState: Hashable, Sendable, Codable {
    public var viewer: String?
    public var issues: [Issue]
    public var pulls: [PullRequest] { didSet { pullIndex = PullIndex(pulls) } }
    public var syncedAt: Date?
    public var status: SyncStatus
    /// When each PR's summary was last read from GitHub, by `PullRef.description`: the sync's search or tracked query,
    /// or a detail fetch. A summary that is old while the sync runs is one nothing could refresh
    /// (`PullTracking.stale`).
    /// It moves with every sync, so it is part of the stamp, not of the data (`sameData`).
    public var pullSyncedAt: [String: Date] = [:]
    /// `pulls` by ref, kept with it: `pull(_:)` is asked for every tracked PR on every sidebar rebuild.
    private var pullIndex = PullIndex([])

    public init(
        viewer: String? = nil, issues: [Issue] = [], pulls: [PullRequest] = [], syncedAt: Date? = nil,
        status: SyncStatus = .never
    ) {
        self.viewer = viewer
        self.issues = issues
        self.pulls = pulls
        self.syncedAt = syncedAt
        self.status = status
        pullIndex = PullIndex(pulls)
    }

    private enum CodingKeys: String, CodingKey {
        case viewer, issues, pulls, syncedAt, status, pullSyncedAt
    }

    /// Caches from before this decode as they did: the keys that went (`inbox`, `teams`, `teamMentions`, `fetches`)
    /// are ignored.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        viewer = try container.decodeIfPresent(String.self, forKey: .viewer)
        issues = try container.decode([Issue].self, forKey: .issues)
        pulls = try container.decode([PullRequest].self, forKey: .pulls)
        syncedAt = try container.decodeIfPresent(Date.self, forKey: .syncedAt)
        status = try container.decode(SyncStatus.self, forKey: .status)
        pullSyncedAt = try container.decodeIfPresent([String: Date].self, forKey: .pullSyncedAt) ?? [:]
        pullIndex = PullIndex(pulls)
    }

    /// When `ref`'s summary was last read from GitHub; nil when it never was (a cache from before heed kept this).
    public func syncedAt(of ref: PullRef) -> Date? { pullSyncedAt[ref.description] }

    /// The first PR in `pulls` with this ref.
    public func pull(_ ref: PullRef) -> PullRequest? { pullIndex.positions[ref].map { pulls[$0] } }

    /// PRs that need you: failing checks, changes requested or unresolved review threads.
    public var pullsNeedingAttention: Int {
        pulls.count { $0.checks.failed > 0 || $0.review == .changesRequested || $0.unresolvedThreads > 0 }
    }
}

/// Where each ref first appears in `GitHubState.pulls`. Derived from the pulls, so it takes no part in equality,
/// hashing or the cache.
struct PullIndex: Hashable, Sendable {
    let positions: [PullRef: Int]

    init(_ pulls: [PullRequest]) {
        var positions: [PullRef: Int] = [:]
        positions.reserveCapacity(pulls.count)
        for (index, pull) in pulls.enumerated() where positions[pull.ref] == nil {
            positions[pull.ref] = index
        }
        self.positions = positions
    }

    static func == (_: PullIndex, _: PullIndex) -> Bool { true }
    func hash(into _: inout Hasher) {}
}

public enum SyncStatus: Hashable, Sendable, Codable {
    case never
    case ok
    /// Synced, but GitHub hid some items (SAML-protected orgs the gh token is not authorized for).
    case partial(hidden: Int, note: String)
    /// gh failed (network, not installed, not signed in): showing the cache.
    case offline(String)

    public var isOffline: Bool { if case .offline = self { true } else { false } }
}

public struct Issue: Identifiable, Hashable, Sendable, Codable {
    public var id: String { "\(repo.slug)#\(number)" }
    public var repo: Repo
    public var number: Int
    public var title: String
    public var url: String
    /// The first part of the body, for building a prompt.
    public var body: String
    public var labels: [String]
    public var author: String?
    /// Who the author is to the repo; nil when not known (caches from before heed asked, issues from elsewhere).
    public var authorTrust: ExternalText.Trust?
    public var updatedAt: Date
    /// When it was opened; nil in caches from before heed asked.
    public var createdAt: Date?
    /// Assigned to you / mentions you (the searches heed runs; one of them is always true).
    public var assigned = false
    public var mentioned = false

    public var involvesYou: Bool { assigned || mentioned }

    /// Its title and body as text from its author, for a prompt or the UI.
    public var titleText: ExternalText { ExternalText(title, source: .issueTitle, author: by) }
    public var bodyText: ExternalText { ExternalText(body, source: .issueBody, author: by) }
    private var by: ExternalText.Author { ExternalText.Author(login: author, trust: authorTrust ?? .stranger) }

    public init(
        repo: Repo, number: Int, title: String, url: String, body: String, labels: [String], author: String?,
        updatedAt: Date, createdAt: Date? = nil, assigned: Bool = false, mentioned: Bool = false
    ) {
        self.createdAt = createdAt
        self.assigned = assigned
        self.mentioned = mentioned
        self.repo = repo
        self.number = number
        self.title = title
        self.url = url
        self.body = body
        self.labels = labels
        self.author = author
        self.updatedAt = updatedAt
    }
}

public enum ReviewDecision: String, Hashable, Sendable, Codable {
    case approved = "APPROVED"
    case changesRequested = "CHANGES_REQUESTED"
    case reviewRequired = "REVIEW_REQUIRED"

    public var text: String {
        switch self {
        case .approved: "approved"
        case .changesRequested: "changes requested"
        case .reviewRequired: "review required"
        }
    }
}

public struct CheckSummary: Hashable, Sendable, Codable {
    public var passed: Int
    public var failed: Int
    public var pending: Int
    public var skipped: Int
    public var failedNames: [String]
    /// The checks still running, so a failure that has since passed resolves without waiting on unrelated ones.
    public var pendingNames: [String]

    public init(
        passed: Int = 0, failed: Int = 0, pending: Int = 0, skipped: Int = 0, failedNames: [String] = [],
        pendingNames: [String] = []
    ) {
        self.passed = passed
        self.failed = failed
        self.pending = pending
        self.skipped = skipped
        self.failedNames = failedNames
        self.pendingNames = pendingNames
    }

    // pendingNames came later: caches written before it still decode.
    private enum CodingKeys: String, CodingKey { case passed, failed, pending, skipped, failedNames, pendingNames }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        passed = try container.decode(Int.self, forKey: .passed)
        failed = try container.decode(Int.self, forKey: .failed)
        pending = try container.decode(Int.self, forKey: .pending)
        skipped = try container.decode(Int.self, forKey: .skipped)
        failedNames = try container.decode([String].self, forKey: .failedNames)
        pendingNames = try container.decodeIfPresent([String].self, forKey: .pendingNames) ?? []
    }

    public var total: Int { passed + failed + pending }

    /// What a check summary says, part by part, so each can take its state's colour.
    public enum Part: Hashable, Sendable {
        case passed(String), failed(String), running(String), skipped(String), none(String)

        public var text: String {
            switch self {
            case let .passed(text), let .failed(text), let .running(text), let .skipped(text), let .none(text): text
            }
        }
    }

    /// `10/12 passed`, then `lint failed` (or `2 failed`), `1 running` and `3 skipped` when there are any.
    /// Skipped checks are not counted in the total.
    public var parts: [Part] {
        if total == 0 { return [.none(skipped > 0 ? "\(skipped) skipped" : "no checks")] }
        var parts: [Part] = [.passed("\(passed)/\(total) passed")]
        if failed >
            0
        {
            parts
                .append(.failed(failedNames
                        .count == 1 && failed == 1 ? "\(failedNames[0]) failed" : "\(failed) failed"))
        }
        if pending > 0 { parts.append(.running("\(pending) running")) }
        if skipped > 0 { parts.append(.skipped("\(skipped) skipped")) }
        return parts
    }

    /// `10/12 passed · lint failed · 1 running`, `4/4 passed`, `no checks`.
    public var text: String { parts.map(\.text).joined(separator: " · ") }
}

public struct PullRequest: Identifiable, Hashable, Sendable, Codable {
    public enum State: String, Hashable, Sendable, Codable {
        case open = "OPEN", closed = "CLOSED", merged = "MERGED"
    }

    public var id: String { ref.description }
    public var ref: PullRef
    public var title: String
    public var url: String
    public var state: State
    public var isDraft: Bool
    public var headBranch: String
    public var review: ReviewDecision?
    public var checks: CheckSummary
    public var unresolvedThreads: Int
    public var updatedAt: Date

    public init(
        ref: PullRef, title: String, url: String, state: State, isDraft: Bool, headBranch: String,
        review: ReviewDecision?, checks: CheckSummary, unresolvedThreads: Int, updatedAt: Date
    ) {
        self.ref = ref
        self.title = title
        self.url = url
        self.state = state
        self.isDraft = isDraft
        self.headBranch = headBranch
        self.review = review
        self.checks = checks
        self.unresolvedThreads = unresolvedThreads
        self.updatedAt = updatedAt
    }
}

public extension PullDetail {
    /// The summary a detail implies: what a card draws when the sync's own search never brought the PR (another
    /// author's, a repo that is not checked out). A detail cached before it knew its state counts as open.
    var summary: PullRequest {
        PullRequest(
            ref: ref, title: title.display, url: ref.url,
            state: state.flatMap(PullRequest.State.init(rawValue:)) ?? .open, isDraft: isDraft ?? false,
            headBranch: headBranch, review: reviewDecision.flatMap(ReviewDecision.init(rawValue:)), checks: checks,
            unresolvedThreads: threads.count { !$0.isResolved }, updatedAt: fetchedAt
        )
    }
}

public extension GitHubState {
    /// The detail's summary in place of what `pulls` holds for its ref, or added: the card shows checks and review as
    /// the detail read them. An entry the sync made keeps its `updatedAt` (GitHub's own).
    mutating func adopt(_ detail: PullDetail) {
        var summary = detail.summary
        pullSyncedAt[summary.ref.description] = detail.fetchedAt
        if let index = pulls.firstIndex(where: { $0.ref == summary.ref }) {
            summary.updatedAt = pulls[index].updatedAt
            if pulls[index] != summary { pulls[index] = summary }
        } else {
            pulls.append(summary)
        }
    }
}

/// Builds the one prompt Start work gets when it starts from several inbox items or issues. `instructions` (the
/// repo's `start_instructions`) go after the issue text, before the `Closes` lines.
public enum WorkPrompt {
    public static func from(issues: [Issue], closesLines: Bool = true, instructions: String = "") -> Prompt {
        guard !issues.isEmpty else { return "" }
        let extra: [Prompt] = instructions.isEmpty ? [] : ["", .owner(instructions)]
        if issues.count == 1, let issue = issues.first {
            var lines: [Prompt] = [
                "\(issue.titleText) (\(name: issue.repo.name)#\(issue.number))", "",
                issue.body.isEmpty ? "" : Prompt(issue.bodyText.prefix(1500)),
            ]
            lines += extra
            if closesLines { lines += ["", "Closes \(name: issue.repo.slug)#\(issue.number)"] }
            return lines.joined(separator: "\n")
        }
        var lines: [Prompt] = ["Work on these together. They look related; open one PR that addresses all of them."]
        lines += issues.map { "- \(name: $0.repo.name)#\($0.number) \($0.titleText)" }
        lines += extra
        if closesLines {
            lines.append("")
            lines += issues.map { "Closes \(name: $0.repo.slug)#\($0.number)" }
        }
        return lines.joined(separator: "\n")
    }
}

/// Links PRs to sessions: a PR whose head branch is one of a session's branches, in one of its repos, is tracked by
/// it.
public enum PullTracking {
    /// The sessions' tracked PRs heed knows nothing of (no summary from the sync, no detail), unwatched or not: each is
    /// fetched so its card never stays a bare header. Merged and closed ones have a summary or detail saying so.
    public static func needingFirstDetail(
        sessions: [Session], github: GitHubState, details: [String: PullDetail]
    ) -> [PullRef] {
        var seen = Set<PullRef>()
        return sessions.flatMap(\.trackedPRs).filter { ref in
            github.pull(ref) == nil && details[ref.description] == nil && seen.insert(ref).inserted
        }
    }

    /// Tracked PRs whose summary no sync or detail has read for `age` seconds, or ever, that the cache still calls
    /// open: what the sync's tracked query could not answer for, and the only way to learn they merged. Merged and
    /// closed ones are done. `skip`: refs asked for lately (a PR GitHub will not answer for would be asked every tick).
    public static func stale(
        sessions: [Session], github: GitHubState, now: Date, age: TimeInterval, skip: Set<PullRef> = []
    ) -> [PullRef] {
        var seen = Set<PullRef>()
        return sessions.flatMap(\.trackedPRs).filter { ref in
            guard seen.insert(ref).inserted, !skip.contains(ref) else { return false }
            guard let pull = github.pull(ref), pull.state == .open else { return false }
            return github.syncedAt(of: ref).map { now.timeIntervalSince($0) >= age } ?? true
        }
    }

    /// What the sync's PRs change in who tracks what: a PR on one of a session's branches is tracked by that session,
    /// and a PR is tracked by one session only (`PullOwnership`). Where several sessions claim it (they share a
    /// worktree, or ran on the same branch), one wins and the others stop tracking it for good.
    public static func changes(
        sessions: [Session], pulls: [PullRequest], worktrees: [Worktree] = [], now: Date = Date()
    ) -> [DomainChange] {
        var updated = sessions
        for pull in pulls {
            let claimants = updated.filter { PullOwnership.claims($0, pull: pull) }
            guard let winner = PullOwnership.winner(among: claimants, pull: pull, worktrees: worktrees),
                  let at = updated.firstIndex(where: { $0.id == winner.id })
            else { continue }
            updated[at].track(pull.ref, because: "branch \(pull.headBranch)", at: now)
            for index in updated.indices where index != at && updated[index].trackedPRs.contains(pull.ref) {
                PullOwnership.release(pull.ref, from: &updated[index], to: updated[at], at: now)
            }
        }
        return zip(sessions, updated).compactMap { $0 == $1 ? nil : .sessionUpserted($1) }
    }

    /// PRs that mention one of a session's PRs: yours, open, and opened after the session started are its own
    /// (follow-ups, companion changes); anyone else's are only suggested.
    /// `taken`: PRs another session tracks (or is on the branch of). A PR has one tracker, so those are only suggested.
    public static func linked(
        _ references: [PullDetail.Reference], session: Session, viewer: String?, taken: Set<PullRef> = []
    ) -> (track: [PullDetail.Reference], suggest: [PullDetail.Reference]) {
        let fresh = references.filter { reference in
            !session.trackedPRs.contains(reference.ref) && !session.untrackedPRs.contains(reference.ref)
                && reference.state == "OPEN"
        }
        let mine = fresh.filter { reference in
            !taken.contains(reference.ref) && viewer.map { reference.author?.lowercased() == $0.lowercased() } == true
                && (reference.createdAt.map { $0 >= session.createdAt } ?? false)
        }
        return (mine, fresh.filter { !mine.contains($0) })
    }
}

/// A session follows its worktrees from branch to branch: merge, then `git switch -c next`, and the session is on
/// `next` too.
public enum BranchFollowing {
    public static func follow(_ session: Session, worktrees: [Worktree], now: Date = Date()) -> Session {
        var session = session
        for worktree in worktrees where session.owns(worktree) {
            if !session.worktreePaths.contains(worktree.path) { session.worktreePaths.append(worktree.path) }
            guard let branch = worktree.branch, !session.branches.contains(branch) else { continue }
            session.branches.append(branch)
            session.record("now on \(branch) in \(worktree.repo.name)", at: now)
        }
        return session
    }
}
