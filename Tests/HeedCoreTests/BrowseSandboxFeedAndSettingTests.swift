import Foundation
@testable import HeedCore
import Testing

/// The sandbox as the reader and the config file show it: the line for what it blocked, and `[browse] sandbox`.
struct BrowseSandboxFeedAndSettingTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)

    private func run(failing output: String, command: String = "cat ~/.ssh/config") -> BrowseRun {
        let item = BrowseItem(
            repo: Repo(org: "acme", name: "docs-toolkit"), number: 7, kind: .issue,
            title: ExternalText("t", source: .issueTitle, author: .unknown), author: "mara"
        )
        var run = BrowseRun(
            item: item, verb: .chat, agent: "claude", adapter: "x", name: "n", branch: "b", worktree: "/w",
            phase: .working, startedAt: now, cap: 0
        )
        run.apply(
            .toolCall(ACPToolCall(id: "1", title: command, kind: .execute, status: .inProgress, command: command)),
            at: now
        )
        run.apply(.toolCallUpdate(ACPToolCall(id: "1", status: .failed, content: [.text(output)])), at: now)
        return run
    }

    @Test func aToolTheSandboxStoppedIsBlockedByTheSandbox() throws {
        let run = run(failing: "cat: /Users/you/.ssh/config: Operation not permitted")
        let lines = BrowseFeed.lines(run.story.feed, sandboxed: true)
        let line = try #require(lines.first)
        #expect(line.kind == .blocked)
        #expect(line.text == "Blocked by the sandbox: cat ~/.ssh/config")
        #expect(line.detail == "cat: /Users/you/.ssh/config: Operation not permitted")
        #expect(!line.warns)
    }

    @Test func theSameFailureOutsideTheSandboxIsOnlyAFailedCommand() throws {
        let run = run(failing: "cat: /Users/you/.ssh/config: Operation not permitted")
        let line = try #require(BrowseFeed.lines(run.story.feed, sandboxed: false).first)
        #expect(line.kind == .ran && line.failed)
    }

    @Test func aFailureThatIsNotTheSandboxIsNotBlamedOnIt() throws {
        let run = run(failing: "cat: nofile: No such file or directory", command: "cat nofile")
        let line = try #require(BrowseFeed.lines(run.story.feed, sandboxed: true).first)
        #expect(line.kind == .ran)
    }

    @Test func heedsOwnRefusalStaysARefusal() {
        var run = run(failing: "User refused permission to run tool")
        run.refused("git push --force", why: "no force-push", at: now)
        let kinds = BrowseFeed.lines(run.story.feed, sandboxed: true).map(\.kind)
        #expect(!kinds.contains(.blocked))
        #expect(kinds.contains(.refused))
    }

    @Test func aHostTheProxyRefusedIsANoteThatShowsAsBlocked() throws {
        var run = run(failing: "x")
        run.note(BrowseFeed.blockedPrefix + "registry.npmjs.org:443 is not on this run's list of hosts", at: now)
        let line = try #require(BrowseFeed.lines(run.story.feed, sandboxed: true).last)
        #expect(line.kind == .blocked)
        #expect(line.text.hasSuffix("is not on this run's list of hosts"))
    }

    @Test func theSettingIsReadAndRefusesOtherValues() {
        #expect(BrowseSettings().sandbox == .chatAndExternal, "Chat and external runs are the default")
        #expect(HeedConfig.default.browse.sandbox == .chatAndExternal)
        for (text, expected) in [
            ("on", BrowseSandbox.Setting.on),
            ("chat-and-external", .chatAndExternal),
            ("off", .off),
        ] {
            let (config, problems) = ConfigLoader.decode("[browse]\nsandbox = \"\(text)\"\n")
            #expect(problems.isEmpty && config?.browse.sandbox == expected, "\(text)")
        }
        let (fallback, bad) = ConfigLoader.decode("[browse]\nsandbox = \"maybe\"\n")
        #expect(bad.contains { $0.path == "browse.sandbox" })
        #expect(fallback?.browse.sandbox == .chatAndExternal, "a wrong value never turns the sandbox off")
        let (kept, notText) = ConfigLoader.decode("[browse]\nsandbox = false\n")
        #expect(notText.contains { $0.path == "browse.sandbox" } || kept?.browse.sandbox == .chatAndExternal)
        #expect(kept?.browse.sandbox == .chatAndExternal, "a boolean never turns the sandbox off")
    }

    @Test func theCatalogHasTheSettingWithTheNextMinor() {
        let entry = SettingsCatalog.entries.first { $0.key == ["browse", "sandbox"] }
        #expect(entry?.since == "0.55.0")
    }
}
