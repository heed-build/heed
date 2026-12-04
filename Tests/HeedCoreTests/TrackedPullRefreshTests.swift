import Foundation
@testable import HeedCore
import Testing

/// A PR a session tracks is merged upstream after the last sync: a later sync must flip it, whether the sync's open
/// search lists it or not, and one that cannot be read must say so instead of staying open in silence. A stand-in
/// `gh` answers by what the query asks for, so the tests do not depend on call order (the chunks run concurrently).
@Suite(.scratch)
struct TrackedPullRefreshTests {
    private let mine = Repo(org: "acme", name: "site")
    private let elsewhere = Repo(org: "globex", name: "api")
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private var t1: Date { t0.addingTimeInterval(3600) }

    private struct StandIn {
        let dir: URL
        var path: String { dir.appendingPathComponent("gh").path }

        init() throws {
            dir = try Scratch.folder("heed-refresh-gh")
            let script = dir.appendingPathComponent("gh")
            try """
            #!/bin/sh
            d='\(dir.path)'
            echo x >> "$d/calls"
            case "$*" in
            *"search("*) cat "$d/search.out"; exit 0 ;;
            *"pullRequest(number:"*) n=$(printf '%s' "$*" | grep -o 'pullRequest(number: [0-9]*' | head -1 | grep -o '[0-9]*$')
              [ -f "$d/tracked-$n.out" ] || { echo "HTTP 502" >&2; exit 1; }
              cat "$d/tracked-$n.out"; exit 0 ;;
            *"issueOrPullRequest(number:"*) n=$(printf '%s' "$*" | grep -o 'issueOrPullRequest(number: [0-9]*' | head -1 | grep -o '[0-9]*$')
              [ -f "$d/issues-$n.out" ] || { echo "HTTP 502" >&2; exit 1; }
              cat "$d/issues-$n.out"; exit 0 ;;
            esac
            echo "unscripted: $*" >&2; exit 99
            """.write(to: script, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        }

        func answer(_ name: String, _ json: String) throws {
            try json.write(to: dir.appendingPathComponent("\(name).out"), atomically: true, encoding: .utf8)
        }

        var calls: Int {
            ((try? String(contentsOf: dir.appendingPathComponent("calls"), encoding: .utf8)) ?? "")
                .split(separator: "\n").count
        }
    }

    private func node(_ repo: Repo, _ number: Int, state: String) -> String {
        """
        {"number":\(number),"title":"t\(number)","url":"https://github.com/\(repo.slug)/pull/\(number)",
        "isDraft":false,"state":"\(state)","headRefName":"b\(number)","updatedAt":"2026-12-01T00:00:00Z",
        "repository":{"nameWithOwner":"\(repo.slug)"},"reviewDecision":"APPROVED",
        "reviewThreads":{"nodes":[]},"commits":{"nodes":[]}}
        """
    }

    /// The answer of a tracked query: `nodes` by alias position, null where the PR is not answered for.
    private func tracked(_ nodes: [String?]) -> String {
        let fields = nodes.enumerated().map { "\"p\($0.offset)\":{\"pullRequest\":\($0.element ?? "null")}" }
        return "{\"data\":{\"rateLimit\":{\"cost\":1,\"remaining\":4000},\(fields.joined(separator: ","))}}"
    }

    private func search(_ nodes: [String]) -> String {
        "{\"data\":{\"rateLimit\":{\"cost\":1,\"remaining\":4000},\"search\":{\"issueCount\":\(nodes.count),\"nodes\":[\(nodes.joined(separator: ","))]}}}"
    }

    private func open(_ repo: Repo, _ number: Int) -> PullRequest {
        PullRequest(
            ref: PullRef(repo: repo, number: number), title: "t\(number)", url: "", state: .open, isDraft: false,
            headBranch: "b\(number)", review: .approved, checks: CheckSummary(), unresolvedThreads: 0, updatedAt: t0
        )
    }

    private func sync(
        _ gh: StandIn, tracked refs: [PullRef], previous: GitHubState, at now: Date
    ) async throws -> GitHubState {
        try await GitHub.$executable.withValue(gh.path) {
            try await GitHub.sync(
                parts: [.pulls], tracked: refs, previous: previous, now: now, caller: "test"
            )
        }
    }

    @Test func aTrackedPRMergedAfterTheLastSyncFlipsOnTheNext() async throws {
        let gh = try StandIn()
        let ref = PullRef(repo: mine, number: 252)
        var previous = GitHubState(viewer: "me", pulls: [open(mine, 252)], syncedAt: t0, status: .ok)
        previous.pullSyncedAt[ref.description] = t0
        // The open search no longer lists it; the tracked query knows it merged.
        try gh.answer("search", search([]))
        try gh.answer("tracked-252", tracked([node(mine, 252, state: "MERGED")]))
        let state = try await sync(gh, tracked: [ref], previous: previous, at: t1)
        #expect(state.pull(ref)?.state == .merged)
        #expect(state.syncedAt(of: ref) == t1)
        #expect(state.status == .ok)
    }

    @Test func aPROutsideTheSearchScopeFlipsToo() async throws {
        let gh = try StandIn()
        let inScope = PullRef(repo: mine, number: 7)
        let outside = PullRef(repo: elsewhere, number: 41)
        let previous = GitHubState(
            viewer: "me", pulls: [open(mine, 7), open(elsewhere, 41)], syncedAt: t0, status: .ok
        )
        try gh.answer("search", search([node(mine, 7, state: "OPEN")]))
        try gh.answer("tracked-41", tracked([node(elsewhere, 41, state: "CLOSED")]))
        let state = try await sync(gh, tracked: [inScope, outside], previous: previous, at: t1)
        #expect(state.pull(inScope)?.state == .open)
        #expect(state.pull(outside)?.state == .closed)
        #expect(state.syncedAt(of: inScope) == t1)
        #expect(state.syncedAt(of: outside) == t1)
    }

    @Test func manyTrackedPRsAreAskedForInChunksSoOneFailureDoesNotKeepAllOfThemOpen() async throws {
        let gh = try StandIn()
        let numbers = Array(100 ..< 125)
        let refs = numbers.map { PullRef(repo: mine, number: $0) }
        let previous = GitHubState(
            viewer: "me", pulls: numbers.map { open(mine, $0) }, syncedAt: t0, status: .ok
        )
        try gh.answer("search", search([]))
        // Chunks of ten: 100-109 and 120-124 answer, 110-119 fails (a 502, a timeout).
        try gh.answer("tracked-100", tracked((100 ..< 110).map { node(mine, $0, state: "MERGED") }))
        try gh.answer("tracked-120", tracked((120 ..< 125).map { node(mine, $0, state: "MERGED") }))
        let state = try await sync(gh, tracked: refs, previous: previous, at: t1)
        #expect(refs[0 ..< 10].allSatisfy { state.pull($0)?.state == .merged })
        #expect(refs[20...].allSatisfy { state.pull($0)?.state == .merged })
        // The failed chunk keeps what was last read, says when that was, and the sync says it did not read them.
        #expect(refs[10 ..< 20].allSatisfy { state.pull($0)?.state == .open })
        #expect(refs[10 ..< 20].allSatisfy { state.syncedAt(of: $0) == nil })
        #expect(refs[0 ..< 10].allSatisfy { state.syncedAt(of: $0) == t1 })
        guard case let .partial(_, note) = state.status else {
            Issue.record("a sync that could not read ten tracked PRs said \(state.status)")
            return
        }
        #expect(note.contains("10 tracked PRs not refreshed"))
    }

    @Test func aPRGitHubLeavesOutOfItsAnswerIsNamedNotSilentlyKept() async throws {
        let gh = try StandIn()
        let gone = PullRef(repo: elsewhere, number: 5)
        let previous = GitHubState(viewer: "me", pulls: [open(elsewhere, 5)], syncedAt: t0, status: .ok)
        try gh.answer("search", search([]))
        try gh.answer("tracked-5", tracked([nil]))
        let state = try await sync(gh, tracked: [gone], previous: previous, at: t1)
        #expect(state.pull(gone)?.state == .open)
        #expect(state.syncedAt(of: gone) == nil)
        guard case let .partial = state.status else {
            Issue.record("said \(state.status)")
            return
        }
    }

    @Test func anIssueClosedUpstreamIsReadEvenPastTheFiftiethLink() async throws {
        let gh = try StandIn()
        let refs = (1 ... 60).map { IssueRef(repo: mine, number: $0) }
        func issue(_ closed: Bool) -> String {
            """
            {"__typename":"Issue","title":"i","state":"\(closed ? "CLOSED" : "OPEN")","bodyText":"",
            "updatedAt":"2026-12-01T00:00:00Z","author":{"login":"a"},"labels":{"nodes":[]}}
            """
        }
        func answer(_ range: ClosedRange<Int>) -> String {
            let fields = range.enumerated().map {
                "\"i\($0.offset)\":{\"issueOrPullRequest\":\(issue($0.element >= 55))}"
            }
            return "{\"data\":{\"rateLimit\":{\"cost\":1,\"remaining\":4000},\(fields.joined(separator: ","))}}"
        }
        try gh.answer("issues-1", answer(1 ... 50))
        try gh.answer("issues-51", answer(51 ... 60))
        let infos = try await GitHub.$executable.withValue(gh.path) {
            try await GitHub.issueInfo(refs, caller: "test")
        }
        #expect(infos.count == 60)
        #expect(infos[refs[0]]?.closed == false)
        #expect(infos[refs[59]]?.closed == true)
        #expect(infos[refs[54]]?.closed == true)
    }

    @Test func staleOpenTrackedPRsAreTheOnesNoSyncHasReadLately() {
        var session = Session(
            id: "s", title: "Work", repos: [mine], branch: "b", agent: "claude", state: .init(.working),
            lastActivity: t0, createdAt: t0
        )
        let fresh = PullRef(repo: mine, number: 1), old = PullRef(repo: mine, number: 2)
        let never = PullRef(repo: mine, number: 3), merged = PullRef(repo: mine, number: 4)
        for ref in [fresh, old, never, merged] {
            _ = session.track(ref, because: "test", at: t0)
        }
        var mergedPull = open(mine, 4)
        mergedPull.state = .merged
        var github = GitHubState(
            viewer: "me", pulls: [open(mine, 1), open(mine, 2), open(mine, 3), mergedPull], syncedAt: t1, status: .ok
        )
        github.pullSyncedAt[fresh.description] = t1
        github.pullSyncedAt[old.description] = t0
        github.pullSyncedAt[merged.description] = t0
        let stale = PullTracking.stale(sessions: [session], github: github, now: t1, age: 600)
        #expect(Set(stale) == [old, never])
        #expect(PullTracking.stale(sessions: [session], github: github, now: t1, age: 600, skip: [old]) == [never])
    }

    @Test func whenEachPRWasReadIsPartOfTheStampNotTheData() throws {
        var a = GitHubState(viewer: "me", pulls: [open(mine, 1)], syncedAt: t0, status: .ok)
        a.pullSyncedAt["acme/site#1"] = t0
        var b = a
        b.syncedAt = t1
        b.pullSyncedAt["acme/site#1"] = t1
        #expect(b.sameData(as: a))
        // An older cache has no such key.
        var json = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(a)) as? [String: Any]
        )
        json["pullSyncedAt"] = nil
        let old = try JSONDecoder().decode(GitHubState.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.pullSyncedAt.isEmpty)
        // A detail read after the sync's stamp keeps its later time through `freshened`.
        var detailRead = a
        detailRead.pullSyncedAt["acme/site#1"] = t1.addingTimeInterval(5)
        let stamp = GitHubSyncStamp(syncedAt: t1, pullSyncedAt: ["acme/site#1": t1])
        #expect(detailRead.freshened(by: stamp).pullSyncedAt["acme/site#1"] == t1.addingTimeInterval(5))
    }
}
