import Foundation
@testable import HeedCore
import Testing

/// What GitHub decided on a search heed only sees a projection of (bodies, the first 10 labels, the first 5 assignees,
/// closed meaning merged too) is not judged again from the projection: only heed's own filters are.
struct BrowseGitHubDecidesTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let repo = Repo(org: "acme", name: "docs")

    private func item(
        _ number: Int, state: BrowseItem.State = .open, labels: [String] = [], assignees: [String] = [],
        title: String = "Anchors"
    ) -> BrowseItem {
        BrowseItem(
            repo: repo, number: number, kind: .pull, title: ExternalText(title, source: .pullTitle, author: .unknown),
            state: state, labels: labels, assignees: assignees, createdAt: now.addingTimeInterval(-9000),
            updatedAt: now.addingTimeInterval(-3000)
        )
    }

    private func keeps(_ tokens: [BrowseToken], _ items: [BrowseItem], listed: Set<String> = []) -> [Int] {
        var filter = BrowseFilter(query: BrowseQuery(tokens: tokens, showOlder: true), viewer: "me")
        filter.listed = listed
        return filter.apply(to: items, now: now).map(\.number).sorted()
    }

    @Test func closedAlsoKeepsMergedPullRequests() {
        let items = [item(1, state: .closed), item(2, state: .merged), item(3, state: .open)]
        #expect(keeps([.state(.closed)], items) == [1, 2])
        #expect(keeps([.state(.merged)], items) == [2])
        #expect(keeps([.state(.open)], items) == [3])
    }

    @Test func aLabelPastTheTenthIsNotJudgedAbsent() {
        let many = (1 ... 10).map { "l\($0)" }
        let items = [item(1, labels: many), item(2, labels: ["l1"]), item(3, labels: many + ["eleventh"])]
        // Item 1 and 3 show 10 labels: the one asked for may be the one GitHub did not send.
        #expect(keeps([.label(.any, ["eleventh"])], items) == [1, 3])
        #expect(keeps([.label(.all, ["l1", "eleventh"])], items) == [1, 3])
        // A short list is complete: absent means absent.
        #expect(!keeps([.label(.any, ["eleventh"])], items).contains(2))
    }

    @Test func anAssigneePastTheFifthIsNotJudgedAbsent() {
        let five = ["a", "b", "c", "d", "e"]
        let items = [item(1, assignees: five), item(2, assignees: ["a"])]
        #expect(keeps([.assignee("f")], items) == [1])
    }

    @Test func wordsMatchedInABodyStayWhenGitHubListedThem() {
        let items = [item(1, title: "Anchors lost"), item(2, title: "Unrelated title")]
        // Before the answer lands, only the title and place can be read.
        #expect(keeps([.text("crash")], items) == [])
        // The answer listed 2: its body matched, which heed never sees.
        #expect(keeps([.text("crash")], items, listed: ["acme/docs#2"]) == [2])
    }

    @Test func whatGitHubListedIsKeptForTheTokensItJudges() {
        let items = [item(1, state: .merged, labels: ["x"], assignees: ["x"])]
        let listed: Set = ["acme/docs#1"]
        #expect(keeps([.state(.closed), .label(.any, ["y"]), .assignee("y")], items, listed: listed) == [1])
        #expect(keeps([.state(.closed), .label(.any, ["y"]), .assignee("y")], items) == [])
    }

    @Test func heedsOwnTokensAreStillJudgedHere() {
        var filter = BrowseFilter(query: BrowseQuery(tokens: [.heedClass([.bug])], showOlder: true))
        filter.listed = ["acme/docs#1"]
        #expect(filter.apply(to: [item(1)], now: now).isEmpty)
    }

    @Test func aRealShapedPageKeepsWhatGitHubListedWhenTheProjectionIsShort() throws {
        let labels = (1 ... 10).map { #"{"name": "l\#($0)"}"# }.joined(separator: ",")
        let answer = """
        {"data": {"search": {"issueCount": 2, "pageInfo": {"hasNextPage": false}, "nodes": [
          {"number": 7, "title": "Wire up the thing", "url": "https://github.com/acme/docs/pull/7", "state": "MERGED",
           "createdAt": "2033-05-01T10:00:00Z", "updatedAt": "2033-05-15T10:00:00Z", "authorAssociation": "MEMBER",
           "repository": {"nameWithOwner": "acme/docs"}, "author": {"login": "mara-k", "__typename": "User"},
           "labels": {"nodes": [\(labels)]}, "assignees": {"nodes": []}, "milestone": null,
           "comments": {"totalCount": 1}, "isDraft": false, "closingIssuesReferences": {"totalCount": 0}},
          {"number": 8, "title": "Other", "url": "https://github.com/acme/docs/issues/8", "state": "CLOSED",
           "createdAt": "2033-05-01T10:00:00Z", "updatedAt": "2033-05-15T10:00:00Z", "authorAssociation": "MEMBER",
           "repository": {"nameWithOwner": "acme/docs"}, "author": {"login": "mara-k", "__typename": "User"},
           "labels": {"nodes": []}, "assignees": {"nodes": []}, "milestone": null, "comments": {"totalCount": 0},
           "closedByPullRequestsReferences": {"totalCount": 0}}
        ]}}}
        """
        let page = try BrowseFetch.parse(Data(answer.utf8))
        let asked = BrowseQuery(
            tokens: [.state(.closed), .label(.any, ["eleventh"]), .text("body words")],
            showOlder: true
        )
        // As GitHub listed them: closed (merged too), labelled with the 11th, matching words in the body.
        var filter = BrowseFilter(query: asked)
        filter.listed = Set(page.items.map(\.id))
        let later = Date(timeIntervalSince1970: 2_100_000_000)
        #expect(filter.apply(to: page.items, now: later).count == 2)
        filter.listed = []
        #expect(filter.apply(to: page.items, now: later).isEmpty)
    }
}
