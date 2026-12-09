import Foundation
@testable import HeedCore
import Testing

/// Browse asks github.com only: a checkout on another host is excluded, with its reason.
struct BrowseHostTests {
    @Test func theHostOfEveryShapeOfRemote() {
        let table: [(String, String?)] = [
            ("https://github.com/acme/app.git", "github.com"),
            ("https://ghe.corp/acme/app", "ghe.corp"),
            ("https://user:token@GHE.Corp:8443/acme/app.git", "ghe.corp"),
            ("ssh://git@ghe.corp:2222/acme/app.git", "ghe.corp"),
            ("ssh://git@ghe.corp/acme/app", "ghe.corp"),
            ("git@ghe.corp:acme/app.git", "ghe.corp"),
            ("git@gitlab.com:acme/app.git", "gitlab.com"),
            ("ghe.corp:acme/app", "ghe.corp"),
            ("https://[::1]:3000/acme/app", "::1"),
            ("/Users/me/code/app", nil),
            ("./app", nil),
            ("file:///tmp/app", nil),
            ("", nil),
        ]
        for (url, host) in table {
            #expect(BrowseHost.host(of: url) == host, "\(url)")
        }
    }

    @Test func onlyAHostThatIsNotGitHubIsAnotherHost() {
        let github = [
            "https://github.com/a/b", "git@github.com:a/b.git", "ssh://git@ssh.github.com:443/a/b",
            // An ssh alias names github.com in the user's own config: not knowable here, so not refused.
            "git@github.com-work:a/b", "git@gh:a/b", "git@work-github:a/b",
        ]
        for url in github {
            #expect(BrowseHost.otherHost(of: url) == nil, "\(url)")
        }
        #expect(BrowseHost.otherHost(of: "https://ghe.corp/acme/app") == "ghe.corp")
        #expect(BrowseHost.otherHost(of: "git@gitlab.com:acme/app.git") == "gitlab.com")
        #expect(BrowseHost.otherHost(of: "/a/path") == nil)
    }

    private func record(_ org: String, _ name: String, host: String? = nil) -> RepoRecord {
        RepoRecord(repo: Repo(org: org, name: name), path: "/code/\(name)", otherHost: host)
    }

    @Test func aCheckoutOnAnotherHostIsNoCheckoutAndSaysWhy() {
        let checkouts = BrowseCheckouts(records: [record("acme", "app", host: "ghe.corp"), record("globex", "docs")])
        #expect(checkouts.orgNames == ["globex"])
        #expect(!checkouts.allows(BrowsePlace(owner: "acme")))
        let reason = "acme/app is on ghe.corp, not github.com: Browse only searches github.com"
        #expect(checkouts.excludedReason(owner: "ACME") == reason)
        #expect(checkouts.excludedReason(owner: "globex") == nil)
        let query = BrowseQuery(scope: .org("acme"))
        #expect(BrowseFetch.refusal(for: query, checkouts: checkouts) == .otherHost(name: "acme", reason: reason))
        #expect(BrowseFetch.refusal(for: BrowseQuery(scope: .org("initech")), checkouts: checkouts)
            == .notCheckedOut("initech"))
        // A search for it is never built: nothing is sent to github.com.
        #expect(throws: BrowseFetchError.self) {
            try BrowseFetch.searches(for: query, checkouts: checkouts, maxAgeDays: 90, now: Date(), sorted: false)
        }
    }

    @Test func anOrgWithAGitHubCheckoutTooIsSearchedAndTheOtherHostOneIsLeftOut() {
        let checkouts = BrowseCheckouts(records: [
            record("acme", "app", host: "ghe.corp"), record("acme", "site"),
        ])
        #expect(checkouts.org("acme")?.repos.map(\.name) == ["site"])
        #expect(checkouts.excludedReason(owner: "acme") == nil)
        #expect(checkouts.repoQualifiers(of: "acme") == ["repo:acme/site"])
    }

    @Test func nothingElseCheckedOutSaysItIsTheHostNotTheMissingCheckout() {
        let checkouts = BrowseCheckouts(records: [record("acme", "app", host: "ghe.corp")])
        #expect(checkouts.isEmpty)
        let refusal = BrowseFetch.refusal(for: BrowseQuery(), checkouts: checkouts)
        #expect(refusal == .otherHost(name: "acme/app", reason: BrowseHost.reason(repo: "acme/app", host: "ghe.corp")))
    }

    @Test func aRecordStoredBeforeTheHostWasKeptDecodesAsGitHub() throws {
        let old = #"{"repo":{"org":"acme","name":"app"},"path":"/code/app","defaultBranch":"main"}"#
        let decoded = try JSONDecoder().decode(RepoRecord.self, from: Data(old.utf8))
        #expect(decoded.otherHost == nil)
        let kept = record("acme", "app", host: "ghe.corp")
        let again = try JSONDecoder().decode(RepoRecord.self, from: JSONEncoder().encode(kept))
        #expect(again.otherHost == "ghe.corp")
    }
}
