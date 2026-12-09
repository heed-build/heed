import Foundation
@testable import HeedCore
import Testing

/// What Browse says when GitHub answers a search with nothing, or with less than it holds, because of who the token is
/// (SAML enforcement, an IP allow list), instead of drawing an empty list.
@Suite(.scratch)
struct BrowseNoticeTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)

    /// What `gh repo list elastic` printed for a token not authorised for that SAML org (gh 2.96.0, the authorisation
    /// request scrubbed).
    static let samlMessage = """
    GraphQL: Resource protected by organization SAML enforcement. You must grant your OAuth token access to this \
    organization. (repositoryOwner.repositories)
    Authorize in your web browser:  https://github.com/orgs/elastic/sso?authorization_request=AAB34XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX

    """

    static let authorizeURL = "https://github.com/orgs/elastic/sso?authorization_request=AAB34XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX"

    private let empty = """
    {"data":{"rateLimit":{"cost":1,"remaining":4000},"search":{"issueCount":0,
    "pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}}
    """

    private var checkouts: BrowseCheckouts {
        BrowseCheckouts(records: [RepoRecord(repo: Repo(org: "elastic", name: "kibana"), path: "/x/kibana")])
    }

    private func search(_ gh: ScriptedGh, probe: BrowseSAMLProbe = BrowseSAMLProbe()) async throws -> BrowseFetch
        .Result
    {
        try await GitHub.$executable.withValue(gh.path) {
            try await BrowseFetch.search(
                BrowseQuery(scope: .org("elastic"), tokens: [.state(.open)]), maxAgeDays: 0, now: now,
                checkouts: checkouts, memory: BrowseFetchMemory(), probe: probe, sleep: { _ in }
            )
        }
    }

    // MARK: Parsing gh's message

    @Test func ghsSamlMessageParsesToTheOrgAndTheAuthorizeAddress() {
        #expect(BrowseNotice.saml(in: Self.samlMessage, org: "elastic")
            == .samlRequired(org: "elastic", url: Self.authorizeURL))
    }

    @Test func aMessageWithoutTheAddressStillNamesTheOrg() {
        let said = "gh: Resource protected by organization SAML enforcement. You must grant your OAuth token access. (HTTP 403)"
        #expect(BrowseNotice.saml(in: said, org: "elastic") == .samlRequired(org: "elastic", url: nil))
        #expect(BrowseNotice.samlRequired(org: "elastic", url: nil).text.hasPrefix("elastic needs SAML authorization"))
    }

    @Test func otherMessagesAreNotSaml() {
        #expect(BrowseNotice.saml(in: "gh: HTTP 404: Not Found", org: "elastic") == nil)
        #expect(BrowseNotice.saml(in: "", org: "elastic") == nil)
    }

    @Test func theNoticeTextCarriesTheAddress() {
        let text = BrowseNotice.samlRequired(org: "elastic", url: Self.authorizeURL).text
        #expect(text == "elastic needs SAML authorization for this token. Authorize it: \(Self.authorizeURL)")
    }

    // MARK: The silent zero

    @Test func anEmptySearchOfAnOrgGitHubWontLetTheTokenReadSaysSoInsteadOfBeingEmpty() async throws {
        let gh = try ScriptedGh(rules: [
            .init(match: "repo list elastic", stderr: Self.samlMessage, code: 1),
            .init(match: "api graphql", stdout: empty),
        ])
        let result = try await search(gh)
        #expect(result.items.isEmpty && result.total == 0)
        #expect(result.notices == [.samlRequired(org: "elastic", url: Self.authorizeURL)])
    }

    @Test func theProbeIsAskedOncePerOrgForFiveMinutes() async throws {
        let gh = try ScriptedGh(rules: [
            .init(match: "repo list elastic", stderr: Self.samlMessage, code: 1),
            .init(match: "api graphql", stdout: empty),
        ])
        let probe = BrowseSAMLProbe()
        _ = try await search(gh, probe: probe)
        let again = try await search(gh, probe: probe)
        #expect(gh.count("repo list elastic") == 1)
        #expect(again.notices.count == 1)
    }

    @Test func aGenuinelyEmptyOrgIsEmptyWithNoNotice() async throws {
        let gh = try ScriptedGh(rules: [
            .init(match: "repo list elastic", stdout: "[]"),
            .init(match: "api graphql", stdout: empty),
        ])
        let result = try await search(gh)
        #expect(result.notices.isEmpty && gh.count("repo list elastic") == 1)
    }

    @Test func aSearchThatFoundThingsNeverProbes() async throws {
        let one = """
        {"data":{"rateLimit":{"cost":1,"remaining":4000},"search":{"issueCount":1,
        "pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"number":1,"title":"t",
        "url":"https://github.com/elastic/kibana/issues/1","state":"OPEN","createdAt":"2026-01-01T00:00:00Z",
        "updatedAt":"2026-01-02T00:00:00Z","repository":{"nameWithOwner":"elastic/kibana"},
        "labels":{"nodes":[]},"assignees":{"nodes":[]},"comments":{"totalCount":0}}]}}}
        """
        let gh = try ScriptedGh(rules: [.init(match: "api graphql", stdout: one)])
        let result = try await search(gh)
        #expect(result.items.count == 1 && gh.count("repo list") == 0)
    }

    // MARK: Withheld items, by why

    @Test func itemsWithheldByAnIPAllowListAreCountedAndNamedApartFromSaml() async throws {
        let answer = """
        {"data":{"rateLimit":{"cost":1,"remaining":4000},"search":{"issueCount":3,
        "pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[null,null,null]}},
        "errors":[{"extensions":{"saml_failure":true}},{"extensions":{"ip_allow_list_failure":true}},
        {"extensions":{"ip_allow_list_failure":true}},{"message":"other"}]}
        """
        let gh = try ScriptedGh(rules: [.init(match: "api graphql", stdout: answer, code: 1)])
        let result = try await search(gh)
        #expect(result.hidden == 3 && result.hiddenByIPAllowList == 2)
        #expect(result.notices == [.withheld(saml: 1, ipAllowList: 2)])
        let text = BrowseNotice.withheld(saml: 1, ipAllowList: 2).text
        #expect(text.contains("1 item hidden by SAML") && text.contains("2 items hidden by an IP allow list"))
    }

    @Test func theCallLogCountsBothKindsAsHidden() throws {
        let json = try #require(JSONSerialization.jsonObject(with: Data("""
        {"errors":[{"extensions":{"saml_failure":true}},{"extensions":{"ip_allow_list_failure":true}}]}
        """.utf8)) as? [String: Any])
        #expect(GitHub.hiddenCount(json) == 2)
    }

    // MARK: The org view

    @Test func theOrgViewShowsGhsOwnWordsAndTheSamlNotice() async throws {
        let saml = try ScriptedGh(rules: [.init(match: "repo list elastic", stderr: Self.samlMessage, code: 1)])
        let blocked = await GitHub.$executable.withValue(saml.path) {
            await BrowseFetch.orgReposAnswer(owner: "elastic", sleep: { _ in })
        }
        #expect(blocked.repos == nil)
        #expect(blocked.notice == .samlRequired(org: "elastic", url: Self.authorizeURL))
        #expect(blocked.problem == blocked.notice?.text)

        let gone = try ScriptedGh(rules: [.init(
            match: "repo list globex",
            stderr: "gh: HTTP 404: Not Found\nmore",
            code: 1
        )])
        let missing = await GitHub.$executable.withValue(gone.path) {
            await BrowseFetch.orgReposAnswer(owner: "globex", sleep: { _ in })
        }
        #expect(missing.problem == "gh could not list globex's repos: gh: HTTP 404: Not Found")
    }

    // MARK: The rate limit

    private func answer(remaining: Int) -> String {
        """
        {"data":{"rateLimit":{"cost":1,"remaining":\(remaining)},"search":{"issueCount":0,
        "pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}}
        """
    }

    @Test func aNearlySpentAllowanceIsSaidOnceWithWhenItRefills() async throws {
        let reset = Int(now.timeIntervalSince1970) + 3600
        let gh = try ScriptedGh(rules: [
            .init(match: "api rate_limit", stdout: "\(reset)\n"),
            .init(match: "repo list", stdout: "[]"),
            .init(match: "api graphql", stdout: answer(remaining: 42)),
        ])
        let limit = GitHubRateLimit()
        let result = try await GitHub.$executable.withValue(gh.path) {
            try await BrowseFetch.search(
                BrowseQuery(scope: .org("elastic"), tokens: [.state(.open)]), maxAgeDays: 0, now: now,
                checkouts: checkouts, memory: BrowseFetchMemory(), probe: BrowseSAMLProbe(), rateLimit: limit,
                sleep: { _ in }
            )
        }
        let low = try #require(result.notices.first)
        #expect(low == .rateLimit(resetsAt: Date(timeIntervalSince1970: TimeInterval(reset))))
        #expect(low
            .text ==
            "GitHub rate limit nearly used: resets at \(BrowseNotice.clock(Date(timeIntervalSince1970: TimeInterval(reset))))")
        #expect(result.notices.count == 1)
        // Asked for the reset once, not on every answer; and gone once it has refilled.
        _ = try await GitHub.$executable.withValue(gh.path) {
            try await BrowseFetch.search(
                BrowseQuery(scope: .org("elastic"), tokens: [.state(.open)]), maxAgeDays: 0, now: now,
                checkouts: checkouts, memory: BrowseFetchMemory(), probe: BrowseSAMLProbe(), rateLimit: limit,
                sleep: { _ in }
            )
        }
        #expect(gh.count("api rate_limit") == 1)
        #expect(limit.notice(now: now.addingTimeInterval(3601)) == nil)
    }

    @Test func aHealthyAllowanceSaysNothing() async throws {
        let gh = try ScriptedGh(rules: [
            .init(match: "repo list", stdout: "[]"), .init(match: "api graphql", stdout: answer(remaining: 4000)),
        ])
        let result = try await GitHub.$executable.withValue(gh.path) {
            try await BrowseFetch.search(
                BrowseQuery(scope: .org("elastic"), tokens: [.state(.open)]), maxAgeDays: 0, now: now,
                checkouts: checkouts, memory: BrowseFetchMemory(), probe: BrowseSAMLProbe(),
                rateLimit: GitHubRateLimit(), sleep: { _ in }
            )
        }
        #expect(result.notices.isEmpty && gh.count("rate_limit") == 0)
    }
}
