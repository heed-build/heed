import Foundation
@testable import HeedCore
import Testing

/// Failures Browse used to swallow: each becomes a line that stays, once.
struct BrowseNoticesTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)

    @Test func theFirstFailedWriteIsSaidAndTheRestAreOnlyLogged() {
        var notice = BrowseWriteNotice()
        let first = notice.failed(what: "the saved query “Bugs”", reason: "disk I/O error.")
        #expect(first ==
            "Browse could not save the saved query “Bugs”: disk I/O error. It will be gone when heed restarts.")
        #expect(notice.failed(what: "a pinned scope", reason: "disk I/O error") == nil)
        #expect(notice.reported)
    }

    @Test func aCountIsAskedAgainOnlyAfterItSucceededAndWentStaleOrFailedAndWaited() {
        var ledger = BrowseCountLedger()
        #expect(ledger.isDue("q", now: now, stale: 600))
        ledger.failed("q", reason: "GitHub did not answer", at: now)
        // A failure is not a count: no ten minutes of "counted", but a pause so it is not hammered.
        #expect(!ledger.isDue("q", now: now.addingTimeInterval(60), stale: 600))
        #expect(ledger.isDue("q", now: now.addingTimeInterval(BrowseCountLedger.retryAfter + 1), stale: 600))
        #expect(ledger.problem("q") == "GitHub did not answer")
        ledger.succeeded("q", at: now.addingTimeInterval(200))
        #expect(ledger.problem("q") == nil)
        #expect(!ledger.isDue("q", now: now.addingTimeInterval(300), stale: 600))
        #expect(ledger.isDue("q", now: now.addingTimeInterval(900), stale: 600))
        ledger.reset()
        #expect(ledger.isDue("q", now: now, stale: 600))
        #expect(BrowseCountLedger.unavailable("timeout") == "count unavailable: timeout")
    }

    private func item(_ url: String, _ number: Int) -> BrowseItem {
        BrowseItem(
            repo: Repo(org: "acme", name: "app"), number: number,
            title: ExternalText("t", source: .issueTitle, author: .unknown), url: url
        )
    }

    @Test func aLinkThatIsNotAUrlIsSaidNotDroppedBeforeSayingOpened() {
        let items = [
            item("https://github.com/acme/app/issues/1", 1),
            item("not a url", 2),
            item("file:///etc/passwd", 3),
        ]
        let resolved = BrowseOpen.resolve(items)
        #expect(resolved.urls.map(\.absoluteString) == ["https://github.com/acme/app/issues/1"])
        #expect(resolved.skipped == ["acme/app#2", "acme/app#3"])
        let text = BrowseOpen.openedMessage(items, opened: 1, skipped: resolved.skipped)
        #expect(text == "opened 1 item on GitHub; no usable link for acme/app#2, acme/app#3")
        #expect(BrowseOpen.openedMessage([items[1]], opened: 0, skipped: ["acme/app#2"])
            == "opened nothing; no usable link for acme/app#2")
        #expect(BrowseOpen.openedMessage([items[0]], opened: 1, skipped: []) == "opened acme/app#1 on GitHub")
    }

    @Test func anOrgPageIsOnlyMadeForAnOrgName() {
        #expect(BrowseOpen.orgURL("acme-corp")?.absoluteString == "https://github.com/acme-corp")
        for bad in ["", "a b", "acme/evil", "a?b", "acme.corp", "ac\u{0}me", String(repeating: "a", count: 40)] {
            #expect(BrowseOpen.orgURL(bad) == nil, "\(bad)")
        }
    }

    @Test func aWorktreeThatWillNotGoIsSaidOnItsCard() {
        let kept = BrowseKept(
            unpushed: 0,
            dirty: 0,
            path: "/wt/x",
            removalProblem: "cannot remove a locked working tree.\n"
        )
        #expect(kept.message == "Could not remove the worktree: cannot remove a locked working tree. "
            + "It is still at /wt/x; close the run again to retry, or remove it yourself.")
        #expect(BrowseKept(unpushed: 1, dirty: 0, path: "/wt/y").message.hasPrefix("1 commit is not pushed"))
    }
}
