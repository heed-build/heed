import Foundation
import HeedCore

/// The recall index (HeedCore/Recall): at launch what heed already keeps goes in once, with each row's origin seeded
/// from its repos' visibility; afterwards new ledger versions follow. `heed memory search` reads it.
extension AppModel {
    var recallRouting: RecallRouting { RecallRouting(context: mindmap.context) }

    func startRecall(log: EventLog?) {
        guard !isFixture, let log else { return }
        Task { [weak self] in
            guard let self else { return }
            // After the Mindmap has learnt who you are: your own repos are placed with your personal work.
            try? await Task.sleep(for: .seconds(20))
            let routing = recallRouting
            let domain = currentDomain
            let issues = github.issues
            let details = Array(pullDetails.values)
            let (documents, timelineEnd): ([RecallDocument], Date) = await Task.detached(priority: .utility) {
                var documents = await ((try? log.ledgerVersions(since: .distantPast)) ?? []).map(RecallDocuments.of)
                let events = await (try? log.events(kinds: Timeline.kinds, limit: 20000)) ?? []
                documents += Timeline.items(from: events, domain: domain).map(RecallDocuments.of)
                documents += issues.map(RecallDocuments.of) + details.map(RecallDocuments.of)
                return (documents, events.map(\.at).max() ?? Date())
            }.value
            do {
                let count = try await recall.backfill(
                    documents, route: { routing.instance(of: $0) }, lookup: GitHubRepoVisibility()
                )
                if let count { NSLog("heed: indexed \(count) facts for recall") }
                recallWatermark = documents.filter { $0.kind == .ledgerVersion }.map(\.at).max() ?? .distantPast
            } catch {
                NSLog("heed: recall backfill failed: \(error)")
            }
            // Live from here: the timeline and the GitHub sync follow, and old entries get their cards.
            recallReady = true
            noticeRecallFeed()
            startRecallTimeline(log: log, since: timelineEnd)
            startRecallCardBackfill()
        }
    }

    /// New ledger versions go into the index as they are written.
    func recallIngest(versions: [LedgerVersion]) {
        guard !isFixture else { return }
        let fresh = versions.filter { $0.writtenAt > recallWatermark }
        guard !fresh.isEmpty else { return }
        recallWatermark = fresh.map(\.writtenAt).max() ?? recallWatermark
        let routing = recallRouting
        Task {
            do {
                try await recall.ingest(
                    fresh.map(RecallDocuments.of), route: { routing.instance(of: $0) }, lookup: GitHubRepoVisibility()
                )
            } catch {
                NSLog("heed: could not index a ledger version for recall: \(error)")
            }
        }
    }

    /// `heed memory search`: `instance` is the asking session's org, from its token. Its own org's index answers in
    /// full, then what its Mindmap holds; `--all-orgs` adds only the other orgs' public-origin rows.
    func recallSearch(words: [String], as instance: String) async -> String {
        let query = RecallQuery.parse(words)
        guard !query.text.isEmpty else { return MemoryCommandLine.usage }
        var lines: [String] = []
        do {
            let hits = try await recall.search(
                query.text, as: instance, everywhere: query.everywhere, limit: MemoryQuery.maxResults
            )
            lines += RecallQuery.lines(hits, caller: instance)
        } catch {
            NSLog("heed: recall search failed: \(error)")
        }
        if !query.everywhere { lines += MemoryQuery.searchLines(query.text, in: mindmap.tree(instance)) }
        guard !lines.isEmpty else { return "nothing in this Mindmap mentions \(query.text)" }
        return lines.prefix(MemoryQuery.maxResults).joined(separator: "\n")
    }
}
