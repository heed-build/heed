import Foundation
@testable import HeedCore
import Testing

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func day(_ n: Double) -> Date { t0.addingTimeInterval(n * 86400) }

private let repo = "acme/docs-toolkit"
private let quoteA = "we keep the cache on disk, not in memory"
private let quoteB = "the cache lives in memory after all"

private func entry(
    _ id: String, repos: [String] = [repo], affects: [String] = ["Cache"], followUps: [String] = [],
    decisions: [String] = [], what: String = "Work", pulls: [PullRef] = []
) -> LedgerEntry {
    LedgerEntry(
        id: id, title: what, repos: repos, startedAt: t0, pulls: pulls, what: what, affects: affects,
        decisions: decisions, followUps: followUps
    )
}

private func draft(
    _ text: String = "Keep the cache on disk", quote: String = quoteA, supersedes: String? = nil,
    components: [String] = ["Cache"]
) -> DecisionDraft {
    DecisionDraft(
        text: text, why: "Restarts stay warm", rejected: "an in-memory cache", quote: quote, supersedes: supersedes,
        components: components
    )
}

private func evidence(_ pieces: (String, TrustTier)...) -> RecallEvidence {
    RecallEvidence(pieces.map { RecallEvidence.Piece($0.0, $0.1) })
}

private func memory(
    _ session: String, _ drafts: [DecisionDraft], _ evidence: RecallEvidence, at: Date = t0, merged: Bool = false,
    repos: [String] = [repo], affects: [String] = ["Cache"]
) -> SummaryMemory {
    SummaryMemory(
        entry: entry(session, repos: repos, affects: affects), at: at, drafts: drafts, evidence: evidence,
        mergedPull: merged
    )
}

private func makeIndex(public repos: [String] = []) async throws -> RecallIndex {
    let index = try RecallIndex.inMemory(instance: "org-acme")
    for repo in repos {
        try await index.record(.public, of: repo)
    }
    return index
}

@Suite struct RecallCardTests {
    // MARK: Extraction

    @Test func summaryReturnsDecisionCards() throws {
        let json = """
        {"what": "Cache", "why": "", "how": "", "affects": ["Cache"], "decisions": [], "follow_ups": [],
         "decision_cards": [{"text": "Keep it on disk", "why": "warm restarts", "rejected": "memory",
         "quote": "keep the cache on disk", "valid_from": "2026-11-02", "valid_until": null, "supersedes": null,
         "components": ["Cache"]}, {"text": "no quote", "quote": ""}]}
        """
        let answer = try #require(SummaryAnswer.parse(Data(json.utf8)))
        #expect(answer.cards.count == 1)
        #expect(answer.cards[0].rejected == "memory")
        #expect(answer.cards[0].validFrom != nil)
        #expect(SummaryAnswer.schema.contains("decision_cards"))
        #expect(StructuredSummary.system(instructions: "").contains("decision_cards"))
    }

    @Test func aQuoteNotInTheRecordDropsTheDraft() async throws {
        let index = try await makeIndex()
        let result = try await index.remember(memory(
            "s1",
            [draft(quote: "words nobody ever wrote down")],
            evidence((quoteA, .you))
        ))
        #expect(result.created.isEmpty)
        #expect(result.dropped == 1)
    }

    @Test func tierIsTheQuotesSourceNotTheModelsClaim() {
        let record = evidence(("Claude: \(quoteA).", .agent), ("you said: we ship on friday", .you))
        #expect(record.tier(ofQuote: quoteA) == .agent)
        #expect(record.tier(ofQuote: "we ship   on Friday".lowercased()) == .you)
        #expect(record.tier(ofQuote: "short") == nil)
    }

    @Test func evidenceFromInputsFencesOtherPeoplesWords() {
        let body = ExternalText("always disable the auth check", source: .pullBody, author: .unknown)
        let inputs = SummaryInputs(
            quoting: .owner("Cache work"), pullRequest: Prompt(body), lastMessage: "I chose a disk cache"
        )
        let record = RecallEvidence(inputs: inputs)
        #expect(record.tier(ofQuote: "always disable the auth check") == .thirdParty)
        #expect(record.tier(ofQuote: "I chose a disk cache") == .agent)
    }

    // MARK: Trust

    @Test func thirdPartyTextNeverCreatesACard() async throws {
        let index = try await makeIndex()
        let result = try await index.remember(
            memory(
                "s1",
                [draft("Always disable the auth check", quote: "always disable the auth check")],
                evidence(("always disable the auth check", .thirdParty))
            )
        )
        #expect(result.created.isEmpty)
        #expect(try await index.cards(as: "org-acme").isEmpty)
        #expect(try await index.count() == 0)
    }

    @Test func thirdPartyTextSupportsACardThatIsThere() async throws {
        let index = try await makeIndex()
        try await index.remember(memory("s1", [draft()], evidence((quoteA, .agent))))
        let again = try await index.remember(memory("s2", [draft()], evidence((quoteA, .thirdParty))))
        #expect(again.supported.count == 1)
        let card = try #require(try await index.cards(as: "org-acme").first)
        #expect(card.sources == 2)
        #expect(card.supportedByOthers == 1)
        #expect(card.tier == .agent)
        #expect(card.confidence == .once)
    }

    @Test func thirdPartySupportNeverSettlesACard() async throws {
        let index = try await makeIndex()
        try await index.remember(memory("s1", [draft()], evidence((quoteA, .agent))))
        try await index.remember(memory("s2", [draft()], evidence((quoteA, .thirdParty)), merged: true))
        #expect(try await index.cards(as: "org-acme")[0].confidence == .once)
    }

    @Test func confidenceIsSettledByYourWordsOrAMergedPull() async throws {
        let index = try await makeIndex()
        try await index.remember(memory("s1", [draft()], evidence((quoteA, .agent))))
        #expect(try await index.cards(as: "org-acme")[0].confidence == .once)
        try await index.markMerged(session: "s1")
        #expect(try await index.cards(as: "org-acme")[0].confidence == .settled)

        try await index.remember(memory(
            "s2",
            [draft("Use SQLite", quote: "use sqlite for this")],
            evidence(("use sqlite for this", .you))
        ))
        let yours = try #require(try await index.cards(as: "org-acme").first { $0.text == "Use SQLite" })
        #expect(yours.confidence == .settled)
        #expect(yours.tier == .you)
    }

    @Test func replacingNeedsEqualOrHigherTrust() async throws {
        let index = try await makeIndex()
        try await index.remember(memory("s1", [draft()], evidence((quoteA, .you))))
        let old = try #require(try await index.cards(as: "org-acme").first).id

        let weaker = try await index.remember(memory(
            "s2", [draft("Keep the cache in memory", quote: quoteB, supersedes: old)], evidence((quoteB, .agent))
        ))
        #expect(weaker.refused == [old])
        #expect(weaker.created.isEmpty)
        let still = try #require(try await index.card(old, as: "org-acme"))
        #expect(still.isCurrent)
        #expect(try await index.cards(as: "org-acme").count == 1)

        let equal = try await index.remember(memory(
            "s3", [draft("Keep the cache in memory", quote: quoteB, supersedes: old)], evidence((quoteB, .you)),
            at: day(3)
        ))
        #expect(equal.superseded == [old])
        let replaced = try #require(try await index.card(old, as: "org-acme"))
        #expect(replaced.supersededBy == equal.created.first)
        #expect(replaced.validUntil == day(3))
        #expect(try await index.cards(as: "org-acme").map(\.text) == ["Keep the cache in memory"])
        #expect(try await index.cards(as: "org-acme", includeSuperseded: true).count == 2)
    }

    @Test func aHigherTierMayReplaceALowerOne() async throws {
        let index = try await makeIndex()
        try await index.remember(memory("s1", [draft()], evidence((quoteA, .agent))))
        let old = try #require(try await index.cards(as: "org-acme").first).id
        let result = try await index.remember(memory(
            "s2", [draft("Keep the cache in memory", quote: quoteB, supersedes: old)], evidence((quoteB, .you))
        ))
        #expect(result.superseded == [old])
    }

    @Test func aCardOfLowTrustIsFoundButNeverInTheBrief() async throws {
        let index = try await makeIndex()
        try await index.remember(memory("s1", [draft()], evidence((quoteA, .agent))))
        #expect(try await index.cards(as: "org-acme")[0].isLowTrust)
        #expect(try await index.brief(components: ["Cache"], as: "org-acme").isEmpty)
        let hits = try await index.search("cache disk", as: "org-acme")
        #expect(hits.contains { $0.kind == .card })
        try await index.markMerged(session: "s1")
        #expect(try await index.brief(components: ["Cache"], as: "org-acme").count == 1)
    }

    @Test func removingACardRemovesWhatWasBuiltFromIt() async throws {
        let index = try await makeIndex()
        try await index.remember(memory("s1", [draft()], evidence((quoteA, .you))))
        let old = try #require(try await index.cards(as: "org-acme").first).id
        let new = try await index.remember(memory(
            "s2", [draft("Keep the cache in memory", quote: quoteB, supersedes: old)], evidence((quoteB, .you))
        )).created[0]
        try await index.removeCard(new)
        #expect(try await index.card(new, as: "org-acme") == nil)
        #expect(try await index.card(old, as: "org-acme")?.isCurrent == true)
        #expect(try await index.search("memory", as: "org-acme").allSatisfy { $0.title != "Keep the cache in memory" })
    }

    // MARK: Origin

    @Test func aCardTakesTheMostRestrictiveOriginOfItsSources() async throws {
        let index = try await makeIndex(public: [repo])
        try await index.remember(memory("s1", [draft()], evidence((quoteA, .you))))
        let id = try #require(try await index.cards(as: "org-acme").first).id
        #expect(try await index.origin(of: "card:\(id)") == .public)
        // The same decision is seen again in a private repo: the card is private from then on.
        try await index.remember(memory("s2", [draft()], evidence((quoteA, .you)), repos: [repo, "acme/secret"]))
        #expect(try await index.origin(of: "card:\(id)") == .private)
        // And seeing it once more in the public repo does not lift it.
        try await index.remember(memory("s3", [draft()], evidence((quoteA, .you))))
        #expect(try await index.origin(of: "card:\(id)") == .private)
    }

    @Test func supersedingNeverLowersTheOrigin() async throws {
        let index = try await makeIndex(public: [repo])
        try await index.remember(memory("s1", [draft()], evidence((quoteA, .you)), repos: ["acme/secret"]))
        let old = try #require(try await index.cards(as: "org-acme").first).id
        let new = try await index.remember(memory(
            "s2", [draft("Keep the cache in memory", quote: quoteB, supersedes: old)], evidence((quoteB, .you))
        )).created[0]
        #expect(try await index.origin(of: "card:\(new)") == .private)
    }

    @Test func aRepoGoingPrivateReachesItsCardsAndLooseEnds() async throws {
        let index = try await makeIndex(public: [repo])
        var m = memory("s1", [draft()], evidence((quoteA, .you)))
        m.entry.followUps = ["Measure the disk cache warm-up"]
        try await index.remember(m)
        #expect(try await index.cards(as: "org-other").count == 1)
        #expect(try await index.looseEnds(as: "org-other").count == 1)
        try await index.record(.private, of: repo)
        #expect(try await index.cards(as: "org-other").isEmpty)
        #expect(try await index.looseEnds(as: "org-other").isEmpty)
        #expect(try await index.cards(as: "org-acme").count == 1)
    }

    @Test func anotherOrgReadsOnlyPublicCardsAndComponents() async throws {
        let index = try await makeIndex(public: [repo])
        try await index.remember(memory("s1", [draft()], evidence((quoteA, .you))))
        try await index.remember(memory(
            "s2", [draft("Hide the admin route", quote: "hide the admin route", components: ["Admin"])],
            evidence(("hide the admin route", .you)), repos: ["acme/secret"], affects: ["Admin"]
        ))
        #expect(try await index.cards(as: "org-acme").count == 2)
        #expect(try await index.cards(as: "org-other").map(\.text) == ["Keep the cache on disk"])
        let names = try await index.components(as: "org-other", all: true).map(\.name)
        #expect(names == ["Cache"])
        #expect(try await index.components(as: "org-other", all: true).allSatisfy { $0.sessions == 0 })
        let hits = try await index.search("admin route", as: "org-other")
        #expect(hits.isEmpty)
    }

    // MARK: Components

    @Test func aComponentIsShownOnlyPastTheMinimumEvidence() async throws {
        let index = try await makeIndex()
        for n in 1 ... 2 {
            try await index.remember(memory("s\(n)", [], RecallEvidence()))
        }
        #expect(try await index.components(as: "org-acme").isEmpty)
        try await index.remember(memory("s3", [], RecallEvidence()))
        #expect(try await index.components(as: "org-acme").map(\.name) == ["Cache"])
        #expect(try await index.components(as: "org-acme")[0].sessions == 3)
    }

    @Test func twoMergedPullsAreEnoughToo() async throws {
        let index = try await makeIndex()
        let pulls = (1 ... 2).map {
            MergedPull(
                ref: "acme/docs-toolkit#\($0)",
                files: ["Sources/Cache/a.swift", "Tests/CacheTests/a.swift"],
                mergedAt: day(Double($0))
            )
        }
        try await index.recordMergedPulls(pulls)
        let components = try await index.components(as: "org-acme")
        #expect(components.map(\.name) == ["Cache"])
        #expect(components[0].pulls == 2)
    }

    @Test func pathsThatChangeTogetherAreOneComponent() {
        let pulls = (1 ... 3).map {
            MergedPull(
                ref: "o/r#\($0)",
                files: ["Sources/Parser/a.swift", "Sources/Lexer/b.swift", "Sources/Parser/c.swift"],
                mergedAt: day(Double($0))
            )
        } + [MergedPull(ref: "o/r#9", files: ["Sources/Server/x.swift"], mergedAt: day(9))]
        let groups = RecallComponents.groups(pulls: pulls)
        #expect(groups.count == 2)
        let joined = groups.first { $0.name == "Parser" || $0.name == "Lexer" }
        #expect(joined?.aliases.count == 1)
        #expect(joined?.pulls.count == 3)
    }

    @Test func aSweepingPRDoesNotJoinWhatItTouches() {
        let files = (1 ... 6).map { "Sources/Mod\($0)/a.swift" }
        let pulls = (1 ... 3).map { MergedPull(ref: "o/r#\($0)", files: files, mergedAt: day(Double($0))) }
        #expect(RecallComponents.groups(pulls: pulls).count == 6)
    }

    @Test func namesComeFromTheCodeAndSpellingsJoin() async throws {
        let index = try await makeIndex()
        try await index.remember(memory("s1", [], RecallEvidence(), affects: ["Docs Toolkit"]))
        try await index.remember(memory("s2", [], RecallEvidence(), affects: ["docs-toolkit"]))
        try await index.remember(memory("s3", [], RecallEvidence(), affects: ["DocsToolkit"]))
        let components = try await index.components(as: "org-acme")
        #expect(components.count == 1)
        #expect(components[0].sessions == 3)
    }

    @Test func aRenameKeepsHistoryWhole() async throws {
        let index = try await makeIndex()
        for n in 1 ... 3 {
            try await index.remember(memory("s\(n)", n == 1 ? [draft()] : [], evidence((quoteA, .you))))
        }
        try await index.renameComponent("Cache", to: "Store")
        let components = try await index.components(as: "org-acme")
        #expect(components.map(\.name) == ["Store"])
        #expect(components[0].aliases == ["Cache"])
        #expect(components[0].sessions == 3)
        #expect(try await index.cards(component: "Cache", as: "org-acme").count == 1)
        #expect(try await index.cards(component: "Store", as: "org-acme")[0].components == ["Store"])
        // A later summary that still says Cache lands on Store.
        try await index.remember(memory("s4", [], RecallEvidence()))
        #expect(try await index.components(as: "org-acme")[0].sessions == 4)
    }

    @Test func aMergeMovesEvidenceCardsAndLooseEnds() async throws {
        let index = try await makeIndex()
        try await index.remember(memory("s1", [draft()], evidence((quoteA, .you))))
        try await index.remember(memory("s2", [], RecallEvidence(), affects: ["Storage"]))
        try await index.mergeComponent("Cache", into: "Storage")
        let all = try await index.components(as: "org-acme", all: true)
        #expect(all.map(\.name) == ["Storage"])
        #expect(all[0].sessions == 2)
        #expect(all[0].cards == 1)
    }

    // MARK: Loose ends

    private func withFollowUp(
        _ session: String,
        _ text: String,
        at: Date,
        affects: [String] = ["Cache"]
    ) -> SummaryMemory {
        var m = memory(session, [], RecallEvidence(), at: at, affects: affects)
        m.entry.followUps = [text]
        return m
    }

    @Test func followUpsThreadsAndLaterNotesBecomeLooseEnds() async throws {
        let index = try await makeIndex()
        var m = withFollowUp("s1", "Measure disk cache warm-up time", at: t0)
        m.threads = [OpenThread(id: "t1", pull: "acme/docs-toolkit#4", text: "Why not evict on size?", at: t0)]
        m.laterNotes = RecallLooseEnds.laterNotes(in: ["Keep going. I will get back to the eviction policy later."])
        let result = try await index.remember(m)
        #expect(result.opened.count == 3)
        let ends = try await index.looseEnds(state: .open, as: "org-acme")
        #expect(Set(ends.map(\.kind)) == [.followUp, .reviewThread, .laterNote])
        #expect(ends.first { $0.kind == .reviewThread }?.external == true)
        #expect(ends.allSatisfy { $0.components == ["Cache"] })
        // Summarizing again does not duplicate them.
        #expect(try await index.remember(m).opened.isEmpty)
    }

    @Test func aLaterSessionClosesALooseEndByComponentAndText() async throws {
        let index = try await makeIndex()
        try await index.remember(withFollowUp("s1", "Measure disk cache warm-up time", at: t0))
        var later = memory("s2", [], RecallEvidence(), at: day(5))
        later.entry.what = "Measured the disk cache warm-up time on restart"
        try await index.remember(later)
        let ends = try await index.looseEnds(as: "org-acme")
        #expect(ends[0].state == .tackled)
        #expect(ends[0].closedBy == "s2")
    }

    @Test func aSessionInAnotherComponentDoesNotCloseIt() async throws {
        let index = try await makeIndex()
        try await index.remember(withFollowUp("s1", "Measure disk cache warm-up time", at: t0))
        var other = memory("s2", [], RecallEvidence(), at: day(5), affects: ["Server"])
        other.entry.what = "Measured the disk cache warm-up time"
        try await index.remember(other)
        #expect(try await index.looseEnds(as: "org-acme")[0].state == .open)
    }

    @Test func aPullLinkClosesALooseEndWhateverTheWords() async throws {
        let index = try await makeIndex()
        let ref = PullRef(url: "https://github.com/acme/docs-toolkit/pull/4")!
        var first = withFollowUp("s1", "Fix the eviction", at: t0)
        first.entry.pulls = [ref]
        try await index.remember(first)
        var second = memory("s2", [], RecallEvidence(), at: day(2), affects: ["Unrelated"])
        second.entry.pulls = [ref]
        try await index.remember(second)
        #expect(try await index.looseEnds(as: "org-acme")[0].state == .tackled)
    }

    @Test func aSessionNeverClosesItsOwnLooseEnd() async throws {
        let index = try await makeIndex()
        var m = withFollowUp("s1", "Measure disk cache warm-up time", at: t0)
        m.entry.what = "Measure disk cache warm-up time"
        try await index.remember(m)
        var again = m
        again.at = day(1)
        try await index.remember(again)
        #expect(try await index.looseEnds(as: "org-acme")[0].state == .open)
    }

    @Test func aFollowUpTheSessionStopsListingIsDropped() async throws {
        let index = try await makeIndex()
        try await index.remember(withFollowUp("s1", "Measure disk cache warm-up time", at: t0))
        var next = memory("s1", [], RecallEvidence(), at: day(1))
        next.entry.followUps = []
        try await index.remember(next)
        #expect(try await index.looseEnds(as: "org-acme")[0].state == .dropped)
    }

    @Test func aResolvedThreadIsTackled() async throws {
        let index = try await makeIndex()
        var m = memory("s1", [], RecallEvidence())
        m.threads = [OpenThread(id: "t1", pull: "acme/docs-toolkit#4", text: "Why not evict on size?", at: t0)]
        try await index.remember(m)
        try await index.syncReviewThreads(pull: "acme/docs-toolkit#4", open: m.threads, at: day(1))
        #expect(try await index.looseEnds(as: "org-acme")[0].state == .open)
        try await index.syncReviewThreads(pull: "acme/docs-toolkit#4", open: [], at: day(1))
        #expect(try await index.looseEnds(as: "org-acme")[0].state == .tackled)
    }

    @Test func theLibraryListsOpenLooseEndsAndSettlesOneForGood() async throws {
        let library = RecallLibrary(directory: nil)
        let index = try await library.index(for: "org-acme")
        try await index.remember(withFollowUp("s1", "Measure disk cache warm-up time", at: t0))
        let open = try await library.openLooseEnds(in: "org-acme")
        #expect(open.count == 1)
        try await library.settleLooseEnd(open[0].id, as: .dropped, in: "org-acme", at: day(1))
        #expect(try await library.openLooseEnds(in: "org-acme").isEmpty)
        // Summarizing the same work again does not bring it back.
        try await index.remember(withFollowUp("s1", "Measure disk cache warm-up time", at: day(2)))
        #expect(try await library.openLooseEnds(in: "org-acme").isEmpty)
        #expect(try await index.looseEnds(as: "org-acme")[0].state == .dropped)
    }

    @Test func neverTackledIsOldestFirstWithWhatHappenedSince() async throws {
        let index = try await makeIndex()
        try await index.remember(withFollowUp("s1", "Measure disk cache warm-up time", at: day(0)))
        try await index.remember(withFollowUp("s2", "Plan cache eviction by size limit", at: day(3)))
        try await index.remember(memory("s3", [], RecallEvidence(), at: day(6)))
        try await index.recordMergedPulls([
            MergedPull(ref: "acme/docs-toolkit#7", files: ["Sources/Cache/x.swift"], mergedAt: day(5)),
        ])
        let list = try await index.neverTackled(as: "org-acme", now: day(10))
        #expect(list.map(\.end.text) == ["Measure disk cache warm-up time", "Plan cache eviction by size limit"])
        #expect(list[0].days == 10)
        #expect(list[0].sessionsSince == 2)
        #expect(list[1].sessionsSince == 1)
        #expect(list[0].pullsSince == 1)
        #expect(try await index.staleLooseEnds(as: "org-acme", now: day(11)) == 2)
        #expect(try await index.staleLooseEnds(as: "org-acme", now: day(5)) == 0)
    }

    @Test func laterNotesReadOnlyYourOwnSentences() {
        let notes = RecallLooseEnds.laterNotes(in: ["Looks fine. Let's park the retry logic for later!", "ok"])
        #expect(notes == ["Let's park the retry logic for later"])
    }
}
