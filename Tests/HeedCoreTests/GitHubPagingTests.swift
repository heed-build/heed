import Foundation
@testable import HeedCore
import Testing

/// Lists GitHub answers a page at a time: the account's orgs (30 a page) and the mirror's issues and comments (100).
@Suite(.scratch)
struct GitHubPagingTests {
    private func issues(_ count: Int, from first: Int = 1) -> String {
        "[" + (first ..< first + count).map {
            #"{"number":\#($0),"id":\#($0),"title":"t","state":"open","updated_at":"2026-01-01T00:00:00Z"}"#
        }.joined(separator: ",") + "]"
    }

    @Test func theOrgListFollowsEveryPage() async throws {
        // gh joins the pages' jq output, so 45 orgs arrive as 45 lines (the first page held only 30).
        let names = (1 ... 45).map { "org-\($0)" }
        let gh = try ScriptedGh(rules: [.init(match: "api user/orgs", stdout: names.joined(separator: "\n") + "\n")])
        let orgs = await GitHub.$executable.withValue(gh.path) { await GitHub.orgs(caller: "t") }
        #expect(orgs == names)
        #expect(gh.calls.first?.contains("--paginate") == true)
    }

    @Test func theMirrorReadsASecondPageOfUpdatedIssues() async throws {
        let gh = try ScriptedGh(rules: [
            .init(match: "page=2", stdout: issues(30, from: 101)),
            .init(match: "page=1", stdout: issues(100)),
        ])
        let found = try await GitHub.$executable.withValue(gh.path) {
            try await GitHubMirror().updated(repo: "globex/api", since: Date(timeIntervalSince1970: 0))
        }
        #expect(found.count == 130 && found.last?.number == 130)
        #expect(gh.calls.count == 2)
    }

    @Test func aShortFirstPageIsOneCall() async throws {
        let gh = try ScriptedGh(rules: [.init(match: "api", stdout: issues(3))])
        let found = try await GitHub.$executable.withValue(gh.path) {
            try await GitHubMirror().updated(repo: "globex/api", since: Date(timeIntervalSince1970: 0))
        }
        #expect(found.count == 3 && gh.calls.count == 1)
    }

    @Test func commentsArePagedToo() async throws {
        func comments(_ count: Int, from first: Int) -> String {
            "[" + (first ..< first + count).map {
                #"{"id":\#($0),"user":{"login":"ann"},"body":"b","created_at":"2026-01-01T00:00:00Z"}"#
            }.joined(separator: ",") + "]"
        }
        let gh = try ScriptedGh(rules: [
            .init(match: "page=2", stdout: comments(5, from: 101)),
            .init(match: "page=1", stdout: comments(100, from: 1)),
        ])
        let found = try await GitHub.$executable.withValue(gh.path) {
            try await GitHubMirror().comments(repo: "globex/api", number: 1, since: nil)
        }
        #expect(found.count == 105)
    }

    @Test func aReadStopsAtTenPagesAndTheCallLogSaysSo() async throws {
        let gh = try ScriptedGh(rules: [.init(match: "api", stdout: issues(100))])
        let log = try CallLog(
            store: CallStore(path: Scratch.folder("heed-paging-log").appendingPathComponent("log.sqlite").path),
            delay: .seconds(60)
        )
        let found = try await CallLog.$current.withValue(log) {
            try await GitHub.$executable.withValue(gh.path) {
                try await GitHubMirror().updated(repo: "globex/api", since: Date(timeIntervalSince1970: 0))
            }
        }
        #expect(found.count == 100 * GitHubMirror.pageCap && gh.calls.count == GitHubMirror.pageCap)
        await log.flush()
        let capped = try await log.store.calls().filter { $0.operation == "GET issues (capped)" }
        #expect(capped.count == 1 && capped.first?.failed == true)
        #expect(capped.first?.stderr?.contains("capped") == true)
    }
}
