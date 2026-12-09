import Foundation
@testable import HeedCore
import Testing

/// The sandbox profile as text: what it denies by default, what each access mode allows, and that nothing a repository
/// or an org can name gets into it as syntax.
struct OSSandboxProfileTests {
    static func request(
        _ access: OSSandbox.Access, worktree: String = "/work/wt/heed/issue-12-4f9c2e", port: Int = 51234
    ) -> OSSandbox.Request {
        OSSandbox.Request(
            access: access, worktree: worktree, gitCommonDir: "/work/repo/.git",
            gitAdminDir: "/work/repo/.git/worktrees/issue-12-4f9c2e", branches: ["heed/browse/issue-12-4f9c2e"],
            home: "/Users/you", runDir: "/private/var/folders/xx/T/heed-browse-abc",
            installRoots: ["/opt/agents/claude-agent-acp"], toolDirs: ["/usr/bin", "/opt/homebrew/bin"],
            developerDir: "/Applications/Xcode.app/Contents/Developer", cacheDirs: ["/Users/you/.nuget"],
            proxyPort: port,
            signing: OSSandbox.Signing(
                agentSocket: "/private/tmp/com.apple.launchd.x/Listeners",
                readableFiles: ["/Users/you/.ssh/id_ed25519.pub", "/Users/you/.ssh/known_hosts"]
            ),
            userGitConfig: true, ghConfig: "/Users/you/.config/gh"
        )
    }

    static func profile(_ access: OSSandbox.Access) throws -> String { try OSSandbox.profile(for: request(access)) }

    // MARK: Whatever the mode

    @Test(arguments: OSSandbox.Access.allCases)
    func everyProfileDeniesByDefaultAndNeverAllowsDefault(_ access: OSSandbox.Access) throws {
        let text = try Self.profile(access)
        let lines = text.split(separator: "\n").map(String.init)
        #expect(lines.first == "(version 1)")
        #expect(lines.contains("(deny default)"))
        #expect(!text.contains("(allow default)"))
        #expect(!text.contains("(allow file-read* file-write*)"))
        #expect(!text.contains("(allow network*)"))
        #expect(!text.contains("(allow network-outbound)"))
        #expect(!text.contains("(remote ip"))
        #expect(!text.contains("\"*:"), "no outbound to any host: \(text)")
    }

    @Test(arguments: OSSandbox.Access.allCases)
    func theOnlyWayOutIsOneLoopbackPort(_ access: OSSandbox.Access) throws {
        let text = try Self.profile(access)
        let outbound = text.split(separator: "\n").filter { $0.contains("network-outbound") && $0.contains("tcp") }
        #expect(outbound.map(String.init) == ["(allow network-outbound (remote tcp \"localhost:51234\"))"])
    }

    @Test(arguments: OSSandbox.Access.allCases)
    func secretsAreNeverNamedInAnAllow(_ access: OSSandbox.Access) throws {
        let text = try Self.profile(access)
        for secret in [
            "/.ssh/id_rsa",
            "/.ssh/id_ed25519\"",
            "/.aws",
            "/.gnupg",
            "/.config\"",
            "/Library/Application Support",
            "/.netrc",
            "/.kube",
        ] {
            #expect(!text.contains(secret), "\(access): \(secret) in the profile")
        }
        // The one thing under .ssh a signing run reads is a public key and known_hosts, by name.
        for line in text.split(separator: "\n") where line.contains("/.ssh") {
            #expect(line.contains(".pub\"") || line.contains("known_hosts"), "\(line)")
            #expect(access == .write)
        }
    }

    @Test(arguments: OSSandbox.Access.allCases)
    func theAgentsOtherSessionsStayClosed(_ access: OSSandbox.Access) throws {
        let text = try Self.profile(access)
        let denied = ["/Users/you/.claude/projects", "/Users/you/.claude/history.jsonl"]
        for path in denied {
            #expect(text.contains("(deny file-read* file-write*\n    (subpath \"\(path)\"") || text.contains(path))
        }
        // Only this run's own project folder is opened after the denial.
        #expect(text.contains("(subpath \"/Users/you/.claude/projects/-work-wt-heed-issue-12-4f9c2e\")"))
        let deny = try #require(text.range(of: "(deny file-read* file-write*"))
        let own = try #require(text.range(of: "/.claude/projects/-work-wt-heed-issue-12-4f9c2e"))
        #expect(deny.lowerBound < own.lowerBound, "the allow for the run's own folder comes after the deny")
    }

    // MARK: What each mode may write

    static func writeRules(_ text: String) -> String {
        // The rules from "Writes" up to the next section.
        guard let start = text.range(of: ";; Writes"), let end = text.range(of: ";; System services") else { return "" }
        return String(text[start.upperBound ..< end.lowerBound])
    }

    @Test func aReadOnlyRunWritesOnlyItsOwnFolder() throws {
        let rules = try Self.writeRules(Self.profile(.readOnly))
        #expect(rules.contains("/private/var/folders/xx/T/heed-browse-abc"))
        for path in ["/work/wt", "/work/repo", "/Users/you/.nuget"] {
            #expect(!rules.contains(path), "\(path)")
        }
        let text = try Self.profile(.readOnly)
        #expect(!text.contains("(subpath \"/work/wt/heed/issue-12-4f9c2e\")\n") || !rules.contains("issue-12"))
        // And it cannot run what the worktree holds.
        let exec = try #require(text.range(of: "(allow process-exec*"))
        let execRule = text[exec.lowerBound...].prefix(while: { $0 != ")" || true }).prefix(400)
        #expect(!execRule.contains("/work/wt"))
    }

    @Test func aBuildRunWritesTheWorktreeButNothingInGit() throws {
        let rules = try Self.writeRules(Self.profile(.build))
        #expect(rules.contains("(subpath \"/work/wt/heed/issue-12-4f9c2e\")"))
        #expect(rules.contains("/Users/you/.nuget"))
        #expect(!rules.contains("/work/repo/.git"))
    }

    @Test func aWriteRunCommitsToItsOwnBranchAndNothingElseInGit() throws {
        let text = try Self.profile(.write)
        let rules = Self.writeRules(text)
        #expect(rules.contains("(subpath \"/work/repo/.git/worktrees/issue-12-4f9c2e\")"))
        #expect(rules.contains("(subpath \"/work/repo/.git/objects\")"))
        #expect(rules.contains("(subpath \"/work/repo/.git/refs/heads/heed/browse/issue-12-4f9c2e\")"))
        for forbidden in ["/.git/hooks", "/.git/config", "/.git\")", "/.git/refs/heads\")", "refs/heads/main"] {
            #expect(!rules.contains(forbidden), "\(forbidden) must not be writable: \(rules)")
        }
        #expect(text.contains("(remote unix-socket (path-literal \"/private/tmp/com.apple.launchd.x/Listeners\"))"))
        #expect(text.contains("(literal \"/Users/you/.gitconfig\")"))
    }

    @Test func onlyAWriteRunHasTheSshAgentAndTheUsersGitConfig() throws {
        for access in [OSSandbox.Access.readOnly, .build] {
            let text = try Self.profile(access)
            #expect(!text.contains("unix-socket (path-literal"), "\(access)")
            #expect(!text.contains(".gitconfig"), "\(access)")
        }
    }

    // MARK: What is checked

    @Test func theUsersGitHubLoginIsReadableOnlyByARunThatIsAllowedToUseIt() throws {
        let reads = try Self.profile(.readOnly)
        let build = try Self.profile(.build)
        let write = try Self.profile(.write)
        #expect(!reads.contains("/.config/gh"))
        #expect(build.contains("(subpath \"/Users/you/.config/gh\")"))
        #expect(write.contains("(subpath \"/Users/you/.config/gh\")"))
    }

    @Test(arguments: [
        "/work/a\nb", "/work/a\"b", "/work/a\\b", "/work/a\u{0}b", "relative/path", "", "/", "/work/a\rb",
        "/work/a\u{7F}b",
    ])
    func aPathThatCouldEndAStringIsRefused(_ path: String) {
        #expect(throws: OSSandbox.Invalid.self) {
            _ = try OSSandbox.profile(for: Self.request(.write, worktree: path))
        }
    }

    @Test func everyInterpolatedPathIsCheckedNotJustTheWorktree() {
        let evil = "/x\") (allow default) (\""
        var request = Self.request(.write)
        request.home = evil
        #expect(throws: OSSandbox.Invalid.self) { _ = try OSSandbox.profile(for: request) }
        request = Self.request(.write)
        request.runDir = evil
        #expect(throws: OSSandbox.Invalid.self) { _ = try OSSandbox.profile(for: request) }
        request = Self.request(.write)
        request.installRoots = [evil]
        #expect(throws: OSSandbox.Invalid.self) { _ = try OSSandbox.profile(for: request) }
        request = Self.request(.write)
        request.toolDirs = [evil]
        #expect(throws: OSSandbox.Invalid.self) { _ = try OSSandbox.profile(for: request) }
        request = Self.request(.write)
        request.gitCommonDir = evil
        #expect(throws: OSSandbox.Invalid.self) { _ = try OSSandbox.profile(for: request) }
        request = Self.request(.write)
        request.gitAdminDir = evil
        #expect(throws: OSSandbox.Invalid.self) { _ = try OSSandbox.profile(for: request) }
        request = Self.request(.write)
        request.signing = OSSandbox.Signing(agentSocket: evil)
        #expect(throws: OSSandbox.Invalid.self) { _ = try OSSandbox.profile(for: request) }
        request = Self.request(.write)
        request.signing = OSSandbox.Signing(readableFiles: [evil])
        #expect(throws: OSSandbox.Invalid.self) { _ = try OSSandbox.profile(for: request) }
        request = Self.request(.write)
        request.cacheDirs = [evil]
        #expect(throws: OSSandbox.Invalid.self) { _ = try OSSandbox.profile(for: request) }
        request = Self.request(.write)
        request.developerDir = evil
        #expect(throws: OSSandbox.Invalid.self) { _ = try OSSandbox.profile(for: request) }
        request = Self.request(.write)
        request.ghConfig = evil
        #expect(throws: OSSandbox.Invalid.self) { _ = try OSSandbox.profile(for: request) }
    }

    @Test(arguments: ["../x", "/abs", "-x", "a b", "a\"b", "a;b", "a\nb", "a)b", ""])
    func aBranchThatIsNotAPlainRefIsRefused(_ branch: String) {
        var request = Self.request(.write)
        request.branches = [branch]
        #expect(throws: OSSandbox.Invalid.self) { _ = try OSSandbox.profile(for: request) }
    }

    @Test(arguments: [0, -1, 65536])
    func aPortThatIsNotAPortIsRefused(_ port: Int) {
        #expect(throws: OSSandbox.Invalid.self) {
            _ = try OSSandbox.profile(for: Self.request(.readOnly, port: port))
        }
    }

    /// Spaces, quotes of the other kind, parentheses, semicolons and unicode are inert inside a profile's string:
    /// they are allowed, and they stay one path.
    @Test(arguments: [
        "/Users/you/My Projects/wt (copy)/issue-1", "/Users/you/it's/a;b", "/Users/you/wt/ünï‑cødé/日本語",
        "/Users/you/a#b/(allow default)",
    ])
    func spacesParenthesesSemicolonsAndUnicodeStayInsideTheirString(_ path: String) throws {
        let text = try OSSandbox.profile(for: Self.request(.build, worktree: path))
        #expect(text.contains("(subpath \"\(path)\")"))
        let defaults = text.split(separator: "\n").filter { $0.contains("(allow default)") && !$0.contains("\"") }
        #expect(defaults.isEmpty, "a path became syntax: \(defaults)")
        // Every line's quotes balance: no path closed its string early.
        for line in text.split(separator: "\n") {
            #expect(line.count(where: { $0 == "\"" }) % 2 == 0, "\(line)")
        }
    }

    @Test func theAgentsProjectFolderIsNamedLikeClaudeNamesIt() {
        #expect(OSSandbox.agentProjectName("/Users/you/code/wt/heed/issue-1") == "-Users-you-code-wt-heed-issue-1")
        #expect(OSSandbox.agentProjectName("/a b/c.d_e") == "-a-b-c-d-e")
    }

    // MARK: A refusal as the kernel logs it

    @Test func aDenialLineIsRead() {
        let line = "2026-12-09 08:14:23.451 E  kernel[0:4912290e] (Sandbox) Sandbox: cat(80393) deny(1) "
            + "file-read-data /Users/you/.ssh/config"
        #expect(OSSandbox.Denial.parse(line) == .init(
            process: "cat", pid: 80393, operation: "file-read-data", target: "/Users/you/.ssh/config"
        ))
        #expect(OSSandbox.Denial.parse("Sandbox: node(5) deny(1) mach-lookup com.apple.foo")?.target == "com.apple.foo")
        #expect(OSSandbox.Denial.parse("something else") == nil)
        #expect(OSSandbox.Denial.parse("Sandbox: cat(1) allow file-read-data /x") == nil)
    }

    @Test(arguments: [
        ("touch: /tmp/x: Operation not permitted", true), ("curl: (6) Could not resolve host: example.com", true),
        ("HTTP/1.1 403 Forbidden\nheed's sandbox does not let this run reach evil.com:443", true),
        ("npm error code ENOTFOUND getaddrinfo ENOTFOUND registry.npmjs.org", true),
        ("cat: nofile: No such file or directory", false), ("exit status 1", false),
    ])
    func aFailureThatIsTheSandboxIsRecognised(_ row: (String, Bool)) {
        #expect(OSSandbox.looksBlocked(row.0) == row.1, "\(row.0)")
    }
}
