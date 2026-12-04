import Foundation

// The glue between what heed already does and the recall store: a summary written, a PR merged, a review thread
// opened or resolved, text arriving. Pure planners (`RecallFeed`, `RecallCardBackfill`) say what goes in; the library
// methods put it in the index of the right org. Nothing here calls a model but the closure a caller hands in.

// MARK: Summaries

public extension RecallLibrary {
    /// Remembers one written summary in the index of the org its first repo belongs to, after bringing what is known
    /// of its repos' visibility up to date (a repo that does not answer stays private). Marks the session as carded,
    /// so the backfill does not ask for it again.
    @discardableResult
    func remember(
        _ memory: SummaryMemory, routing: RecallRouting, lookup: RepoVisibilityLookup?, now: Date = Date()
    ) async throws -> RememberResult {
        let target = try index(for: routing.instance(ofRepos: memory.entry.repos))
        if let lookup {
            try await RecallVisibility.refresh(memory.entry.repos, in: target, lookup: lookup, now: now)
        }
        let result = try await target.remember(memory)
        try await target.setMeta(RecallCardBackfill.metaKey(memory.entry.id), "done")
        return result
    }

    /// The decisions on record for `components` in the org `repos` belong to, current ones only: what the summary call
    /// is given as "Known decisions", so a card can name the one it replaces. Empty when the index has none, or
    /// cannot be opened.
    func knownDecisions(
        components: [String], repos: [String], routing: RecallRouting, limit: Int = 12
    ) async -> [RecallCard] {
        let org = routing.instance(ofRepos: repos)
        guard !components.isEmpty, let target = try? index(for: org) else { return [] }
        var found: [RecallCard] = []
        var seen: Set<String> = []
        for name in components {
            guard let cards = try? await target.cards(component: name, as: org, limit: limit) else { continue }
            for card in cards where seen.insert(card.id).inserted {
                found.append(card)
            }
        }
        return Array(found.sorted { $0.validFrom > $1.validFrom }.prefix(limit))
    }

    /// Whether the org's index has taken this session's summary into the card store.
    func isCarded(_ session: String, repos: [String], routing: RecallRouting) async -> Bool {
        guard let target = try? index(for: routing.instance(ofRepos: repos)) else { return false }
        return await (try? target.meta(RecallCardBackfill.metaKey(session))) != nil
    }

    /// Puts a batch of what the GitHub sync learnt into the indexes of the orgs it is about: the text, the components
    /// merged PRs derive, the cards merged work settles, and the loose ends review threads open and close.
    func apply(_ batch: RecallFeed.Batch, routing: RecallRouting, lookup: RepoVisibilityLookup?) async throws {
        if !batch.documents.isEmpty {
            try await ingest(batch.documents, route: { routing.instance(of: $0) }, lookup: lookup)
        }
        var merged: [String: [MergedPull]] = [:]
        for pull in batch.merged {
            merged[routing.instance(ofRepos: [RecallFeed.repo(ofRef: pull.ref)]), default: []].append(pull)
        }
        for (org, pulls) in merged {
            try await index(for: org).recordMergedPulls(pulls)
        }
        for settled in batch.settled {
            try await index(for: routing.instance(ofRepos: settled.repos)).markMerged(session: settled.session)
        }
        for sync in batch.threads {
            try await index(for: routing.instance(ofRepos: [sync.repo]))
                .syncReviewThreads(pull: sync.pull, open: sync.open, at: sync.at)
        }
    }
}

// MARK: The GitHub sync

/// What the sync's PRs and issues change in the store. Pure: the app hands over what it holds, before and after.
public enum RecallFeed {
    /// One PR as the store reads it.
    public struct PullFact: Hashable, Sendable {
        public var ref: String
        public var repo: String
        /// Its title and description; nil for a PR only the list has seen.
        public var document: RecallDocument?
        public var merged: Bool
        public var mergedAt: Date
        /// The review threads that are open on it.
        public var open: [OpenThread]
        /// Whether its threads were read at all (a PR the list has seen has none to say).
        public var hasThreads: Bool

        public init(
            ref: String, repo: String, document: RecallDocument? = nil, merged: Bool = false, mergedAt: Date = Date(),
            open: [OpenThread] = [], hasThreads: Bool = false
        ) {
            self.ref = ref
            self.repo = repo
            self.document = document
            self.merged = merged
            self.mergedAt = mergedAt
            self.open = open
            self.hasThreads = hasThreads
        }
    }

    /// A session as far as merged work goes: its repos, the PRs it tracks, the files its entry says it changed.
    public struct SessionFact: Hashable, Sendable {
        public var id: String
        public var repos: [String]
        public var pulls: [String]
        public var files: [String]

        public init(id: String, repos: [String], pulls: [String], files: [String]) {
            self.id = id
            self.repos = repos
            self.pulls = pulls
            self.files = files
        }
    }

    public struct State: Equatable, Sendable {
        public var pulls: [String: PullFact]
        public var issues: [String: RecallDocument]
        public var sessions: [SessionFact]

        public init(
            pulls: [String: PullFact] = [:], issues: [String: RecallDocument] = [:], sessions: [SessionFact] = []
        ) {
            self.pulls = pulls
            self.issues = issues
            self.sessions = sessions
        }
    }

    public struct ThreadSync: Equatable, Sendable {
        public var pull: String
        public var repo: String
        public var open: [OpenThread]
        public var at: Date
    }

    public struct Settled: Equatable, Sendable {
        public var session: String
        public var repos: [String]
    }

    public struct Batch: Equatable, Sendable {
        public var documents: [RecallDocument] = []
        public var threads: [ThreadSync] = []
        /// Every merged PR with the files its session changed (components are derived across all of them).
        public var merged: [MergedPull] = []
        /// Sessions that have a PR that merged now.
        public var settled: [Settled] = []

        public var isEmpty: Bool { documents.isEmpty && threads.isEmpty && merged.isEmpty && settled.isEmpty }
    }

    /// `org/repo` of `org/repo#12`.
    public static func repo(ofRef ref: String) -> String { String(ref.split(separator: "#").first ?? "") }

    /// The facts of what the app holds: details (text, threads, state) and the list's PRs (state only).
    public static func state(
        details: [PullDetail], pulls: [PullRequest], issues: [Issue], sessions: [Session],
        entries: [String: LedgerEntry]
    ) -> State {
        var facts: [String: PullFact] = [:]
        for pull in pulls {
            facts[pull.ref.description] = PullFact(
                ref: pull.ref.description, repo: pull.ref.repo.slug, merged: pull.state == .merged,
                mergedAt: pull.updatedAt
            )
        }
        for detail in details {
            let key = detail.ref.description
            let merged = detail.state?.uppercased() == "MERGED" || facts[key]?.merged == true
            facts[key] = PullFact(
                ref: key, repo: detail.ref.repo.slug, document: RecallDocuments.of(detail), merged: merged,
                mergedAt: facts[key]?.mergedAt ?? detail.fetchedAt,
                open: detail.threads.filter { !$0.isResolved }.map {
                    OpenThread(id: $0.id, pull: key, text: $0.body.display, at: detail.fetchedAt)
                },
                hasThreads: true
            )
        }
        return State(
            pulls: facts, issues: Dictionary(issues.map { ($0.id, RecallDocuments.of($0)) }) { first, _ in first },
            sessions: sessions.map { session in
                SessionFact(
                    id: session.id, repos: entries[session.id]?.repos ?? session.repos.map(\.slug),
                    pulls: session.trackedPRs.map(\.description), files: entries[session.id]?.files ?? []
                )
            }
        )
    }

    /// What changed between two states and the store has not seen: PR and issue text that is new or reworded, the
    /// threads of a PR whose open set moved, and (when a PR merged) the merged PRs and the sessions behind them.
    /// From `State()` it is everything, which is the launch pass.
    public static func batch(from before: State, to after: State) -> Batch {
        var batch = Batch()
        func spelled(_ document: RecallDocument?) -> [String]? { document.map { [$0.title, $0.body] } }
        for (ref, fact) in after.pulls.sorted(by: { $0.key < $1.key }) {
            let was = before.pulls[ref]
            if let document = fact.document, spelled(was?.document) != spelled(document) {
                batch.documents.append(document)
            }
            if fact.hasThreads, was?.hasThreads != true || Set(was?.open.map { [$0.id, $0.text] } ?? []) !=
                Set(fact.open.map { [$0.id, $0.text] })
            {
                batch.threads.append(ThreadSync(pull: ref, repo: fact.repo, open: fact.open, at: fact.mergedAt))
            }
        }
        for (id, document) in after.issues.sorted(by: { $0.key < $1.key }) {
            if let was = before.issues[id], was.title == document.title, was.body == document.body { continue }
            batch.documents.append(document)
        }
        let newlyMerged = Set(after.pulls.values.filter { $0.merged && before.pulls[$0.ref]?.merged != true }
            .map(\.ref))
        guard !newlyMerged.isEmpty else { return batch }
        for fact in after.pulls.values.filter(\.merged).sorted(by: { $0.ref < $1.ref }) {
            let files = after.sessions.filter { $0.pulls.contains(fact.ref) }.flatMap(\.files)
            if !files.isEmpty {
                batch.merged.append(MergedPull(
                    ref: fact.ref,
                    files: Array(Set(files)).sorted(),
                    mergedAt: fact.mergedAt
                ))
            }
        }
        for session in after.sessions where !newlyMerged.isDisjoint(with: session.pulls) {
            batch.settled.append(Settled(session: session.id, repos: session.repos))
        }
        return batch
    }

    /// The timeline's lines as documents.
    public static func timelineDocuments(_ events: [LoggedEvent], domain: Domain) -> [RecallDocument] {
        Timeline.items(from: events, domain: domain).map(RecallDocuments.of)
    }
}

// MARK: Old entries

/// The one-time pass that gives old ledger entries their cards: a few at a time, in the background, from the entry's
/// own words (the session record is mostly gone), through whatever `ask` is. Bounded in calls per pass and per
/// launch; stops at the first refusal (a cap, a missing login) and tries again next launch.
public enum RecallCardBackfill {
    public static let perPass = 3
    public static let perLaunch = 30
    /// How long to wait between passes.
    public static let interval: Duration = .seconds(300)

    public static func metaKey(_ session: String) -> String { "cards.\(session)" }

    /// An entry with nothing to find a decision in is marked and never asked about.
    public static func worthAsking(_ entry: LedgerEntry) -> Bool {
        entry.what != nil || entry.why != nil || !entry.decisions.isEmpty || entry.summary != nil
    }

    static func lines(_ entry: LedgerEntry) -> [String] {
        var out: [String] = []
        if let what = entry.what ?? entry.summary { out.append(what) }
        out += [entry.why, entry.how].compactMap(\.self)
        out += entry.decisions.map { "Decision: \($0)" }
        out += entry.followUps.map { "Follow-up: \($0)" }
        return out.filter { !$0.isEmpty }
    }

    /// The entry's words as the call's input: everything in it is heed's own record, so a quote can come from it.
    public static func inputs(_ entry: LedgerEntry) -> SummaryInputs {
        SummaryInputs(
            title: entry.title, repo: entry.repos.first, branch: entry.chat ? nil : entry.branch,
            timeline: lines(entry), lastMessage: nil
        )
    }

    /// The agent's tier at best: nobody quoted you here.
    public static func evidence(_ entry: LedgerEntry) -> RecallEvidence {
        RecallEvidence(lines(entry).map { RecallEvidence.Piece($0, .agent) })
    }

    public static let instructions =
        "This is an older summary, not the session. Take only decisions the text itself states, each with a quote "
            + "copied from it. Leave decision_cards empty when none is stated."

    public struct Outcome: Equatable, Sendable {
        public var asked = 0
        public var remembered = 0
        public var skipped = 0
        /// The ask failed: do not go on this launch.
        public var stopped = false
    }

    /// One pass over `entries` (newest first): up to `limit` calls, every entry that needs none marked on the way.
    public static func pass(
        _ entries: [LedgerEntry], library: RecallLibrary, routing: RecallRouting, lookup: RepoVisibilityLookup?,
        limit: Int = perPass, ask: @Sendable (SummaryInputs) async throws -> SummaryAnswer
    ) async -> Outcome {
        var outcome = Outcome()
        for entry in entries {
            guard outcome.asked < limit else { break }
            if await library.isCarded(entry.id, repos: entry.repos, routing: routing) { continue }
            let at = entry.summarizedAt ?? entry.endedAt ?? entry.startedAt
            var memory = SummaryMemory(entry: entry, at: at, mergedPull: entry.outcome == "merged")
            if worthAsking(entry) {
                outcome.asked += 1
                do {
                    let answer = try await ask(inputs(entry))
                    memory.drafts = answer.cards
                    memory.evidence = evidence(entry)
                } catch {
                    outcome.stopped = true
                    return outcome
                }
            } else {
                outcome.skipped += 1
            }
            do {
                try await library.remember(memory, routing: routing, lookup: lookup)
                outcome.remembered += 1
            } catch {
                outcome.stopped = true
                return outcome
            }
        }
        return outcome
    }
}
