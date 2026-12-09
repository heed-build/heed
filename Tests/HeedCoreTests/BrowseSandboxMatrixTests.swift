import Foundation
@testable import HeedCore
import Testing

/// Which runs start in the OS sandbox, and with what access: the table in `BrowseSandbox` and docs/github/browse.md.
struct BrowseSandboxMatrixTests {
    struct Row: Sendable, CustomTestStringConvertible {
        var setting: BrowseSandbox.Setting
        var verb: BrowseVerb
        var external: Bool
        var required: Bool
        var testDescription: String { "\(setting.rawValue) \(verb.rawValue) external=\(external)" }
    }

    static let table: [Row] = {
        var rows: [Row] = []
        let verbs = BrowseVerb.allCases
        for verb in verbs {
            // An external contributor's item is held to the sandbox under every setting.
            for setting in BrowseSandbox.Setting.allCases {
                rows.append(Row(setting: setting, verb: verb, external: true, required: true))
            }
            rows.append(Row(setting: .on, verb: verb, external: false, required: true))
            rows.append(Row(setting: .chatAndExternal, verb: verb, external: false, required: verb == .chat))
            rows.append(Row(setting: .off, verb: verb, external: false, required: false))
        }
        return rows
    }()

    @Test(arguments: table)
    func theMatrix(_ row: Row) {
        #expect(BrowseSandbox.required(row.setting, verb: row.verb, external: row.external) == row.required)
    }

    @Test func theStandardSettingIsChatAndExternal() {
        #expect(BrowseSandbox.Setting.standard == .chatAndExternal)
        #expect(BrowseSandbox.Setting("chat-and-external") == .chatAndExternal)
        #expect(BrowseSandbox.Setting("ON") == .on)
        #expect(BrowseSandbox.Setting("nope") == nil)
    }

    @Test func accessFollowsTrustAndVerb() {
        #expect(BrowseSandbox.access(verb: .chat, trusted: true) == .readOnly)
        #expect(BrowseSandbox.access(verb: .chat, trusted: false) == .readOnly)
        #expect(BrowseSandbox.access(verb: .review, trusted: true) == .build)
        #expect(BrowseSandbox.access(verb: .fix, trusted: true) == .write)
        #expect(BrowseSandbox.access(verb: .implement, trusted: true) == .write)
        // An untrusted author's run never gets more than a read, whatever verb is asked.
        for verb in BrowseVerb.allCases {
            #expect(BrowseSandbox.access(verb: verb, trusted: false) == .readOnly)
        }
    }

    @Test func aChatReachesTheModelOnly() {
        let chat = BrowseSandbox.hosts(for: .readOnly, environment: [:])
        #expect(chat.contains("api.anthropic.com"))
        #expect(!chat.contains { $0.contains("github") }, "\(chat)")
        #expect(!chat.contains("registry.npmjs.org"))
        let write = BrowseSandbox.hosts(for: .write, environment: [:])
        #expect(write.contains("github.com:22") && write.contains("api.github.com") && write
            .contains("registry.npmjs.org"))
    }

    @Test func aModelBaseUrlIsAddedWithItsPort() {
        let hosts = BrowseSandbox.hosts(
            for: .readOnly,
            environment: ["ANTHROPIC_BASE_URL": "https://llm.example.com:8443/v1"]
        )
        #expect(hosts.contains("llm.example.com:8443"))
    }

    @Test func onlyClaudeCanBeSandboxed() {
        #expect(BrowseSandbox.supports(agent: "claude"))
        for other in ["codex", "opencode", "gemini"] {
            #expect(!BrowseSandbox.supports(agent: other))
        }
    }

    @Test func aRunThatNeedsTheSandboxAndCannotHaveItDoesNotStart() async {
        let run = BrowseSandbox.Run(
            id: "t", agent: "codex", executable: "/usr/bin/true", arguments: [], worktree: "/tmp", branch: "b",
            verb: .chat, trusted: false, environment: [:], folder: "/tmp/x"
        )
        await #expect(throws: BrowseSandbox.Unavailable.self) { _ = try await BrowseSandbox.prepare(run) }
        var npx = run
        npx.agent = "claude"
        npx.executable = "/usr/local/bin/npx"
        do { _ = try await BrowseSandbox.prepare(npx); Issue.record("npx was accepted")
        } catch let error as BrowseSandbox.Unavailable {
            #expect(error.why.contains("npm install -g"), "\(error)")
        } catch { Issue.record("\(error)") }
    }
}
