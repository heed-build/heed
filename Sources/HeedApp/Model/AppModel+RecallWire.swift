import Foundation
import HeedCore

/// What feeds the recall store after launch (HeedCore/Recall/RecallWire): each written summary's decisions, the GitHub
/// sync's PR text, merged PRs and review threads, the timeline as it grows, and the old ledger entries' cards, a few
/// at a time. All of it runs off the main actor and only after the launch backfill; fixtures do none of it.
extension AppModel {
    // MARK: Summaries

    /// The decisions on record for the components a summary will touch: its previous entry's affects and the
    /// component candidates of the changed files. They go in the call that is made anyway.
    func knownDecisions(
        for session: Session, previous: LedgerEntry?, candidates: [ComponentCandidate]
    ) async -> [RecallCard] {
        guard !isFixture, recallReady else { return [] }
        let names = (previous?.affects ?? []) + candidates.map(\.name)
        let routing = recallRouting
        return await recall.knownDecisions(
            components: names, repos: session.repos.map(\.slug), routing: routing
        )
    }

    /// A new version of an entry was written: its decisions become cards, its follow-ups and the review threads open
    /// on its PRs become loose ends. When the gate said nothing changed no version exists and this is never reached.
    func rememberSummary(_ entry: LedgerEntry, session: Session, written: Ledger.Written?) {
        guard !isFixture, entry.failure == nil else { return }
        let merged = session.trackedPRs.contains { pullIsMerged($0) }
        let threads = session.trackedPRs.compactMap { pullDetails[$0.description] }.flatMap { detail in
            detail.threads.filter { !$0.isResolved }.map {
                OpenThread(id: $0.id, pull: detail.ref.description, text: $0.body.display, at: detail.fetchedAt)
            }
        }
        let memory = SummaryMemory(
            entry: entry, at: entry.summarizedAt ?? Date(), drafts: written?.drafts ?? [],
            evidence: written?.evidence ?? RecallEvidence(), mergedPull: merged, threads: threads
        )
        let routing = recallRouting
        Task.detached(priority: .utility) { [recall] in
            do {
                try await Perf.measure("recall.remember") {
                    try await recall.remember(memory, routing: routing, lookup: GitHubRepoVisibility())
                }
            } catch {
                NSLog("heed: could not remember a summary for recall: \(error)")
            }
        }
    }

    private func pullIsMerged(_ ref: PullRef) -> Bool {
        github.pull(ref)?.state == .merged || pullDetails[ref.description]?.state?.uppercased() == "MERGED"
    }

    // MARK: The GitHub sync

    /// PR and issue text that is new or reworded, merged PRs, and review threads that opened or were resolved reach
    /// the store a few seconds after the sync that learnt them, one pass at a time.
    func noticeRecallFeed() {
        guard !isFixture, recallReady else { return }
        recallFeedDirty = true
        guard !recallFeedBusy else { return }
        recallFeedBusy = true
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            while let self, recallFeedDirty {
                recallFeedDirty = false
                await feedRecall()
            }
            self?.recallFeedBusy = false
        }
    }

    private func feedRecall() async {
        let before = recallFeedState
        let details = Array(pullDetails.values)
        let pulls = github.pulls
        let issues = github.issues
        let all = sessions + history.map(\.session)
        let entries = ledger.entries
        let routing = recallRouting
        let (after, batch) = await Task.detached(priority: .utility) { () -> (RecallFeed.State, RecallFeed.Batch) in
            let perf = Perf.begin("recall.feed")
            defer { perf.end() }
            let after = RecallFeed.state(
                details: details, pulls: pulls, issues: issues, sessions: all, entries: entries
            )
            return (after, RecallFeed.batch(from: before, to: after))
        }.value
        do {
            if !batch.isEmpty {
                try await Perf.measure("recall.apply") {
                    try await recall.apply(batch, routing: routing, lookup: GitHubRepoVisibility())
                }
            }
            // Only what went in is remembered as sent: a failure sends it again with the next pass.
            recallFeedState = after
        } catch {
            NSLog("heed: could not feed the GitHub sync to recall: \(error)")
        }
    }

    // MARK: The timeline

    /// The timeline's new lines, a minute at a time, from where the backfill stopped.
    func startRecallTimeline(log: EventLog, since: Date) {
        Task { [weak self] in
            var watermark = since
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard let self else { return }
                let domain = currentDomain
                let routing = recallRouting
                let from = watermark.addingTimeInterval(0.001)
                let found: (documents: [RecallDocument], end: Date)? = await Task.detached(priority: .utility) {
                    let perf = Perf.begin("recall.timeline")
                    defer { perf.end() }
                    guard let events = try? await log.events(from: from, kinds: Timeline.kinds, limit: 5000),
                          !events.isEmpty else { return nil }
                    return (RecallFeed.timelineDocuments(events, domain: domain), events.map(\.at).max() ?? from)
                }.value
                guard let found else { continue }
                do {
                    try await recall.ingest(
                        found.documents, route: { routing.instance(of: $0) }, lookup: GitHubRepoVisibility()
                    )
                    watermark = found.end
                } catch {
                    NSLog("heed: could not index the timeline for recall: \(error)")
                }
            }
        }
    }

    // MARK: Old entries

    /// Gives the ledger entries written before the cards existed their cards: a few at a time, newest first, no more
    /// than a launch's share, only with model calls on, and it stops at the first refusal. What a repo's visibility
    /// does not say stays private.
    func startRecallCardBackfill() {
        guard !isFixture else { return }
        Task { [weak self] in
            var left = RecallCardBackfill.perLaunch
            while left > 0 {
                try? await Task.sleep(for: RecallCardBackfill.interval)
                guard let self else { return }
                guard config.llm.enabled else { continue }
                let entries = ledger.entries.values.sorted {
                    ($0.summarizedAt ?? $0.startedAt) > ($1.summarizedAt ?? $1.startedAt)
                }.prefix(400)
                let routing = recallRouting
                let summarizer = summarizer
                let instructions = RecallCardBackfill.instructions
                let outcome = await Perf.measure("recall.cardBackfill") {
                    await RecallCardBackfill.pass(
                        Array(entries), library: recall, routing: routing, lookup: GitHubRepoVisibility(),
                        limit: min(RecallCardBackfill.perPass, left)
                    ) { inputs in
                        try await summarizer.structured(
                            inputs: inputs, instructions: instructions, caller: "recall.backfill"
                        ).answer
                    }
                }
                left -= outcome.asked
                if outcome.stopped || (outcome.asked == 0 && outcome.remembered == 0) { return }
            }
        }
    }
}
