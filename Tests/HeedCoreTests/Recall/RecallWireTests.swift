import Foundation
@testable import HeedCore
import Synchronization
import Testing

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let repo = "acme/docs-toolkit"
private let quote = "we keep the cache on disk, not in memory"
private let routing = RecallRouting()

/// Answers every repo with one visibility and counts the asks.
private final class FixedLookup: RepoVisibilityLookup {
    let answer: RepoVisibilityAnswer
    let asked = Mutex(0)
    init(_ answer: RepoVisibilityAnswer) { self.answer = answer }
    func visibility(of _: String) async -> RepoVisibilityAnswer {
        asked.withLock { $0 += 1 }
        return answer
    }
}

/// Stands in for the model: answers with `reply`, keeps what it was asked.
private final class StubModel: Sendable {
    let reply: String
    let requests = Mutex<[LLMRequest]>([])
    init(_ reply: String) { self.reply = reply }
    var summarizer: Summarizer {
        Summarizer { request in
            self.requests.withLock { $0.append(request) }
            return LLMResponse(text: self.reply, agent: "claude", model: "model-h")
        }
    }
}

private func entry(
    _ id: String = "s1", what: String? = "Keep the cache on disk", affects: [String] = ["Cache"],
    followUps: [String] = [], files: [String] = [], outcome: String = "active"
) -> LedgerEntry {
    var entry = LedgerEntry(
        id: id, title: "Cache", repos: [repo], startedAt: t0, outcome: outcome, files: files, what: what,
        affects: affects, followUps: followUps
    )
    entry.summarizedAt = t0
    return entry
}

private func answer(_ quote: String = quote, components: [String] = ["Cache"]) -> SummaryAnswer {
    SummaryAnswer(
        what: "Cache", why: "", how: "", affects: ["Cache"],
        cards: [DecisionDraft(
            text: "Keep the cache on disk",
            why: "warm restarts",
            quote: quote,
            components: components
        )]
    )
}

@Suite(.scratch)
struct RecallWireTests {
    // MARK: The summary call

    private static let reply = """
    {"what": "Cache on disk", "why": "warm restarts", "how": "a file", "affects": ["Cache"], "decisions": [],
     "follow_ups": [], "decision_cards": [{"text": "Keep the cache on disk", "why": "warm restarts", "rejected": null,
     "quote": "we keep the cache on disk, not in memory", "valid_from": null, "valid_until": null,
     "supersedes": null, "components": ["Cache"]}]}
    """

    @Test func oneCallReturnsTheEntryAndItsCardsWithKnownDecisionsInTheInput() async throws {
        let model = StubModel(Self.reply)
        let known = RecallCard(
            id: "card-aaa", text: "Use a ring buffer", why: "", quote: "q", validFrom: t0, components: ["Cache"],
            tier: .you, confidence: .settled, origin: .private, org: "acme", sources: 1, supportedByOthers: 0
        )
        let inputs = SummaryInputs(
            title: "Cache", timeline: ["you: we keep the cache on disk, not in memory"], lastMessage: "done"
        )
        let written = await Ledger.written(
            entry(what: nil), inputs: inputs, include: [.summary, .decisions, .followUps], trigger: .prOpened,
            summarizer: model.summarizer, instructions: "", context: Ledger.Context(decisions: [known]), now: t0
        )
        #expect(model.requests.withLock { $0.count } == 1)
        let prompt = try #require(model.requests.withLock { $0.first }).call.prompt
        #expect(prompt.contains("Known decisions") && prompt.contains("card-aaa: Use a ring buffer"))
        #expect(written.drafts.count == 1)
        // The evidence is the record, never the decisions the call was given.
        #expect(written.evidence.tier(ofQuote: quote) == .agent)
        #expect(written.evidence.tier(ofQuote: "Use a ring buffer") == nil)
        #expect(Ledger.Written(entry: entry()).drafts.isEmpty)
    }

    @Test func aFailedCallLeavesNoDrafts() async {
        let failing = Summarizer { _ in throw LLMError.failed(reasons: ["daily cap"]) }
        let written = await Ledger.written(
            entry(), inputs: SummaryInputs(title: "t"), include: [.summary], trigger: .onDemand,
            summarizer: failing, instructions: "", now: t0
        )
        #expect(written.entry.failure != nil && written.drafts.isEmpty)
    }

    @Test func rememberedDraftsBecomeCardsOnlyWhenTheirQuoteIsInTheRecord() async throws {
        let library = RecallLibrary(directory: nil)
        let lookup = FixedLookup(.found(.public))
        let record = RecallEvidence([.init("Claude: " + quote + ".", .agent)])
        let good = SummaryMemory(entry: entry(), at: t0, drafts: answer().cards, evidence: record)
        let result = try await library.remember(good, routing: routing, lookup: lookup)
        #expect(result.created.count == 1)
        let bad = SummaryMemory(
            entry: entry("s2"),
            at: t0,
            drafts: answer("never said anywhere").cards,
            evidence: record
        )
        #expect(try await library.remember(bad, routing: routing, lookup: lookup).created.isEmpty)
        // The repo's visibility was asked once and the card took it.
        #expect(lookup.asked.withLock { $0 } == 1)
        let index = try await library.index(for: "acme")
        #expect(try await index.cards(as: "acme").first?.origin == .public)
        #expect(try await index.cards(as: "globex").count == 1)
    }

    @Test func anUnresolvedRepoLeavesTheCardPrivate() async throws {
        let library = RecallLibrary(directory: nil)
        let record = RecallEvidence([.init(quote, .agent)])
        try await library.remember(
            SummaryMemory(entry: entry(), at: t0, drafts: answer().cards, evidence: record), routing: routing,
            lookup: FixedLookup(.unresolved)
        )
        let index = try await library.index(for: "acme")
        #expect(try await index.cards(as: "acme").first?.origin == .private)
        #expect(try await index.cards(as: "globex").isEmpty)
    }

    @Test func knownDecisionsAreTheCurrentCardsOfTheComponentsTouched() async throws {
        let library = RecallLibrary(directory: nil)
        let record = RecallEvidence([.init(quote, .agent)])
        try await library.remember(
            SummaryMemory(entry: entry(), at: t0, drafts: answer().cards, evidence: record), routing: routing,
            lookup: nil
        )
        let hit = await library.knownDecisions(components: ["cache"], repos: [repo], routing: routing)
        #expect(hit.map(\.text) == ["Keep the cache on disk"])
        #expect(await library.knownDecisions(components: ["Billing"], repos: [repo], routing: routing).isEmpty)
        #expect(await library.knownDecisions(components: [], repos: [repo], routing: routing).isEmpty)
    }

    @Test func aNeverSeenQuoteInTheKnownDecisionsSectionCannotVouchForItself() {
        var inputs = SummaryInputs(title: "t")
        inputs.sections = [.init(name: "Known decisions", body: .owner("card-1: Use a ring buffer in the cache"))]
        #expect(RecallEvidence(inputs: inputs).tier(ofQuote: "Use a ring buffer in the cache") == nil)
        inputs.sections = [.init(name: "Why it was started", body: .owner("Use a ring buffer in the cache"))]
        #expect(RecallEvidence(inputs: inputs).tier(ofQuote: "Use a ring buffer in the cache") == .you)
    }

    // MARK: The GitHub sync

    private func pull(
        _ number: Int, title: String = "Cache", body: String = "disk", merged: Bool = false,
        open: [(String, String)] = [], threads: Bool = true
    ) -> RecallFeed.PullFact {
        let ref = "\(repo)#\(number)"
        return RecallFeed.PullFact(
            ref: ref, repo: repo,
            document: RecallDocument(
                id: "pull:\(ref)", kind: .pull, repos: [repo], title: title, body: body, at: t0, external: true
            ),
            merged: merged, mergedAt: t0, open: open.map { OpenThread(id: $0.0, pull: ref, text: $0.1, at: t0) },
            hasThreads: threads
        )
    }

    private func state(_ pulls: [RecallFeed.PullFact], sessions: [RecallFeed.SessionFact] = []) -> RecallFeed.State {
        RecallFeed.State(pulls: Dictionary(pulls.map { ($0.ref, $0) }) { first, _ in first }, sessions: sessions)
    }

    @Test func nothingMovedMeansNothingIsSent() {
        let same = state([pull(1, open: [("t1", "rename it")])])
        #expect(RecallFeed.batch(from: same, to: same).isEmpty)
    }

    @Test func newOrRewordedTextIsSentOnce() {
        let first = RecallFeed.batch(from: .init(), to: state([pull(1)]))
        #expect(first.documents.map(\.id) == ["pull:\(repo)#1"])
        let reworded = RecallFeed.batch(from: state([pull(1)]), to: state([pull(1, body: "disk, then memory")]))
        #expect(reworded.documents.count == 1)
        let issue = RecallDocument(id: "issue:\(repo)#9", kind: .issue, repos: [repo], title: "Slow", at: t0)
        let batch = RecallFeed.batch(from: .init(), to: RecallFeed.State(issues: [issue.id: issue]))
        #expect(batch.documents == [issue])
        #expect(RecallFeed.batch(
            from: RecallFeed.State(issues: [issue.id: issue]),
            to: RecallFeed.State(issues: [issue.id: issue])
        ).isEmpty)
    }

    @Test func aMergeSendsMergedPullsWithTheirSessionsFiles() {
        let session = RecallFeed.SessionFact(
            id: "s1", repos: [repo], pulls: ["\(repo)#1"], files: ["Sources/Cache/Store.swift"]
        )
        let batch = RecallFeed.batch(
            from: state([pull(1)], sessions: [session]), to: state([pull(1, merged: true)], sessions: [session])
        )
        #expect(batch.merged.map(\.ref) == ["\(repo)#1"])
        #expect(batch.merged.first?.files == ["Sources/Cache/Store.swift"])
        #expect(batch.settled == [RecallFeed.Settled(session: "s1", repos: [repo])])
        // Already merged before: nothing again.
        let again = state([pull(1, merged: true)], sessions: [session])
        #expect(RecallFeed.batch(from: again, to: again).settled.isEmpty)
    }

    @Test func threadsAreSyncedWhenTheOpenSetMovesAndNotBefore() {
        let open = state([pull(1, open: [("t1", "rename it")])])
        let resolved = state([pull(1)])
        #expect(RecallFeed.batch(from: .init(), to: open).threads.first?.open.count == 1)
        let closing = RecallFeed.batch(from: open, to: resolved)
        #expect(closing.threads.count == 1 && closing.threads[0].open.isEmpty)
        // A PR the list has seen but whose threads were never read says nothing about them.
        #expect(RecallFeed.batch(from: .init(), to: state([pull(1, threads: false)])).threads.isEmpty)
        // The first time its threads are read, an empty set still closes what the store thought open.
        #expect(RecallFeed.batch(from: state([pull(1, threads: false)]), to: state([pull(1)])).threads.count == 1)
    }

    @Test func applyingABatchSettlesCardsAndClosesLooseEndsInTheRightOrg() async throws {
        let library = RecallLibrary(directory: nil)
        let record = RecallEvidence([.init(quote, .agent)])
        var memory = SummaryMemory(entry: entry(), at: t0, drafts: answer().cards, evidence: record)
        memory.threads = [OpenThread(id: "t1", pull: "\(repo)#1", text: "rename the cache dir please", at: t0)]
        try await library.remember(memory, routing: routing, lookup: nil)
        let index = try await library.index(for: "acme")
        #expect(try await index.cards(as: "acme").first?.confidence == .once)
        #expect(try await index.looseEnds(state: .open, as: "acme").count == 1)
        let session = RecallFeed.SessionFact(
            id: "s1",
            repos: [repo],
            pulls: ["\(repo)#1"],
            files: ["Sources/Cache/A.swift"]
        )
        let batch = RecallFeed.batch(
            from: state([pull(1, open: [("t1", "rename the cache dir please")])], sessions: [session]),
            to: state([pull(1, merged: true)], sessions: [session])
        )
        try await library.apply(batch, routing: routing, lookup: nil)
        #expect(try await index.cards(as: "acme").first?.confidence == .settled)
        #expect(try await index.looseEnds(state: .open, as: "acme").isEmpty)
        #expect(try await index.looseEnds(state: .tackled, as: "acme").count == 1)
    }

    // MARK: Live text

    @Test func aTimelineLineIsSearchableAfterItIsIngested() async throws {
        let library = RecallLibrary(directory: nil)
        let line = RecallDocument(id: "timeline:1", kind: .timeline, repos: [repo], title: "opened Cache PR", at: t0)
        try await library.ingest([line], route: { routing.instance(of: $0) }, lookup: nil)
        #expect(try await library.search("cache", as: "acme", everywhere: false).map(\.id) == ["timeline:1"])
    }

    // MARK: Old entries

    @Test func theBackfillAsksAtMostItsLimitMarksWhatItDidAndSkipsWhatIsDone() async throws {
        let library = RecallLibrary(directory: nil)
        let entries = (1 ... 5).map { entry("e\($0)", what: "Cache work \($0)") } + [entry(
            "empty",
            what: nil,
            affects: []
        )]
        let asked = Mutex(0)
        let outcome = await RecallCardBackfill.pass(
            entries, library: library, routing: routing, lookup: nil, limit: 2
        ) { inputs in
            asked.withLock { $0 += 1 }
            #expect(inputs.timeline.isEmpty == false)
            return answer("Cache work 1")
        }
        #expect(outcome.asked == 2 && asked.withLock { $0 } == 2 && !outcome.stopped)
        // A second pass takes up where the first left off and never repeats an entry.
        let next = await RecallCardBackfill.pass(
            entries, library: library, routing: routing, lookup: nil, limit: 10
        ) { _ in answer("Cache work 3") }
        #expect(next.asked == 3 && next.skipped == 1)
        let again = await RecallCardBackfill.pass(entries, library: library, routing: routing, lookup: nil) { _ in
            Issue.record("asked again")
            return answer()
        }
        #expect(again.asked == 0)
    }

    @Test func aRefusedAskStopsThePassAndMarksNothingForThatEntry() async throws {
        let library = RecallLibrary(directory: nil)
        let outcome = await RecallCardBackfill.pass(
            [entry("e1"), entry("e2")], library: library, routing: routing, lookup: nil
        ) { _ in throw LLMError.failed(reasons: ["daily cap"]) }
        #expect(outcome.stopped && outcome.asked == 1)
        #expect(await !library.isCarded("e1", repos: [repo], routing: routing))
    }

    @Test func backfilledCardsTakeAgentTrustAndAnUnresolvedRepoStaysPrivate() async throws {
        let library = RecallLibrary(directory: nil)
        let old = entry("old", what: "Keep the cache on disk, not in memory", outcome: "merged")
        let outcome = await RecallCardBackfill.pass(
            [old], library: library, routing: routing, lookup: FixedLookup(.unresolved)
        ) { _ in answer("Keep the cache on disk, not in memory") }
        #expect(outcome.remembered == 1)
        let index = try await library.index(for: "acme")
        let card = try #require(try await index.cards(as: "acme").first)
        #expect(card.tier == .agent && card.confidence == .settled && card.origin == .private)
        // A quote the entry never held makes no card.
        let other = await RecallCardBackfill.pass(
            [entry("other", what: "Something else")], library: library, routing: routing, lookup: nil
        ) { _ in answer("words that are nowhere in it") }
        #expect(other.remembered == 1)
        #expect(try await index.cards(as: "acme").count == 1)
    }
}
