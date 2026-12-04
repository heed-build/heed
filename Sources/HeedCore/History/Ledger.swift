import Foundation

/// One line of History's ledger: a piece of work (a session in its worktrees, or a chat), kept after its worktree is
/// gone, with what a cheap model wrote about it and the facts heed knows without one.
public struct LedgerEntry: Identifiable, Codable, Hashable, Sendable {
    /// The session's id: one entry per session, whatever its worktrees.
    public var id: String
    public var title: String
    /// `org/name` of each repo, the first one first; empty for a chat.
    public var repos: [String]
    public var host: String?
    public var branch: String
    public var chat: Bool
    public var agent: String
    public var startedAt: Date
    /// When the session ended; nil while it runs.
    public var endedAt: Date?
    /// In words: `active`, `PR open`, `merged`, `closed`, `abandoned`, `cleaned up`, `promoted`.
    public var outcome: String
    public var pulls: [PullRef]
    public var diff: DiffStat?
    /// The files the work changed, most changed first (at most `Ledger.fileLimit`).
    public var files: [String]
    /// The agent's working time, from its reported states; `estimated` when some were read from the screen.
    public var agentTime: TimeInterval?
    public var agentTimeEstimated: Bool
    /// The model, tokens and cost the agent reported for the session.
    public var usage: AgentUsage?

    /// The old free-form summary. New entries keep `what` and `how` joined here too, so what reads `summary` keeps
    /// working; an entry written before the structured summary has only this, shown until its next rewrite.
    public var summary: String?
    /// The result in one sentence: what the work achieved (or is achieving). The title is a short form of it.
    public var what: String?
    /// The reason in one sentence: from the prompt, the linked issue, the goal and the review discussion.
    public var why: String?
    /// The approach, a short paragraph: from the diff, the commits and the decisions.
    public var how: String?
    /// The components the work touched, named the way the repo names things (at most `Ledger.affectsLimit`).
    public var affects: [String]?
    /// What the world looked like when this was written (commits, PR states, asks answered): the gate compares it
    /// with now to see whether anything happened since.
    public var basis: SummaryBasis?
    public var decisions: [String]
    public var followUps: [String]
    public var source: Source?
    /// What made heed write it (`PR opened`, `on demand`), and when.
    public var trigger: String?
    public var summarizedAt: Date?
    /// The last attempt failed: why (no agent logged in, the daily cap). The previous summary stays.
    public var failure: String?
    /// What the work was (`WorkKind`'s raw value, kept as text so a kind this build does not know still reads).
    public var kind: String?

    public var workKind: WorkKind? { kind.flatMap(WorkKind.init(rawValue:)) }

    /// Whether the structured summary (what, why, how, affects) was written for it.
    public var isStructured: Bool { what != nil || why != nil || how != nil || affects != nil }

    /// What the work was and why, in the words the Mindmap, the campaigns and a new session's brief use: `what`
    /// then `why`; an old entry's summary until it is rewritten.
    public var gist: String? {
        let parts = [what, why].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? summary : parts.joined(separator: " ")
    }

    public enum Source: String, Codable, Hashable, Sendable {
        /// Written by heed's cheap model.
        case model
        /// The agent's own `heed-summary:` sign-off; the model only filled in the rest.
        case signOff = "sign-off"
        /// Edited by you.
        case edited
    }

    public init(
        id: String, title: String, repos: [String] = [], host: String? = nil, branch: String = "", chat: Bool = false,
        agent: String = "", startedAt: Date, endedAt: Date? = nil, outcome: String = "active", pulls: [PullRef] = [],
        diff: DiffStat? = nil, files: [String] = [], agentTime: TimeInterval? = nil, agentTimeEstimated: Bool = false,
        usage: AgentUsage? = nil, summary: String? = nil, what: String? = nil, why: String? = nil, how: String? = nil,
        affects: [String]? = nil, decisions: [String] = [], followUps: [String] = [],
        source: Source? = nil, trigger: String? = nil, summarizedAt: Date? = nil, failure: String? = nil
    ) {
        self.id = id
        self.title = title
        self.repos = repos
        self.host = host
        self.branch = branch
        self.chat = chat
        self.agent = agent
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.outcome = outcome
        self.pulls = pulls
        self.diff = diff
        self.files = files
        self.agentTime = agentTime
        self.agentTimeEstimated = agentTimeEstimated
        self.usage = usage
        self.summary = summary
        self.what = what
        self.why = why
        self.how = how
        self.affects = affects
        self.decisions = decisions
        self.followUps = followUps
        self.source = source
        self.trigger = trigger
        self.summarizedAt = summarizedAt
        self.failure = failure
    }

    /// The repo's name, or `chat`.
    public var place: String {
        let name = repos.first.map { String($0.split(separator: "/").last ?? "") } ?? "chat"
        return host.map { "\(name) @\($0)" } ?? name
    }

    /// The newest of its dates: how the ledger is ordered.
    public var updatedAt: Date { [summarizedAt, endedAt, startedAt].compactMap(\.self).max() ?? startedAt }
}

/// `+212 −38 · 9 files`.
public struct DiffStat: Codable, Hashable, Sendable {
    public var files: Int
    public var added: Int
    public var removed: Int

    public init(files: Int, added: Int, removed: Int) {
        self.files = files
        self.added = added
        self.removed = removed
    }

    public var text: String { "+\(added) −\(removed) · \(files) file\(files == 1 ? "" : "s")" }

    /// `git diff --shortstat`: ` 3 files changed, 212 insertions(+), 38 deletions(-)`; nil when it says nothing.
    public static func parse(_ shortstat: String) -> DiffStat? {
        func number(before word: String) -> Int {
            guard let range = shortstat.range(of: #"(\d+) \#(word)"#, options: .regularExpression) else { return 0 }
            return Int(shortstat[range].split(separator: " ").first ?? "") ?? 0
        }
        let files = number(before: "files? changed")
        guard files > 0 else { return nil }
        return DiffStat(files: files, added: number(before: "insertions?"), removed: number(before: "deletions?"))
    }
}

/// What makes heed write a ledger summary on its own (`[summary] when`), and on demand.
public enum LedgerTrigger: String, CaseIterable, Codable, Hashable, Sendable {
    case prOpened = "pr_opened"
    case prMerged = "pr_merged"
    /// Before a worktree is removed: the removal waits for it (or `Ledger.removalWait`).
    case worktreeRemoved = "worktree_removed"
    /// No activity for `[summary] idle_hours`.
    case idle
    case chatClosed = "chat_closed"
    /// You asked (`ledger.summarize`); never off.
    case onDemand = "on_demand"

    public var title: String {
        switch self {
        case .prOpened: "PR opened"
        case .prMerged: "PR merged"
        case .worktreeRemoved: "worktree removed"
        case .idle: "idle"
        case .chatClosed: "chat closed"
        case .onDemand: "on demand"
        }
    }

    /// The ones `[summary] when` can name.
    public static let configurable: [LedgerTrigger] = [.prOpened, .prMerged, .worktreeRemoved, .idle, .chatClosed]
}

/// What a ledger entry includes (`[summary] include`): files come from git, the rest from the model.
public enum LedgerPart: String, CaseIterable, Codable, Hashable, Sendable {
    case summary, decisions
    case followUps = "follow_ups"
    case files

    public var title: String {
        switch self {
        case .summary: "Summary"
        case .decisions: "Decisions"
        case .followUps: "Follow-ups"
        case .files: "Files"
        }
    }
}

/// `[summary]`'s ledger keys.
public struct LedgerSettings: Equatable, Sendable {
    public var when: Set<LedgerTrigger> = [.prOpened, .prMerged, .worktreeRemoved, .idle]
    public var idleHours = 24
    public var include: Set<LedgerPart> = Set(LedgerPart.allCases)
    /// `[summary.prompts]`: a short instruction per field, added to heed's own for it.
    public var prompts: [SummaryField: String] = [:]

    public init() {}

    public func writes(on trigger: LedgerTrigger) -> Bool { trigger == .onDemand || when.contains(trigger) }
}

public enum Ledger {
    /// How long a removal waits for its summary before going ahead.
    public static let removalWait: Duration = .seconds(30)
    public static let fileLimit = 12
    /// A summary names this many components at most.
    public static let affectsLimit = 6

    /// The facts heed knows of a session without a model: where, when, how it ended, its PRs and what its agent used.
    /// `previous` keeps what was written before (summary, decisions, diff, files, agent time).
    public static func facts(
        session: Session, closed: HistoryEntry?, pulls: GitHubState, previous: LedgerEntry?
    ) -> LedgerEntry {
        var entry = previous ?? LedgerEntry(id: session.id, title: session.title, startedAt: session.createdAt)
        entry.title = session.title
        entry.repos = session.repos.map(\.slug)
        entry.host = session.host
        entry.branch = session.branch
        entry.chat = session.isChat
        entry.agent = session.agent
        entry.startedAt = session.createdAt
        entry.endedAt = closed?.closedAt
        entry.pulls = session.trackedPRs
        entry.usage = session.usage ?? entry.usage
        entry.outcome = outcome(session: session, closed: closed, pulls: pulls)
        let titles = session.trackedPRs.compactMap { pulls.pull($0)?.title }
        entry.kind = SessionBadges.kind(of: session, pullTitles: titles)?.rawValue ?? entry.kind
        return entry
    }

    /// `merged`, `PR open`, `parked`, `active`, or how it closed.
    static func outcome(session: Session, closed: HistoryEntry?, pulls: GitHubState) -> String {
        if let closed { return closed.outcome.rawValue }
        let states = session.trackedPRs.compactMap { pulls.pull($0)?.state }
        if !states.isEmpty, states.allSatisfy({ $0 == .merged }) { return "merged" }
        if states.contains(.open) { return "PR open" }
        return session.parked ? "parked" : "active"
    }

    /// Why the work was started, as the structured call reads it: the session's own prompt (yours), the issues it
    /// links, and its goal with the criteria (`goal`: the goal's title and its done-when lines, yours).
    public static func reason(session: Session, goal: String?) -> Prompt? {
        var lines: [Prompt] = []
        let prompt = session.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prompt.isEmpty { lines.append("Prompt: \(owner: String(prompt.prefix(1500)))") }
        let issues = session.issues.map { "\(name: $0.description)" as Prompt }
        if !issues.isEmpty { lines.append("Linked issues: \(issues.joined(separator: ", "))") }
        if let goal, !goal.isEmpty { lines.append("Goal: \(owner: String(goal.prefix(1500)))") }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    /// What the model reads for `session`.
    public static func inputs(session: Session, git: String?, pulls: [PullDetail]) -> SummaryInputs {
        let pull = pulls.map { detail -> Prompt in
            var lines: [Prompt] = [
                "#\(detail.ref.number) \(detail.title) (\(name: detail.state?.lowercased() ?? "open"))",
            ]
            if !detail.body.isEmpty { lines.append(Prompt(detail.body)) }
            lines += detail.reviews.compactMap { review in
                review.state.isEmpty ? nil : "\(name: review.author): \(name: review.state.lowercased())"
            }
            lines += detail.threads.prefix(10).map { thread in
                "- \(name: thread.author) on \(name: thread.path)\(thread.isResolved ? " (resolved)" : ""): "
                    + "\(thread.body)"
            }
            return lines.joined(separator: "\n")
        }.joined(separator: "\n\n")
        return SummaryInputs(
            quoting: .owner(session.title), repo: session.repos.first?.slug,
            branch: session.isChat ? nil : session.branch, git: git, pullRequest: pull.isEmpty ? nil : pull,
            timeline: session.timeline.map { .owner("\($0.at.formatted(.iso8601)) \($0.text)") },
            lastMessage: session.lastMessage
        )
    }

    /// What the structured call is given beyond the facts.
    public struct Context: Sendable {
        /// Why it was started: the session's prompt, the linked issues, the goal and its criteria.
        public var reason: Prompt?
        /// The changed files grouped into components, and the names the repo already uses for them.
        public var candidates: [ComponentCandidate]
        public var vocabulary: [String]
        /// The world as it is now, kept on the entry so the gate can tell what happened after.
        public var basis: SummaryBasis?
        /// `[summary.prompts]`.
        public var prompts: [SummaryField: String]
        /// The decisions already on record for the components it touches ("Known decisions"), so a card can say
        /// which one it replaces. They ride in the call that is made anyway.
        public var decisions: [RecallCard]

        public init(
            reason: Prompt? = nil, candidates: [ComponentCandidate] = [], vocabulary: [String] = [],
            basis: SummaryBasis? = nil, prompts: [SummaryField: String] = [:], decisions: [RecallCard] = []
        ) {
            self.reason = reason
            self.candidates = candidates
            self.vocabulary = vocabulary
            self.basis = basis
            self.prompts = prompts
            self.decisions = decisions
        }
    }

    /// What one summary write produced: the entry, and what the same call said of decisions (`decision_cards`) with
    /// the record those decisions are checked against. Nothing is called a second time for the cards.
    public struct Written: Sendable {
        public var entry: LedgerEntry
        public var drafts: [DecisionDraft] = []
        public var evidence = RecallEvidence()
    }

    /// The model's part, written into `entry`: what, why, how, affects (the `summary` part), the decisions and the
    /// follow-ups, from one call, as far as `include` asks. A failure keeps what was there and says why.
    /// `signedOff`: the agent's own `heed-summary:` line (`SignOff`); it is the `what`, and the model fills in the
    /// rest. The old `summary` is kept as `what` and `how` joined.
    public static func write(
        _ entry: LedgerEntry, inputs: SummaryInputs, include: Set<LedgerPart>, trigger: LedgerTrigger,
        summarizer: Summarizer, instructions: String, context: Context = Context(), signedOff: String? = nil,
        now: Date
    ) async -> LedgerEntry {
        await written(
            entry, inputs: inputs, include: include, trigger: trigger, summarizer: summarizer,
            instructions: instructions, context: context, signedOff: signedOff, now: now
        ).entry
    }

    /// `write`, with the call's decision cards and the evidence they are checked against.
    public static func written(
        _ entry: LedgerEntry, inputs: SummaryInputs, include: Set<LedgerPart>, trigger: LedgerTrigger,
        summarizer: Summarizer, instructions: String, context: Context = Context(), signedOff: String? = nil,
        now: Date
    ) async -> Written {
        var entry = entry
        func stamp() {
            entry.trigger = trigger.title
            entry.summarizedAt = now
            entry.failure = nil
            entry.basis = context.basis ?? entry.basis
        }
        if let signedOff {
            entry.what = signedOff
            entry.summary = joined(signedOff, entry.how)
            entry.source = .signOff
            stamp()
            guard !include.isDisjoint(with: [.summary, .decisions, .followUps]) else {
                entry.decisions = []
                entry.followUps = []
                return Written(entry: entry)
            }
        }
        var inputs = inputs
        inputs.sections += StructuredSummary.sections(
            reason: context.reason, candidates: context.candidates, vocabulary: context.vocabulary,
            last: entry, decisions: context.decisions
        )
        var drafts: [DecisionDraft] = []
        var extra = instructions
        if let signedOff {
            extra += (extra.isEmpty ? "" : "\n") + "The agent summarized the work itself: \"\(signedOff)\". "
                + "Use that as what; write the other fields from the input."
        }
        let left = [LedgerPart.decisions, .followUps].filter { !include.contains($0) }
        if !left.isEmpty {
            extra += (extra.isEmpty ? "" : "\n") + "Leave these out (empty lists): "
                + left.map { $0.title }.joined(separator: ", ") + "."
        }
        do {
            let written = try await summarizer.structured(
                inputs: inputs, instructions: extra, prompts: context.prompts, caller: "ledger.\(trigger.rawValue)"
            ).answer
            if include.contains(.summary) || signedOff != nil {
                entry.what = signedOff ?? nonEmpty(written.what) ?? entry.what
                entry.why = nonEmpty(written.why)
                entry.how = nonEmpty(written.how)
                entry.affects = Components.normalize(written.affects, known: context.vocabulary)
                entry.summary = joined(entry.what, entry.how)
            }
            entry.decisions = include.contains(.decisions) ? written.decisions : []
            entry.followUps = include.contains(.followUps) ? written.followUps : []
            entry.source = signedOff == nil ? .model : .signOff
            stamp()
            drafts = written.cards
        } catch {
            entry.failure = "\(error)"
        }
        return Written(entry: entry, drafts: drafts, evidence: RecallEvidence(inputs: inputs))
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    /// `what` and `how` as the one paragraph `summary` has always been.
    static func joined(_ what: String?, _ how: String?) -> String? {
        let parts = [what, how].compactMap { nonEmpty($0) }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    /// Sessions a domain change asks a summary of: a PR newly tracked (opened), a tracked PR newly merged, a chat
    /// closed. Worktree removal and idle are asked for where they happen.
    public static func triggers(before: Domain, after: Domain, settings: LedgerSettings) -> [(String, LedgerTrigger)] {
        var found: [(String, LedgerTrigger)] = []
        let old = Dictionary(before.sessions.map { ($0.id, $0) }) { first, _ in first }
        if settings.when.contains(.prOpened) {
            for session in after.sessions {
                guard let was = old[session.id] else { continue }
                if session.trackedPRs.contains(where: { !was.trackedPRs.contains($0) }) {
                    found.append((session.id, .prOpened))
                }
            }
        }
        if settings.when.contains(.prMerged) {
            let merged = { (domain: Domain, ref: PullRef) in
                domain.github.pull(ref)?.state == .merged || domain.pullDetails[ref.description]?.state == "MERGED"
            }
            for session in after.sessions + after.history.map(\.session)
                where session.trackedPRs.contains(where: { merged(after, $0) && !merged(before, $0) })
            {
                found.append((session.id, .prMerged))
            }
        }
        if settings.when.contains(.chatClosed) {
            for entry in after.history where entry.session.isChat && old[entry.id] != nil {
                found.append((entry.id, .chatClosed))
            }
        }
        var seen: Set<String> = []
        return found.filter { seen.insert($0.0).inserted }
    }

    /// Sessions idle for `settings.idleHours` that have no summary since their last activity.
    public static func idle(
        sessions: [Session], entries: [String: LedgerEntry], settings: LedgerSettings, now: Date
    ) -> [String] {
        guard settings.when.contains(.idle), settings.idleHours > 0 else { return [] }
        let limit = TimeInterval(settings.idleHours) * 3600
        return sessions.filter { session in
            guard now.timeIntervalSince(session.lastActivity) >= limit else { return false }
            guard let written = entries[session.id]?.summarizedAt else { return true }
            return written < session.lastActivity
        }.map(\.id)
    }

    /// Runs `summarize`, then `remove` once it finished or `timeout` passed on `clock`, whichever is first: a removal
    /// never waits on a model for long, and never starts before the summary had its chance.
    ///
    /// On the continuous clock (the default) the timeout is armed on a dispatch queue, not slept on the cooperative
    /// pool: on a pool that is full of other work a `Task.sleep` resumes late, and a deadline that lags is a removal
    /// that waits on a model for as long as the pool is busy. Any other clock (a test's manual clock) is slept on, so
    /// the test moves its time instead of waiting for it.
    public static func summarizeThenRemove(
        timeout: Duration = removalWait,
        clock: any _Concurrency.Clock<Duration> = ContinuousClock(),
        summarize: @escaping @Sendable () async -> Void,
        remove: @Sendable () async -> Void
    ) async {
        // The summary goes on in the background past the timeout; its entry is written whenever it lands.
        let (done, signal) = AsyncStream<Void>.makeStream()
        Task {
            await summarize()
            signal.yield()
        }
        let giveUp: @Sendable () -> Void = { signal.yield() }
        var timer: Task<Void, Never>?
        if clock is ContinuousClock {
            let (seconds, attoseconds) = timeout.components
            let nanoseconds = max(0, seconds) * 1_000_000_000 + attoseconds / 1_000_000_000
            DispatchQueue.global(qos: .userInitiated)
                .asyncAfter(deadline: .now() + .nanoseconds(Int(nanoseconds)), execute: giveUp)
        } else {
            timer = Task {
                guard await (try? clock.sleep(for: timeout, tolerance: nil)) != nil else { return }
                giveUp()
            }
        }
        for await _ in done {
            break
        }
        signal.finish()
        timer?.cancel()
        await remove()
    }
}

/// What git says about a piece of work, for the ledger: its commits, its diff against the base, the files it touched.
public struct LedgerGit: Equatable, Sendable {
    /// `git log --oneline`, newest first.
    public var log: String
    public var diff: DiffStat?
    /// Most changed first.
    public var files: [String]
    /// All the changed files grouped into components (`Components.candidates`), not only the `files` kept.
    public var candidates: [ComponentCandidate] = []

    /// The text the model reads.
    public var text: String {
        [
            log.isEmpty ? nil : "Commits:\n\(log)",
            diff.map { "Diff: \($0.text)" },
            files.isEmpty ? nil : "Files:\n" + files.joined(separator: "\n"),
        ]
        .compactMap(\.self).joined(separator: "\n\n")
    }

    /// Reads `tip` (a worktree's HEAD, a branch, or an archive ref) against `origin/<base>` (or `base`) in the repo at
    /// `path`, where it lives. Nil when git cannot tell (the branch and its archive are gone).
    public static func read(
        path: String, tip: String, base: String, on location: Location = .local
    ) async -> LedgerGit? {
        func git(_ arguments: [String]) async -> String? {
            try? await ProcessRunner.output(
                on: location, "git", ["-C", path] + arguments, timeout: .seconds(15), caller: "ledger.git"
            )
        }
        guard await git(["rev-parse", "--verify", "--quiet", tip + "^{commit}"]) != nil else { return nil }
        let remote = "origin/\(base)"
        let from = await git(["rev-parse", "--verify", "--quiet", remote]) != nil ? remote : base
        let range = "\(from)...\(tip)"
        let log = await git(["log", "--oneline", "--no-decorate", "-n", "50", "\(from)..\(tip)"]) ?? ""
        let short = await git(["diff", "--shortstat", range]) ?? ""
        let numstat = await git(["diff", "--numstat", range]) ?? ""
        return LedgerGit(
            log: log.trimmingCharacters(in: .whitespacesAndNewlines), diff: DiffStat.parse(short),
            files: files(numstat), candidates: Components.candidates(files: allFiles(numstat))
        )
    }

    /// Every path of a `git diff --numstat`.
    static func allFiles(_ numstat: String) -> [String] {
        numstat.split(separator: "\n").compactMap { line -> String? in
            let fields = line.split(separator: "\t", maxSplits: 2).map(String.init)
            return fields.count == 3 ? fields[2] : nil
        }
    }

    /// `git diff --numstat` lines, most changed first (binary files last), at most `Ledger.fileLimit`.
    static func files(_ numstat: String) -> [String] {
        numstat.split(separator: "\n").compactMap { line -> (String, Int)? in
            let fields = line.split(separator: "\t", maxSplits: 2).map(String.init)
            guard fields.count == 3 else { return nil }
            return (fields[2], (Int(fields[0]) ?? 0) + (Int(fields[1]) ?? 0))
        }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
        .prefix(Ledger.fileLimit).map(\.0)
    }
}
