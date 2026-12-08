import Foundation
@testable import HeedCore
import Testing

/// Review is not shown on a pull request you opened: GitHub refuses an approval or a request for changes on your own.
struct BrowseOwnPullTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let docs = Repo(org: "acme", name: "docs")

    private func issue(author: String = "mara", linked: Bool = false) -> BrowseItem {
        BrowseItem(
            repo: docs, number: 1, title: ExternalText("An issue", source: .issueTitle, author: .unknown),
            author: author, updatedAt: now, hasLinkedPull: linked
        )
    }

    private func pull(
        state: BrowseItem.State = .open, author: String = "bot", checks: BrowseItem.Checks? = .passing,
        requested: [String]? = nil
    ) -> BrowseItem {
        BrowseItem(
            repo: docs, number: 9, kind: .pull, title: ExternalText("A pull", source: .pullTitle, author: .unknown),
            state: state, author: author, updatedAt: now, checks: checks, requestedReviewers: requested
        )
    }

    private func verbs(
        _ item: BrowseItem, viewer: String? = "you", runs: BrowseSettings.Runs = .full
    ) -> BrowseVerbs {
        BrowseVerbs.recommend(item: item, read: nil, viewer: viewer, runs: runs)
    }

    @Test func reviewIsHiddenOnYourOwnPullRequestWithAReasonForTheKey() {
        let mine = pull(author: "you", checks: .passing)
        let answer = verbs(mine)
        #expect(answer[.review].availability == .hidden)
        #expect(answer[.review].reason == BrowseVerbs.ownPull)
        #expect(BrowseVerbs.ownPull == "You opened this pull request: Review is for other people's work")
        #expect(answer.recommended?.verb != .review)
    }

    @Test func reviewIsHiddenWhateverTheCaseOfTheLogin() {
        #expect(verbs(pull(author: "YoU"), viewer: "you")[.review].availability == .hidden)
        #expect(verbs(pull(author: "you"), viewer: "YOU")[.review].availability == .hidden)
    }

    @Test func reviewIsHiddenOnYourOwnPullRequestEvenWhenItIsReviewRequestedOrClosed() {
        let asked = pull(author: "you", requested: ["you"])
        #expect(verbs(asked)[.review].availability == .hidden)
        #expect(verbs(asked).recommended?.verb != .review)
        #expect(verbs(pull(state: .merged, author: "you"))[.review].availability == .hidden)
        #expect(verbs(pull(state: .closed, author: "you"))[.review].availability == .hidden)
    }

    @Test func reviewIsShownOnSomeoneElsesPullRequest() {
        let theirs = pull(author: "mara")
        #expect(verbs(theirs)[.review].availability == .available)
        let asked = pull(author: "mara", requested: ["you"])
        #expect(verbs(asked)[.review].availability == .recommended)
    }

    @Test func reviewIsNeverHiddenOnAnIssueNorWhenTheViewerIsUnknown() {
        let own = issue(author: "you", linked: true)
        #expect(verbs(own)[.review].availability == .available)
        #expect(verbs(issue(author: "you"))[.review].availability == .unavailable)
        #expect(verbs(pull(author: "you"), viewer: nil)[.review].availability != .hidden)
    }

    @Test func hiddenSurvivesChatModeAndLeavesTheMenuAndTheDockWithoutIt() {
        let mine = pull(author: "you", checks: .failing)
        for runs in [BrowseSettings.Runs.full, .chat] {
            let answer = verbs(mine, runs: runs)
            #expect(answer[.review].availability == .hidden)
            #expect(answer[.review].reason == BrowseVerbs.ownPull)
            #expect(!answer.menuChoices(for: mine).contains { $0.command == "browse.review" })
            let dock = BrowseDock.pullActions(answer)
            #expect(dock.map(\.label) == ["Get it green", "Get it merged", "Chat"])
            let plan = ActionsDockLayout.plan(dock)
            #expect(plan.rows.map(\.count) == [3], "three across, no empty hole")
        }
        let theirs = verbs(pull(author: "mara"))
        #expect(BrowseDock.pullActions(theirs).count == 4)
        #expect(BrowseDock.pullActions(theirs).contains { $0.command == "browse.review" })
    }
}
