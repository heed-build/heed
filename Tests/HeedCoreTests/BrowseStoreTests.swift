import Foundation
@testable import HeedCore
import Testing

@Suite(.scratch) struct BrowseStoreTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let docs = Repo(org: "acme", name: "docs")

    private func store() throws -> (BrowseStore, URL) {
        let file = try Scratch.folder("browse").appendingPathComponent("browse.sqlite")
        return try (BrowseStore(path: file.path), file)
    }

    private func item(_ number: Int, updated: Double = 0) -> BrowseItem {
        BrowseItem(
            repo: docs, number: number, title: ExternalText("Item \(number)", source: .issueTitle, author: .unknown),
            labels: ["bug"], comments: number, createdAt: now.addingTimeInterval(-9000),
            updatedAt: now.addingTimeInterval(-updated)
        )
    }

    @Test func itemsComeBackNewestFirstAndAReplacedOneKeepsOneRow() async throws {
        let (store, _) = try store()
        try await store.record([item(1, updated: 300), item(2, updated: 100)], now: now)
        try await store.record([item(1, updated: 10)], now: now)
        let back = try await store.items(now: now)
        #expect(back.map(\.number) == [1, 2])
        #expect(back[0].labels == ["bug"] && back[0].title.display == "Item 1")
    }

    @Test func forgettingDropsOnlyTheItemsNamed() async throws {
        let (store, _) = try store()
        try await store.record([item(1), item(2, updated: 50), item(3, updated: 90)], now: now)
        try await store.forget(ids: ["acme/docs#2", "acme/docs#9"])
        try await store.forget(ids: [])
        #expect(try await store.items(now: now).map(\.number) == [1, 3])
    }

    @Test func aRowThatNoLongerDecodesIsSkipped() async throws {
        let (store, file) = try store()
        try await store.record([item(1), item(2, updated: 50)], now: now)
        let raw = try SQLiteDatabase(path: file.path)
        try raw.run("UPDATE items SET item = '{\"kind\": \"gone\"}' WHERE id = 'acme/docs#2'")
        let back = try await store.items(now: now)
        #expect(back.map(\.number) == [1])
    }

    /// The JSON of `value` as an older build wrote it: with `keys` not yet there.
    private func older(_ value: some Encodable, without keys: [String]) throws -> String {
        var object = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder.heed.encode(value)) as? [String: Any]
        )
        for key in keys {
            // Optional fields are absent from the JSON when nil: only the others prove the key was a field.
            let optional: Set = [
                "requestedReviewers",
                "lastActor",
                "authorAssociation",
                "fromFork",
                "checks",
                "review",
                "agent",
                "model",
            ]
            #expect(object[key] != nil || optional.contains(key), "\(key) is not a field")
            object[key] = nil
        }
        return try String(decoding: JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    }

    /// A field added to `BrowseItem` or `BrowseRead` must not make every cached row fail to decode (the store skips
    /// what does not, and a lost read costs a model call to get back).
    @Test func aRowWrittenBeforeLaterFieldsExistedStillDecodesWithTheirDefaults() async throws {
        let (store, file) = try store()
        let item = item(7)
        let read = BrowseRead(
            itemID: item.id, kind: .bug, size: .m, agentReady: 80, tldr: "t", duplicates: ["acme/docs#1"], readAt: now,
            itemUpdatedAt: item.updatedAt, agent: "claude"
        )
        try await store.record([item], now: now)
        try await store.save(read)
        let raw = try SQLiteDatabase(path: file.path)
        let oldItem = try older(item, without: [
            "authorIsBot", "projects", "hasLinkedPull", "isDraft", "assignees", "requestedReviewers", "lastActor",
            "authorAssociation", "fromFork", "checks", "review", "state", "url", "comments",
        ])
        try raw.run("UPDATE items SET item = ?1 WHERE id = ?2", [.text(oldItem), .text(item.id)])
        let oldRead = try older(read, without: ["agentReady", "duplicates", "agent", "model", "tldr"])
        try raw.run("UPDATE reads SET read = ?1 WHERE id = ?2", [.text(oldRead), .text(item.id)])

        let back = try #require(try await store.items(now: now).first)
        #expect(back.number == 7 && back.title.display == "Item 7" && back.labels == ["bug"])
        #expect(!back.authorIsBot && back.projects.isEmpty && !back.hasLinkedPull && back.state == .open)
        #expect(back.requestedReviewers == nil && back.fromFork == nil && back.comments == 0)
        let reads = try await store.reads(now: now)
        let got = try #require(reads[item.id])
        #expect(got.kind == .bug && got.size == .m && got.agentReady == 0 && got.duplicates.isEmpty && got.agent == nil)
        // And a row as this build writes it still round-trips whole.
        try await store.save(read)
        try await store.record([item], now: now)
        #expect(try await store.reads(now: now)[item.id] == read)
        #expect(try await store.items(now: now).first == item)
    }

    @Test func pruningDropsWhatWasFetchedLongAgo() async throws {
        let (store, _) = try store()
        try await store.record([item(1)], now: now.addingTimeInterval(-40 * 86400))
        try await store.record([item(2)], now: now)
        try await store.prune(now: now)
        #expect(try await store.items(now: now.addingTimeInterval(-39 * 86400)).map(\.number) == [2])
    }

    @Test func savedQueriesKeepTheirOrderAndAreReplacedInPlace() async throws {
        let (store, _) = try store()
        let bugs = SavedQuery(id: "q1", name: "Bugs", query: BrowseQuery(tokens: [.label(.any, ["bug"])]))
        let mine = SavedQuery(id: "q2", name: "Mine", query: BrowseQuery(tokens: [.assignee("@me")]))
        try await store.save(bugs)
        try await store.save(mine)
        var renamed = bugs
        renamed.name = "Bugs nobody touched"
        try await store.save(renamed)
        #expect(try await store.savedQueries().map(\.name) == ["Bugs nobody touched", "Mine"])
        try await store.removeQuery(id: "q1")
        #expect(try await store.savedQueries().map(\.id) == ["q2"])
    }

    @Test func whereYouWereSurvivesReopening() async throws {
        let (store, file) = try store()
        #expect(try await store.last() == nil)
        let last = BrowseLast(scope: .org("acme"), query: BrowseQuery(tokens: [.state(.open)], showOlder: true))
        try await store.setLast(last)
        let reopened = try BrowseStore(path: file.path)
        #expect(try await reopened.last() == last)
    }
}

@Suite(.scratch) struct BrowseStoreOpenTests {
    @Test func aFileFromANewerBuildIsRefusedWithAReasonNotSilently() async throws {
        let file = try Scratch.folder("browse-open").appendingPathComponent("browse.sqlite")
        let database = try SQLiteDatabase(path: file.path)
        try database.execute("PRAGMA user_version = 99")
        let opened = await BrowseStore.open(at: file)
        #expect(opened.store == nil)
        #expect(opened.problem?.contains("newer") == true)
    }

    @Test func aFolderThatCannotBeMadeIsRefusedWithAReason() async throws {
        let blocker = try Scratch.folder("browse-open").appendingPathComponent("a-file")
        try Data("x".utf8).write(to: blocker)
        let opened = await BrowseStore.open(at: blocker.appendingPathComponent("inside/browse.sqlite"))
        #expect(opened.store == nil)
        #expect(opened.problem?.isEmpty == false)
    }

    @Test func aFileThatOpensHasNoProblem() async throws {
        let file = try Scratch.folder("browse-open").appendingPathComponent("browse.sqlite")
        let opened = await BrowseStore.open(at: file)
        #expect(opened.store != nil && opened.problem == nil)
    }

    @Test func theNoticeNamesTheReasonAndThatBrowseWorksWithoutTheCache() {
        let text = BrowseCacheNotice.text(reason: "schema version 99 is newer than this build's 3.")
        #expect(
            text == "Browse's cache could not be opened: schema version 99 is newer than this build's 3."
                + " Working without it."
        )
    }
}

struct BrowseFetchTests {
    private let answer = """
    {"data": {"search": {"issueCount": 47, "pageInfo": {"hasNextPage": true, "endCursor": "c1"}, "nodes": [
      {"number": 2830, "title": "Anchors lost", "url": "https://github.com/acme/docs-toolkit/issues/2830",
       "state": "OPEN", "createdAt": "2033-05-01T10:00:00Z", "updatedAt": "2033-05-15T10:00:00Z",
       "authorAssociation": "MEMBER", "repository": {"nameWithOwner": "acme/docs-toolkit"},
       "author": {"login": "mara-k", "__typename": "User"},
       "labels": {"nodes": [{"name": "bug"}]}, "assignees": {"nodes": [{"login": "jdoe"}]},
       "milestone": {"title": "3.2"}, "comments": {"totalCount": 6},
       "projectItems": {"nodes": [{"project": {"title": "Docs 2.0 board"}}]},
       "closedByPullRequestsReferences": {"totalCount": 1}},
      {"number": 412, "title": "Bump spec tests", "url": "https://github.com/acme/editor-rules/pull/412",
       "state": "MERGED", "createdAt": "2033-05-01T10:00:00Z", "updatedAt": "2033-05-15T10:00:00Z",
       "authorAssociation": "NONE", "repository": {"nameWithOwner": "acme/editor-rules"},
       "author": {"login": "dependabot[bot]", "__typename": "Bot"}, "labels": {"nodes": []},
       "assignees": {"nodes": []}, "milestone": null, "comments": {"totalCount": 1}, "projectItems": {"nodes": []},
       "isDraft": false, "isCrossRepository": true, "reviewDecision": "APPROVED",
       "closingIssuesReferences": {"totalCount": 0},
       "commits": {"nodes": [{"commit": {"statusCheckRollup": {"state": "FAILURE"}}}]}},
      {}
    ]}}}
    """

    @Test func anAnswerBecomesItemsWithEverythingTheListNeeds() throws {
        let page = try BrowseFetch.parse(Data(answer.utf8))
        #expect(page.total == 47 && page.next == "c1")
        #expect(page.items.count == 2)
        let issue = page.items[0]
        #expect(issue.id == "acme/docs-toolkit#2830" && issue.kind == .issue && issue.state == .open)
        #expect(issue.labels == ["bug"] && issue.assignees == ["jdoe"] && issue.milestone == "3.2")
        // An answer that carries projectItems (an old cache) is read, but Projects are not parsed: they were never
        // asked for.
        #expect(issue.projects.isEmpty && issue.comments == 6 && issue.hasLinkedPull)
        #expect(issue.title.author.trust == .member && issue.title.author.login == "mara-k")
        let pull = page.items[1]
        #expect(pull.kind == .pull && pull.state == .merged && pull.checks == .failing && pull.review == .approved)
        #expect(pull.authorIsBot && pull.title.author.trust == .bot && !pull.hasLinkedPull)
        // What `BrowseOrigin` reads: the association as GitHub said it, and a pull request's fork.
        #expect(issue.authorAssociation == "MEMBER" && issue.fromFork == nil)
        #expect(pull.authorAssociation == "NONE" && pull.fromFork == true)
    }

    @Test func theSearchAsksWhetherAPullRequestIsFromAFork() {
        #expect(BrowseFetch.searchQuery().contains("isCrossRepository"))
        #expect(BrowseFetch.searchQuery(light: true).contains("isCrossRepository"))
    }

    @Test func aRealEmptySearchIsAnEmptyPage() throws {
        let page = try BrowseFetch
            .parse(Data(#"{"data":{"search":{"issueCount":0,"pageInfo":{"hasNextPage":false},"nodes":[]}}}"#.utf8))
        #expect(page.items.isEmpty && page.total == 0 && page.next == nil)
    }

    @Test func anAnswerWithNoSearchIsAFailureNotAnEmptyList() {
        let answers = [
            #"{"data":{"search":null},"errors":[{"message":"Something went wrong while executing your query."}]}"#,
            #"{"data":null,"errors":[{"message":"timeout"}]}"#,
            #"{"data":{}}"#,
            #"{}"#,
            "not json",
        ]
        for answer in answers {
            #expect(throws: BrowseFetch.UnusableAnswer.self, "\(answer)") { try BrowseFetch.parse(Data(answer.utf8)) }
        }
    }

    @Test func theFailureSaysWhatGitHubSaid() {
        let answer = #"{"data":{"search":null},"errors":[{"message":"Something went wrong"}]}"#
        do {
            _ = try BrowseFetch.parse(Data(answer.utf8))
            Issue.record("parse did not throw")
        } catch {
            #expect("\(error)".contains("Something went wrong"))
            #expect(error.localizedDescription.contains("no search result"))
        }
    }

    @Test func theSearchTextIsTheQueryNewestFirst() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let text = BrowseFetch.searchText(BrowseQuery(scope: .org("acme")), maxAgeDays: 90, now: now)
        #expect(text == "org:acme updated:>=2033-02-17 sort:updated-desc")
    }
}

@Suite(.scratch) struct BrowseRailStoreTests {
    @Test func pinnedScopesKeepTheirOrderAndStarterQueriesSeedOnce() async throws {
        let file = try Scratch.folder("browse").appendingPathComponent("browse.sqlite")
        let store = try BrowseStore(path: file.path)
        try await store.pin(.org("acme"))
        try await store.pin(.repo(Repo(org: "acme", name: "docs")))
        try await store.pin(.org("acme"))
        #expect(try await store.scopes() == [.org("acme"), .repo(Repo(org: "acme", name: "docs"))])
        try await store.unpin(.org("acme"))
        #expect(try await store.scopes().count == 1)
        #expect(try await store.flag("starters") == false)
        try await store.setFlag("starters")
        #expect(try await store.flag("starters"))
    }

    @Test func theStartersCarryTheirGlyphs() {
        #expect(SavedQuery.starters.map(\.glyph) == [.person, .bug, .sprout, .clock])
    }

    @Test func savedQueriesCanBeRenamedReorderedAndDeleted() async throws {
        let db = try BrowseStore(path: Scratch.folder("browse").appendingPathComponent("browse.sqlite").path)
        for id in ["a", "b", "c"] {
            try await db.save(SavedQuery(
                id: id,
                name: id.uppercased(),
                glyph: .tag,
                query: BrowseQuery(tokens: [.state(.open)])
            ))
        }
        var renamed = try await db.savedQueries()[1]
        renamed.name = "Bee"
        renamed.glyph = .star
        renamed.tint = .teal
        try await db.save(renamed)
        var kept = try await db.savedQueries()
        #expect(kept.map(\.name) == ["A", "Bee", "C"] && kept[1].glyph == .star && kept[1].tint == .teal)
        try await db.reorderQueries(SavedQuery.moved(kept, id: "c", by: -2).map(\.id))
        kept = try await db.savedQueries()
        #expect(kept.map(\.id) == ["c", "a", "b"])
        try await db.removeQuery(id: "a")
        #expect(try await db.savedQueries().map(\.id) == ["c", "b"])
    }

    @Test func anOrgViewIsPinnedLikeAnyScope() async throws {
        let db = try BrowseStore(path: Scratch.folder("browse").appendingPathComponent("browse.sqlite").path)
        let view = BrowseScope.view(BrowseOrgView(
            owner: "globex",
            name: "docs",
            filters: [.language("Go")]
        ))
        try await db.pin(view)
        try await db.pin(view)
        #expect(try await db.scopes() == [view])
    }
}
