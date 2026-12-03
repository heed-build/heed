import Foundation
@testable import HeedCore
import Synchronization
import Testing

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func doc(
    _ id: String, _ title: String, _ body: String = "", repos: [String], kind: RecallDocument.Kind = .ledgerVersion,
    external: Bool = false
) -> RecallDocument {
    RecallDocument(
        id: id,
        kind: kind,
        session: "s-" + id,
        repos: repos,
        title: title,
        body: body,
        at: t0,
        external: external
    )
}

/// Answers from a table, and counts what it was asked.
private final class StubLookup: RepoVisibilityLookup {
    let answers: Mutex<[String: RepoVisibilityAnswer]>
    let asked = Mutex<[String]>([])

    init(_ answers: [String: RepoVisibilityAnswer]) { self.answers = Mutex(answers) }

    func visibility(of slug: String) async -> RepoVisibilityAnswer {
        asked.withLock { $0.append(slug) }
        return answers.withLock { $0[slug] ?? .unresolved }
    }
}

@Suite(.scratch)
struct RecallIndexTests {
    // MARK: The rules for an origin

    @Test func originIsPublicOnlyWhenEveryRepoIsKnownPublic() {
        let known: [String: RepoVisibility] = ["acme/docs-toolkit": .public, "acme/internal-tools": .private]
        #expect(RecallOrigin.of(repos: ["acme/docs-toolkit"], visibility: known) == .public)
        #expect(RecallOrigin.of(repos: ["ACME/Docs-Toolkit"], visibility: known) == .public)
        #expect(RecallOrigin.of(repos: ["acme/docs-toolkit", "acme/internal-tools"], visibility: known) == .private)
        #expect(RecallOrigin.of(repos: ["acme/docs-toolkit", "acme/unseen"], visibility: known) == .private)
        #expect(RecallOrigin.of(repos: ["acme/unseen"], visibility: known) == .private)
        #expect(RecallOrigin.of(repos: [], visibility: known) == .private)
    }

    @Test func visibilityTextReadsAsGitHubSpellsIt() {
        #expect(RepoVisibility.parse("PUBLIC\n") == .public)
        #expect(RepoVisibility.parse("PRIVATE") == .private)
        #expect(RepoVisibility.parse("INTERNAL") == .private)
        #expect(RepoVisibility.parse("") == nil)
        #expect(RepoVisibility.parse("secret") == nil)
    }

    @Test func aRowStartsPrivateWhenNothingIsKnown() async throws {
        let index = try RecallIndex.inMemory(instance: "acme")
        try await index.index([doc("a", "Cache the toc", repos: ["acme/docs-toolkit"])])
        #expect(try await index.origin(of: "a") == .private)
        #expect(try await index.count(origin: .public) == 0)
    }

    @Test func aRowIsPublicWhenItsRepoIsRecordedPublic() async throws {
        let index = try RecallIndex.inMemory(instance: "acme")
        try await index.record(.public, of: "acme/docs-toolkit")
        try await index.index([
            doc("a", "Cache the toc", repos: ["acme/docs-toolkit"]),
            doc("b", "Chat about caching", repos: []),
        ])
        #expect(try await index.origin(of: "a") == .public)
        #expect(try await index.origin(of: "b") == .private)
    }

    @Test func goingPrivateAppliesAtOnceAndGoingPublicDoesNotUpgrade() async throws {
        let index = try RecallIndex.inMemory(instance: "acme")
        try await index.record(.public, of: "acme/docs-toolkit")
        try await index.index([doc("old", "Cache the toc", repos: ["acme/docs-toolkit"])])
        #expect(try await index.origin(of: "old") == .public)

        let turned = try await index.record(.private, of: "acme/docs-toolkit")
        #expect(turned == 1)
        #expect(try await index.origin(of: "old") == .private)

        // Public again: the row written while it was private stays private; a new one is public.
        try await index.record(.public, of: "acme/docs-toolkit")
        #expect(try await index.origin(of: "old") == .private)
        try await index.index([doc("new", "Cache the toc again", repos: ["acme/docs-toolkit"])])
        #expect(try await index.origin(of: "new") == .public)

        // Writing the old row again does not upgrade it either.
        try await index.index([doc("old", "Cache the toc, rewritten", repos: ["acme/docs-toolkit"])])
        #expect(try await index.origin(of: "old") == .private)
    }

    @Test func aRowAboutTwoReposTakesTheMostRestrictive() async throws {
        let index = try RecallIndex.inMemory(instance: "acme")
        try await index.record(.public, of: "acme/docs-toolkit")
        try await index.record(.public, of: "acme/site")
        try await index.index([doc("both", "Shared header", repos: ["acme/docs-toolkit", "acme/site"])])
        #expect(try await index.origin(of: "both") == .public)
        // One of the two goes private: the row follows.
        try await index.record(.private, of: "acme/site")
        #expect(try await index.origin(of: "both") == .private)
    }

    @Test func anUnresolvedLookupNeverTurnsAKnownAnswerIntoUnknown() async throws {
        let index = try RecallIndex.inMemory(instance: "acme")
        try await index.record(.public, of: "acme/docs-toolkit")
        try await index.markUnresolved("acme/docs-toolkit")
        #expect(try await index.visibility()["acme/docs-toolkit"] == .public)
        try await index.markUnresolved("acme/ghost")
        #expect(try await index.visibility()["acme/ghost"] == nil)
        #expect(try await index.visibilityRecord(of: "acme/ghost")?.visibility == nil)
    }

    // MARK: Search, the org and the boundary

    @Test func searchFindsEveryWordWithPrefixesAndStemsAndNothingForNoWords() async throws {
        let index = try RecallIndex.inMemory(instance: "acme")
        try await index.index([
            doc("a", "Cache the table of contents", "We decided to cache it per page", repos: ["acme/docs-toolkit"]),
            doc("b", "Rename the flag", "no relation", repos: ["acme/docs-toolkit"]),
        ])
        #expect(try await index.search("cache toc", as: "acme").isEmpty)
        #expect(try await index.search("cach content", as: "acme").map(\.id) == ["a"])
        #expect(try await index.search("caching", as: "acme").map(\.id) == ["a"])
        #expect(try await index.search("   ", as: "acme").isEmpty)
        #expect(try await index.search("\"unbalanced OR (", as: "acme").isEmpty)
        let hit = try #require(await index.search("page", as: "acme").first)
        #expect(hit.snippet.contains("page") && hit.org == "acme" && hit.kind == .ledgerVersion)
    }

    @Test func aRowReplacedLeavesNoStaleText() async throws {
        let index = try RecallIndex.inMemory(instance: "acme")
        try await index.index([doc("a", "Old words here", repos: ["acme/docs-toolkit"])])
        try await index.index([doc("a", "Fresh words here", repos: ["acme/docs-toolkit"])])
        #expect(try await index.search("old", as: "acme").isEmpty)
        #expect(try await index.search("fresh", as: "acme").count == 1)
        try await index.remove(ids: ["a"])
        #expect(try await index.search("fresh", as: "acme").isEmpty)
    }

    @Test func anIndexRefusesToServeAnotherOrgsFile() async throws {
        let folder = try Scratch.folder("recall-file")
        let path = folder.appendingPathComponent("org-acme.sqlite").path
        _ = try RecallIndex(instance: "acme", path: path)
        #expect(throws: SQLiteError.self) { try RecallIndex(instance: "globex", path: path) }
        _ = try RecallIndex(instance: "acme", path: path)
    }

    /// Two orgs, each with a private and a public fact about the same thing.
    private func library() async throws -> RecallLibrary {
        let library = RecallLibrary(directory: nil)
        let lookup = StubLookup([
            "acme/docs-toolkit": .found(.public), "acme/internal-tools": .found(.private),
            "globex/widgets": .found(.public), "globex/vault": .found(.private),
        ])
        let docs = [
            doc("acme-pub", "Pricing page copy", "public pricing notes", repos: ["acme/docs-toolkit"]),
            doc("acme-priv", "Pricing negotiation", "secret pricing floor", repos: ["acme/internal-tools"]),
            doc("acme-chat", "Pricing chat", "private pricing chat", repos: ["acme/unseen"]),
            doc("globex-pub", "Pricing widget", "open pricing widget", repos: ["globex/widgets"]),
            doc("globex-priv", "Pricing audit", "globex pricing secrets", repos: ["globex/vault"]),
        ]
        try await library.ingest(docs, route: { RecallRouting().instance(of: $0) }, lookup: lookup)
        return library
    }

    @Test func anOrgSeesAllOfItsOwnAndNothingOfAnotherOrgByDefault() async throws {
        let library = try await library()
        let own = try await library.search("pricing", as: "acme", everywhere: false)
        #expect(Set(own.map(\.id)) == ["acme-pub", "acme-priv", "acme-chat"])
        #expect(own.allSatisfy { $0.org == "acme" })
    }

    @Test func aCrossOrgQueryReturnsOnlyPublicOriginRowsOfTheOthers() async throws {
        let library = try await library()
        let all = try await library.search("pricing", as: "acme", everywhere: true)
        #expect(Set(all.map(\.id)) == ["acme-pub", "acme-priv", "acme-chat", "globex-pub"])
        let foreign = all.filter { $0.org != "acme" }
        #expect(foreign.map(\.id) == ["globex-pub"] && foreign.allSatisfy { $0.origin == .public })
        // No text of the private rows is anywhere in what came back.
        let text = all.flatMap { [$0.title, $0.snippet] }.joined(separator: " ")
        #expect(!text.contains("globex pricing secrets") && !text.contains("Pricing audit"))
    }

    @Test func theIndexItselfRefusesToHandOverAnotherOrgsPrivateRows() async throws {
        // The filter is the query's, not the library's: asking one org's index as another gets public rows only.
        let library = try await library()
        let globex = try await library.index(for: "globex")
        let seenByAcme = try await globex.search("pricing", as: "acme")
        #expect(seenByAcme.map(\.id) == ["globex-pub"])
        let seenByGlobex = try await globex.search("pricing", as: "globex")
        #expect(Set(seenByGlobex.map(\.id)) == ["globex-pub", "globex-priv"])
    }

    @Test func aRepoGoingPrivateHidesItsRowsFromOtherOrgsAtOnce() async throws {
        let library = try await library()
        #expect(try await library.search("widget", as: "acme", everywhere: true).map(\.id) == ["globex-pub"])
        try await library.index(for: "globex").record(.private, of: "globex/widgets")
        #expect(try await library.search("widget", as: "acme", everywhere: true).isEmpty)
        #expect(try await library.search("widget", as: "globex", everywhere: false).map(\.id) == ["globex-pub"])
    }

    @Test func personalWorkNeverReachesAnOrgUnlessPublic() async throws {
        let library = RecallLibrary(directory: nil)
        let lookup = StubLookup(["me/dotfiles": .found(.private), "me/site": .found(.public)])
        let routing = RecallRouting(context: .init(login: "me"))
        try await library.ingest(
            [
                doc("p1", "Dotfiles secret", repos: ["me/dotfiles"]),
                doc("p2", "Site secret post", repos: ["me/site"]),
            ],
            route: { routing.instance(of: $0) }, lookup: lookup
        )
        let seen = try await library.search("secret", as: "acme", everywhere: true)
        #expect(seen.map(\.id) == ["p2"])
        #expect(try await library.search("secret", as: MindmapInstance.personal, everywhere: false).count == 2)
    }

    @Test func searchesLoadFilesFromDirectoryAndSkipOnesThatDoNotOpen() async throws {
        let folder = try Scratch.folder("recall-dir")
        let first = RecallLibrary(directory: folder)
        let lookup = StubLookup(["globex/widgets": .found(.public), "acme/internal-tools": .found(.private)])
        try await first.ingest(
            [
                doc("g", "Open pricing", repos: ["globex/widgets"]),
                doc("a", "Closed pricing", repos: ["acme/internal-tools"]),
            ],
            route: { RecallRouting().instance(of: $0) }, lookup: lookup
        )
        let second = RecallLibrary(directory: folder)
        #expect(await second.instances() == ["acme", "globex"])
        #expect(try await second.search("pricing", as: "acme", everywhere: true).count == 2)
        #expect(try await second.search("pricing", as: "initech", everywhere: true).map(\.id) == ["g"])
    }

    // MARK: Visibility look-ups and the backfill

    @Test func lookupsAreCachedBoundedAndStopAtARateLimit() async throws {
        let index = try RecallIndex.inMemory(instance: "acme")
        let lookup = StubLookup(["acme/a": .found(.public), "acme/b": .unresolved, "acme/c": .found(.private)])
        let repos = ["acme/a", "ACME/a", "acme/b", "acme/c", "local/scratch", "bare"]
        let asked = try await RecallVisibility.refresh(repos, in: index, lookup: lookup, now: t0)
        #expect(asked == 3)
        #expect(lookup.asked.withLock { $0 } == ["acme/a", "acme/b", "acme/c"])
        #expect(try await index.visibility() == ["acme/a": .public, "acme/c": .private])

        // Soon after: nothing is asked again.
        _ = try await RecallVisibility.refresh(repos, in: index, lookup: lookup, now: t0.addingTimeInterval(600))
        #expect(lookup.asked.withLock { $0.count } == 3)
        // An hour on: only the unresolved one is retried.
        _ = try await RecallVisibility.refresh(repos, in: index, lookup: lookup, now: t0.addingTimeInterval(3700))
        #expect(lookup.asked.withLock { Array($0.suffix(1)) } == ["acme/b"])
        // A day on: the known ones are asked again, and a repo that went private is noticed.
        lookup.answers.withLock { $0["acme/a"] = .found(.private) }
        _ = try await RecallVisibility.refresh(repos, in: index, lookup: lookup, now: t0.addingTimeInterval(90000))
        #expect(try await index.visibility()["acme/a"] == .private)

        let limited = StubLookup(["acme/x": .rateLimited])
        let more = try await RecallVisibility.refresh(
            ["acme/x", "acme/y"], in: index, lookup: limited, now: t0
        )
        #expect(more == 1 && limited.asked.withLock { $0 } == ["acme/x"])

        let bounded = StubLookup([:])
        let cap = try await RecallVisibility.refresh(
            (0 ..< 10).map { "acme/r\($0)" }, in: index, lookup: bounded, now: t0, maxLookups: 4
        )
        #expect(cap == 4)
    }

    @Test func ghAnswersAreReadAsPublicPrivateUnresolvedOrRateLimited() {
        #expect(GitHubRepoVisibility.answer(status: 0, stdout: "PUBLIC\n", stderr: "") == .found(.public))
        #expect(GitHubRepoVisibility.answer(status: 0, stdout: "INTERNAL\n", stderr: "") == .found(.private))
        #expect(GitHubRepoVisibility
            .answer(status: 1, stdout: "", stderr: "Could not resolve to a Repository") == .unresolved)
        #expect(GitHubRepoVisibility.answer(status: 0, stdout: "", stderr: "") == .unresolved)
        #expect(GitHubRepoVisibility.answer(status: 1, stdout: "", stderr: "API rate limit exceeded") == .rateLimited)
    }

    @Test func theBackfillRunsOnceSeedsFromVisibilityAndLeavesTheUnresolvedPrivate() async throws {
        let library = RecallLibrary(directory: nil)
        let lookup = StubLookup(["acme/docs-toolkit": .found(.public), "acme/flaky": .unresolved])
        let docs = [
            doc("pub", "Docs pricing", repos: ["acme/docs-toolkit"]),
            doc("flaky", "Flaky pricing", repos: ["acme/flaky"]),
            doc("nowhere", "Chat pricing", repos: []),
        ]
        let route: @Sendable (RecallDocument) -> String = { _ in "acme" }
        #expect(try await library.backfill(docs, route: route, lookup: lookup) == 3)
        let index = try await library.index(for: "acme")
        #expect(try await index.origin(of: "pub") == .public)
        #expect(try await index.origin(of: "flaky") == .private)
        #expect(try await index.origin(of: "nowhere") == .private)

        // Once: a second run writes nothing and asks nothing.
        let asked = lookup.asked.withLock { $0.count }
        #expect(try await library.backfill(docs, route: route, lookup: lookup) == nil)
        #expect(lookup.asked.withLock { $0.count } == asked)

        // The flaky repo answering later does not upgrade what the backfill left private.
        lookup.answers.withLock { $0["acme/flaky"] = .found(.public) }
        try await library.ingest(docs, route: route, lookup: lookup, now: t0.addingTimeInterval(7200))
        #expect(try await index.origin(of: "flaky") == .private)
        #expect(try await index.visibility()["acme/flaky"] == .public)
    }

    // MARK: Sources into documents

    @Test func ledgerVersionsBecomeDocumentsOfTheirRepos() throws {
        let entry = LedgerEntry(
            id: "s1", title: "Cache the toc", repos: ["acme/docs-toolkit"], startedAt: t0, what: "Caches it",
            why: "Slow pages", how: "A per-page map", affects: ["toc"], decisions: ["Keep it in memory"],
            followUps: ["Measure"]
        )
        let version = LedgerVersion(session: "s1", writtenAt: t0, trigger: "PR opened", entry: entry)
        let document = RecallDocuments.of(version)
        #expect(document.kind == .ledgerVersion && document.session == "s1" && document.repos == ["acme/docs-toolkit"])
        for word in [
            "Caches it",
            "Slow pages",
            "A per-page map",
            "Affects: toc",
            "Decision: Keep it in memory",
            "Follow-up: Measure",
        ] {
            #expect(document.body.contains(word), "\(word)")
        }
        #expect(!document.external)
    }

    @Test func prAndIssueTextIsMarkedAsWrittenByOthers() {
        let issue = Issue(
            repo: Repo(org: "acme", name: "docs-toolkit"), number: 7, title: "Toc is slow", url: "u",
            body: "It takes seconds", labels: [], author: "stranger", updatedAt: t0
        )
        let document = RecallDocuments.of(issue)
        #expect(document.external && document.kind == .issue && document.repos == ["acme/docs-toolkit"])
        #expect(document.title == "Toc is slow" && document.body == "It takes seconds")
    }

    @Test func externalRowsKeepTheirFlagThroughASearch() async throws {
        let index = try RecallIndex.inMemory(instance: "acme")
        try await index.index([doc("i", "Toc is slow", repos: ["acme/docs-toolkit"], kind: .issue, external: true)])
        let hit = try #require(await index.search("slow", as: "acme").first)
        #expect(hit.external && hit.kind == .issue)
        #expect(RecallQuery.lines([hit], caller: "acme").first?.hasSuffix("(written by others)") == true)
    }

    // MARK: The command

    @Test func theAllOrgsFlagNamesNoOrg() {
        #expect(RecallQuery.parse(["toc", "order"]) == (text: "toc order", everywhere: false))
        #expect(RecallQuery.parse(["--all-orgs", "toc"]) == (text: "toc", everywhere: true))
        let line = RecallQuery.lines([
            RecallHit(
                id: "x", kind: .ledgerVersion, session: nil, org: "globex", origin: .public, external: false, at: t0,
                title: "Open pricing", snippet: "pricing", score: -1
            ),
        ], caller: "acme")
        #expect(line == ["ledger: Open pricing: pricing [globex, public]"])
    }
}
