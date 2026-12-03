import Foundation
@testable import HeedCore
import Testing

struct GitHubSyncStampTests {
    private static let earlier = Date(timeIntervalSince1970: 1_800_000_000)
    private static let later = earlier.addingTimeInterval(60)

    private static func state(at: Date, title: String = "Fix it") -> GitHubState {
        let repo = Repo(org: "o", name: "r")
        let pull = PullRequest(
            ref: PullRef(repo: repo, number: 3), title: title, url: "https://github.com/o/r/pull/3", state: .open,
            isDraft: false, headBranch: "fix", review: nil, checks: CheckSummary(), unresolvedThreads: 0,
            updatedAt: earlier
        )
        return GitHubState(viewer: "me", pulls: [pull], syncedAt: at, status: .ok)
    }

    /// Two syncs a minute apart that brought the same: only the stamp differs, so the data is left alone.
    @Test func aSyncThatBroughtNothingNewHasTheSameData() {
        let first = Self.state(at: Self.earlier)
        let second = Self.state(at: Self.later)
        #expect(first != second)
        #expect(second.sameData(as: first))
        #expect(second.stamped(first.stamp) == first)
    }

    @Test func aSyncThatBroughtSomethingHasNewData() {
        #expect(!Self.state(at: Self.later, title: "Fix it again").sameData(as: Self.state(at: Self.earlier)))
        var offline = Self.state(at: Self.earlier)
        offline.status = .offline("no network")
        #expect(!offline.sameData(as: Self.state(at: Self.earlier)))
    }

    @Test func theNewerStampWins() {
        let old = Self.state(at: Self.earlier)
        let newer = Self.state(at: Self.later).stamp
        #expect(old.freshened(by: newer).syncedAt == Self.later)
        #expect(old.freshened(by: nil) == old)
        // A stamp older than the state's own changes nothing.
        #expect(Self.state(at: Self.later).freshened(by: old.stamp) == Self.state(at: Self.later))
    }

    /// A cache from before the notifications, the teams and the fetch counts went still loads; those keys are
    /// ignored and not written again.
    @Test func olderCachesStillDecode() throws {
        let json = """
        {"inbox":[{"id":"1","kind":"PR","repo":{"org":"acme","name":"docs"},"number":3,"title":"t","reason":"mention",
          "unread":true,"updatedAt":0,"url":"https://github.com/acme/docs/pull/3"}],
         "teams":{"teams":[]},"teamMentions":{},"fetches":{"notifications":{"fetched":1,"capped":false,"at":0}},
         "viewer":"me","issues":[],"pulls":[],"status":{"ok":{}}}
        """
        let state = try JSONDecoder().decode(GitHubState.self, from: Data(json.utf8))
        #expect(state.viewer == "me" && state.issues.isEmpty && state.pulls.isEmpty)
        let written = try String(data: JSONEncoder().encode(state), encoding: .utf8) ?? ""
        #expect(!written.contains("inbox") && !written.contains("teamMentions") && !written.contains("fetches"))
        #expect(try JSONDecoder().decode(GitHubState.self, from: JSONEncoder().encode(state)) == state)
    }

    /// The event log from before still holds `inboxRead`: it decodes and changes nothing.
    @Test func anOldInboxReadEventIsANoOp() {
        var domain = Domain()
        domain.github = Self.state(at: Self.earlier)
        let before = domain
        domain.apply(.inboxRead(["1", "2"]))
        #expect(domain == before)
    }
}
