import Foundation
@testable import HeedCore
import Testing

/// A pull request's head is fetched from the remote that is the pull request's repo: `origin` unless the checkout is a
/// fork, then its `upstream`. Real git, two bare remotes: the upstream (`globex/api`, where the pull request is) and
/// the fork (`ann/api`, the clone's origin), which has no `refs/pull/7/head`.
@Suite(.scratch)
struct PullRemoteTests {
    private let upstream = Repo(org: "globex", name: "api")
    private let fork = Repo(org: "ann", name: "api")

    private func git(_ path: String, _ args: [String]) async throws -> String {
        try await ProcessRunner.output(
            "git", ["-C", path, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false"]
                + args,
            caller: "test"
        )
    }

    private struct World {
        var base: String
        var record: RepoRecord
        var head: String
    }

    /// `base/globex/api.git` holds `refs/pull/7/head`; `base/ann/api.git` is a bare fork without it; the clone's
    /// origin is the fork, and `addUpstream` adds the upstream as a remote of the clone.
    private func world(addUpstream: Bool) async throws -> World {
        let base = try Scratch.folder("heed-pull-remote").resolvingSymlinksInPath().path
        for bare in ["globex/api.git", "ann/api.git"] {
            try FileManager.default.createDirectory(atPath: base + "/" + bare, withIntermediateDirectories: true)
            _ = try await ProcessRunner.output(
                "git", ["init", "-q", "--bare", "-b", "main", base + "/" + bare], caller: "test"
            )
        }
        let seed = base + "/seed"
        _ = try await ProcessRunner.output("git", ["init", "-q", "-b", "main", seed], caller: "test")
        try "one\n".write(toFile: seed + "/a.txt", atomically: true, encoding: .utf8)
        _ = try await git(seed, ["add", "."])
        _ = try await git(seed, ["commit", "-q", "-m", "init"])
        _ = try await git(seed, ["push", "-q", base + "/ann/api.git", "main"])
        try "two\n".write(toFile: seed + "/a.txt", atomically: true, encoding: .utf8)
        _ = try await git(seed, ["commit", "-q", "-am", "the pull request"])
        _ = try await git(seed, ["push", "-q", base + "/globex/api.git", "HEAD:refs/pull/7/head"])
        let head = try await git(seed, ["rev-parse", "HEAD"]).trimmingCharacters(in: .whitespacesAndNewlines)
        let clone = base + "/clone"
        _ = try await ProcessRunner.output(
            "git",
            ["clone", "-q", "file://" + base + "/ann/api.git", clone],
            caller: "test"
        )
        if addUpstream { _ = try await git(clone, ["remote", "add", "upstream", "file://" + base + "/globex/api.git"]) }
        return World(base: base, record: RepoRecord(repo: fork, path: clone, defaultBranch: "main"), head: head)
    }

    @Test func aForksCloneFetchesThePullRequestFromTheRemoteThatOwnsIt() async throws {
        let world = try await world(addUpstream: true)
        let remotes = await Git.remotes(at: world.record.path).map(\.name).sorted()
        #expect(remotes == ["origin", "upstream"])
        #expect(try await Git.pullRemote(for: upstream, in: world.record) == "upstream")
        #expect(try await Git.pullRemote(for: fork, in: world.record) == "origin")
        #expect(try await Git.pullRemote(for: nil, in: world.record) == "origin")

        let path = try await Git.addPullWorktree(
            world.record, path: world.base + "/wt/pr-7", number: 7, runBranch: "heed/browse/pr-7-aaaaaa",
            pullRepo: upstream
        )
        let at = try await git(path, ["rev-parse", "HEAD"]).trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(at == world.head)
        #expect(try String(contentsOfFile: path + "/a.txt", encoding: .utf8) == "two\n")
    }

    @Test func withNoRemoteForThePullRequestsRepoItSaysSoAndAddsNothing() async throws {
        let world = try await world(addUpstream: false)
        do {
            _ = try await Git.addPullWorktree(
                world.record, path: world.base + "/wt/pr-7", number: 7, runBranch: "heed/browse/pr-7-bbbbbb",
                pullRepo: upstream
            )
            Issue.record("a fork's origin was asked for a pull request it does not hold")
        } catch {
            #expect("\(error)" == "origin is ann/api, the pull request is in globex/api: add that remote "
                + "(git remote add upstream https://github.com/globex/api.git)")
        }
        let remotes = await Git.remotes(at: world.record.path).map(\.name)
        #expect(remotes == ["origin"])
        #expect(!FileManager.default.fileExists(atPath: world.base + "/wt/pr-7"))
    }

    @Test func theBrowsePlanCarriesThePullRequestsRepo() {
        let item = BrowseItem(
            repo: upstream, number: 7, kind: .pull, title: ExternalText("t", source: .pullTitle, author: .unknown)
        )
        #expect(BrowseWorktree.plan(for: item, defaultBranch: "main", root: "/wt", suffix: "a01b2c")
            .pullRepo == upstream)
        let issue = BrowseItem(
            repo: upstream, number: 7, kind: .issue, title: ExternalText("t", source: .issueTitle, author: .unknown)
        )
        #expect(BrowseWorktree.plan(for: issue, defaultBranch: "main", root: "/wt", suffix: "a01b2c").pullRepo == nil)
    }
}
