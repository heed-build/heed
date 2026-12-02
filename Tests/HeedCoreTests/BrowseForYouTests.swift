import Foundation
@testable import HeedCore
import Testing

/// For you: ordinary Browse queries over the checked-out scope, and a seen state where your own comments never make a
/// thread new again.
@Suite(.scratch) struct BrowseForYouTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let docs = Repo(org: "acme", name: "docs")

    private func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }

    private func item(
        _ number: Int, kind: BrowseItem.Kind = .issue, author: String = "mara-k", assignees: [String] = [],
        updated: Double = 1, actor: String? = nil, review: ReviewDecision? = nil, checks: BrowseItem.Checks? = nil,
        reviewers: [String]? = nil, state: BrowseItem.State = .open
    ) -> BrowseItem {
        BrowseItem(
            repo: docs, number: number, kind: kind,
            title: ExternalText("Item \(number)", source: .issueTitle, author: .unknown), state: state, author: author,
            assignees: assignees, createdAt: ago(500), updatedAt: ago(updated), checks: checks, review: review,
            requestedReviewers: reviewers, lastActor: actor
        )
    }

    private func rendered(_ query: BrowseQuery) -> String {
        query.rendered(maxAgeDays: 0, now: now)
    }

    // MARK: Queries

    @Test func eachEntryIsOrdinaryGitHubSearchesInsideTheCheckedOutScope() {
        func texts(_ kind: BrowseForYou.Kind) -> [String] {
            BrowseForYou.searches(kind, over: BrowseForYou.query(kind)).map(rendered)
        }
        #expect(texts(.reviewRequested) == ["is:open is:pr review-requested:@me"])
        #expect(texts(.assigned) == ["is:open assignee:@me"])
        #expect(texts(.mentioned) == ["is:open mentions:@me"])
        #expect(texts(.mine) == ["is:open is:pr author:@me"])
        // What waits on you is three searches, since the search has no OR across these qualifiers.
        #expect(texts(.waiting) == [
            "is:open is:pr review-requested:@me", "is:open assignee:@me",
            "is:open is:pr author:@me review:changes_requested",
        ])
        // Review requests are not part of `involves`.
        // And what is new to you may have merged or closed since, so it is not limited to open.
        #expect(texts(.new) == ["involves:@me", "is:pr review-requested:@me"])
        // None names a place: Browse's gate runs them inside the checked-out orgs, never all of GitHub.
        for kind in BrowseForYou.Kind.allCases {
            for search in BrowseForYou.searches(kind, over: BrowseForYou.query(kind)) {
                #expect(!search.hasOwnPlace)
            }
        }
    }

    @Test func aFilterAddedOnTopGoesIntoEverySearchAndTheMarkerNever() {
        var query = BrowseForYou.query(.waiting)
        query.tokens.append(.label(.any, ["bug"]))
        query.tokens.append(.state(.open))
        let searches = BrowseForYou.searches(.waiting, over: query).map(rendered)
        #expect(searches.count == 3 && searches.allSatisfy { $0.contains("label:bug") })
        #expect(searches.allSatisfy { !$0.contains("foryou") })
    }

    @Test func aQueryIsReadBackAsItsEntryAndAnyOtherIsNot() {
        for kind in BrowseForYou.Kind.allCases {
            #expect(BrowseForYou.kind(of: BrowseForYou.query(kind)) == kind)
            #expect(BrowseForYou.Kind(word: kind.word) == kind)
        }
        #expect(BrowseForYou.kind(of: BrowseQuery(tokens: [.state(.open)])) == nil)
        #expect(BrowseForYou.kind(of: BrowseQuery(tokens: [.raw("foryou:nope")])) == nil)
        // Each entry is its own query, so each has its own freshness.
        #expect(Set(BrowseForYou.Kind.allCases.map { BrowseForYou.query($0) }).count == 6)
    }

    // MARK: Seen

    @Test func aThreadIsNewOnlyAfterYouLookedAndWhenTheLastWordIsNotYours() {
        let seen = BrowseSeen(baseline: ago(24), marks: ["acme/docs#2": ago(3)])
        // Changed after the baseline, never looked at: new.
        #expect(seen.isNew(item(1, updated: 2), viewer: "you"))
        // Changed before it: not new, the first run does not call everything new.
        #expect(!seen.isNew(item(5, updated: 30), viewer: "you"))
        // Looked at 3h ago: changed 2h ago is new, changed 4h ago is not.
        #expect(seen.isNew(item(2, updated: 2), viewer: "you"))
        #expect(!seen.isNew(item(2, updated: 4), viewer: "you"))
    }

    @Test func yourOwnCommentNeverUndoesASeen() {
        let seen = BrowseSeen(baseline: ago(24), marks: ["acme/docs#2": ago(3)])
        // Looked at 3h ago, then you commented (or reviewed) 1h ago: not new again.
        #expect(!seen.isNew(item(2, updated: 1, actor: "You"), viewer: "you"))
        // Someone else's word after yours is new again.
        #expect(seen.isNew(item(2, updated: 1, actor: "mara-k"), viewer: "you"))
        // Without who you are, nothing is taken for yours.
        #expect(seen.isNew(item(2, updated: 1, actor: "you"), viewer: nil))
    }

    @Test func newSinceYouLookedKeepsOnlyTheNewAndTheOtherEntriesKeepEverything() {
        let seen = BrowseSeen(baseline: ago(24), marks: ["acme/docs#2": ago(0.5)])
        let items = [item(1, updated: 2), item(2, updated: 1)]
        #expect(items.filter { BrowseForYou.keeps(.new, $0, viewer: "you", seen: seen) }.map(\.number) == [1])
        #expect(items.count(where: { BrowseForYou.keeps(.assigned, $0, viewer: "you", seen: seen) }) == 2)
        #expect(seen.new(in: items, viewer: "you").map(\.number) == [1])
    }

    // MARK: Reasons

    @Test func aRowSaysWhyItIsThere() {
        let asked = item(1, kind: .pull, reviewers: ["You"])
        #expect(BrowseForYou.reasons(for: asked, kind: .reviewRequested, viewer: "you") == ["review requested"])
        let mine = item(2, kind: .pull, author: "you", review: .changesRequested, checks: .failing)
        #expect(BrowseForYou.reasons(for: mine, kind: .mine, viewer: "you")
            == ["your PR", "changes requested", "CI failed"])
        #expect(BrowseForYou.reasons(for: item(3, assignees: ["you"]), kind: .assigned, viewer: "you") == ["assigned"])
        #expect(BrowseForYou.reasons(for: item(4), kind: .mentioned, viewer: "you") == ["mentioned"])
        #expect(BrowseForYou.reasons(for: item(5, state: .merged), kind: .new, viewer: "you") == ["merged"])
        // Nothing is said of a viewer who is not known.
        #expect(BrowseForYou.reasons(for: asked, kind: .reviewRequested, viewer: nil).isEmpty)
    }

    // MARK: The store

    @Test func theFirstLookSetsTheBaselineOnceAndMarksSurviveAReopen() async throws {
        let file = try Scratch.folder("foryou").appendingPathComponent("browse.sqlite")
        let store = try BrowseStore(path: file.path)
        let first = try await store.seen(now: now)
        #expect(first.baseline == now && first.marks.isEmpty)
        try await store.markSeen(["acme/docs#1", "acme/docs#2"], at: ago(2))
        // An earlier look never replaces a later one.
        try await store.markSeen(["acme/docs#1"], at: ago(5))
        let reopened = try BrowseStore(path: file.path)
        let again = try await reopened.seen(now: now.addingTimeInterval(9999))
        #expect(again.baseline == now)
        #expect(again.marks["acme/docs#1"] == ago(2) && again.marks["acme/docs#2"] == ago(2))
    }

    @Test func anEntrysAnswerIsKeptSoTheListDrawsAtOnce() async throws {
        let file = try Scratch.folder("foryou-ids").appendingPathComponent("browse.sqlite")
        let store = try BrowseStore(path: file.path)
        #expect(try await store.forYouIDs(.waiting).isEmpty)
        try await store.setForYouIDs(["acme/docs#1", "acme/docs#4"], for: .waiting)
        try await store.setForYouIDs(["acme/docs#9"], for: .mine)
        #expect(try await store.forYouIDs(.waiting) == ["acme/docs#1", "acme/docs#4"])
        #expect(try await store.forYouIDs(.mine) == ["acme/docs#9"])
    }

    @Test func looksOlderThanTheRetentionArePruned() async throws {
        let file = try Scratch.folder("foryou-prune").appendingPathComponent("browse.sqlite")
        let store = try BrowseStore(path: file.path)
        _ = try await store.seen(now: now)
        try await store.markSeen(["acme/docs#1"], at: now.addingTimeInterval(-BrowseStore.seenRetention - 60))
        try await store.markSeen(["acme/docs#2"], at: ago(1))
        try await store.prune(now: now)
        #expect(try await store.seen(now: now).marks.keys.sorted() == ["acme/docs#2"])
    }

    // MARK: What GitHub says

    @Test func theLastActorIsTheLaterOfTheLastCommentAndTheLastReview() {
        func node(comment: (String, String)?, review: (String, String)?) -> [String: Any] {
            var node: [String: Any] = [:]
            if let comment {
                node["comments"] = ["nodes": [["author": ["login": comment.0], "createdAt": comment.1]]]
            }
            if let review {
                node["reviews"] = ["nodes": [["author": ["login": review.0], "submittedAt": review.1]]]
            }
            return node
        }
        let early = "2033-05-18T03:00:00Z"
        let late = "2033-05-18T04:00:00Z"
        #expect(BrowseFetch.lastActor(node(comment: ("mara-k", early), review: ("you", late))) == "you")
        #expect(BrowseFetch.lastActor(node(comment: ("you", late), review: ("mara-k", early))) == "you")
        #expect(BrowseFetch.lastActor(node(comment: ("mara-k", early), review: nil)) == "mara-k")
        #expect(BrowseFetch.lastActor([:]) == nil)
    }

    @Test func severalSearchesMergeAThreadOnceNewestFirst() {
        let a = BrowseFetch.Result(items: [item(1, updated: 5), item(2, updated: 9)], total: 2, fetchedAt: now)
        let b = BrowseFetch.Result(items: [item(2, updated: 9), item(3, updated: 1)], total: 2, fetchedAt: now)
        let merged = BrowseFetch.merge([a, b], cap: 300, now: now)
        #expect(merged.items.map(\.number) == [3, 1, 2])
    }
}
