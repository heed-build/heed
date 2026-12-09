import Foundation
@testable import HeedCore
import Testing

/// A review asked of a team (`requestedReviewer` is a `Team`, not a `User`) is kept as `org/team`, and is "asked of
/// you"
/// when you are in the team.
@Suite(.scratch)
struct BrowseTeamReviewTests {
    private func pull(_ requests: String) throws -> BrowseItem {
        let json = """
        {"number":9,"title":"t","url":"https://github.com/globex/api/pull/9","state":"OPEN",
        "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-02T00:00:00Z",
        "repository":{"nameWithOwner":"globex/api"},"author":{"login":"bo","__typename":"User"},
        "labels":{"nodes":[]},"assignees":{"nodes":[]},"comments":{"totalCount":0},"isDraft":false,
        "reviewRequests":{"nodes":[\(requests)]}}
        """
        let node = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        return try #require(BrowseFetch.item(node))
    }

    @Test func aTeamRequestIsKeptBesideThePeopleAsOrgSlashTeam() throws {
        let item = try pull("""
        {"requestedReviewer":{"login":"ann"}},{"requestedReviewer":{"combinedSlug":"globex/core"}},{"requestedReviewer":null}
        """)
        #expect(item.requestedReviewers == ["ann", "globex/core"])
    }

    @Test func theSearchAsksForTheTeamsSlug() {
        #expect(BrowseFetch.searchQuery().contains("... on Team { combinedSlug }"))
        #expect(!BrowseFetch.searchQuery(light: true).contains("combinedSlug"))
    }

    @Test func aTeamYouAreInMakesTheReviewYours() throws {
        let item = try pull(#"{"requestedReviewer":{"combinedSlug":"globex/core"}}"#)
        #expect(BrowseForYou.reasons(for: item, kind: .reviewRequested, viewer: "ann") == [])
        #expect(BrowseForYou.reasons(
            for: item, kind: .reviewRequested, viewer: "ann", viewerTeams: ["globex/core"]
        ) == ["review requested of your team"])
        #expect(BrowseForYou.reasons(
            for: item, kind: .reviewRequested, viewer: "ann", viewerTeams: ["globex/other"]
        ).isEmpty)
        let direct =
            try pull(#"{"requestedReviewer":{"login":"Ann"}},{"requestedReviewer":{"combinedSlug":"globex/core"}}"#)
        #expect(BrowseForYou.reasons(
            for: direct, kind: .reviewRequested, viewer: "ann", viewerTeams: ["globex/core"]
        ) == ["review requested"])
    }

    @Test func theViewersTeamsAreReadFromGh() async throws {
        let gh = try ScriptedGh(rules: [.init(
            match: "api user/teams",
            stdout: "Globex/Core\nglobex/docs\n\nnoslash\n"
        )])
        let teams = await GitHub.$executable.withValue(gh.path) { await GitHub.viewerTeams(caller: "t") }
        #expect(teams == ["globex/core", "globex/docs"])
        #expect(gh.calls.first?.contains("--paginate") == true)
    }

    @Test func aBrowseItemWithoutTeamsStillDecodes() throws {
        // Items cached before teams were kept hold plain logins: they decode as they were.
        let old = try JSONDecoder().decode(
            BrowseItem.self, from: JSONEncoder().encode(pull(#"{"requestedReviewer":{"login":"ann"}}"#))
        )
        #expect(old.requestedReviewers == ["ann"])
    }
}
