import Foundation
@testable import HeedCore
import Testing

/// What opening ⌘K asks of gh: capped, not repeated while in flight, and never silent when it fails.
struct BrowsePaletteLoadTests {
    @Test func atMostThreeCallsRunAtOnce() async {
        let gate = BrowseLoadGate(limit: 3)
        let results = await withTaskGroup(of: Int?.self) { group in
            for index in 0 ..< 10 {
                group.addTask {
                    await gate.run(key: "org\(index)") {
                        try? await Task.sleep(for: .milliseconds(15))
                        return index
                    }
                }
            }
            var all: [Int?] = []
            for await value in group {
                all.append(value)
            }
            return all
        }
        #expect(results.compactMap(\.self).count == 10)
        let peak = await gate.peak
        #expect(peak == 3)
    }

    @Test func aKeyAskedWhileItIsInFlightIsNotAskedAgain() async {
        let gate = BrowseLoadGate(limit: 3)
        async let first: Int? = gate.run(key: "acme") {
            try? await Task.sleep(for: .milliseconds(40))
            return 1
        }
        try? await Task.sleep(for: .milliseconds(10))
        let second = await gate.run(key: "acme") { 2 }
        #expect(second == nil)
        #expect(await first == 1)
        // Once it is done it may be asked again.
        #expect(await gate.run(key: "acme") { 3 } == 3)
    }

    private func listing(_ slug: String) -> RepoListing {
        let parts = slug.split(separator: "/").map(String.init)
        return RepoListing(repo: Repo(org: parts[0], name: parts[1]))
    }

    @Test func reopeningNeverDuplicatesAnOrgRowOrAListing() {
        var palette = BrowsePalette(orgs: [.init(name: "acme")], listings: [listing("acme/app")])
        palette.addOrg(.init(name: "ACME", repoCount: 40))
        palette.addOrg(.init(name: "globex"))
        palette.addOrg(.init(name: "globex"))
        #expect(palette.orgs.map(\.name) == ["acme", "globex"])
        #expect(palette.orgs[0].repoCount == 40)
        palette.addListings([listing("acme/app"), listing("acme/docs"), listing("Acme/Docs")])
        #expect(palette.listings.map(\.repo.slug) == ["acme/app", "acme/docs"])
    }

    @Test func aListThatFailedIsSaidNotLeftEmpty() {
        var palette = BrowsePalette(orgs: [], listings: [])
        palette.failed(owner: "globex", reason: "SAML enforcement: authorize the token")
        palette.failed(owner: nil, reason: "gh is not signed in")
        #expect(palette.problemLines == [
            "could not list your orgs: gh is not signed in",
            "could not list globex's repos: SAML enforcement: authorize the token",
        ])
        palette.recovered(owner: "globex")
        #expect(palette.problemLines == ["could not list your orgs: gh is not signed in"])
    }
}
