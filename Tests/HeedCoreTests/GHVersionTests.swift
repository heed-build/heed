import Foundation
@testable import HeedCore
import Testing

/// What heed says when gh is missing, signed out, or too old for a flag it uses.
@Suite(.scratch)
struct GHVersionTests {
    private let ref = PullRef(repo: Repo(org: "globex", name: "api"), number: 7)

    @Test func theVersionIsReadFromWhatGhPrints() {
        #expect(ToolVersion.parse("gh version 2.96.0 (2026-07-02)\nhttps://github.com/cli/cli/releases/tag/v2.96.0")
            == ToolVersion(2, 96, 0))
        #expect(ToolVersion.parse("gh version 2.30 (2023-06-13)") == ToolVersion(2, 30, 0))
        #expect(ToolVersion.parse("no digits here") == nil)
        #expect(ToolVersion(2, 9, 0) < ToolVersion(2, 40, 0) && ToolVersion(2, 40, 1) > ToolVersion(2, 40, 0))
        #expect(!(ToolVersion(2, 87, 0) < ToolVersion(2, 87, 0)))
    }

    @Test func eachCommandIsMatchedToTheFeatureItNeeds() {
        #expect(GHFeature
            .needed(by: ["pr", "merge", "1", "--squash", "--match-head-commit", "abc"]) == .matchHeadCommit)
        #expect(GHFeature.needed(by: ["pr", "merge", "1", "--disable-auto"]) == .disableAuto)
        #expect(GHFeature.needed(by: ["pr", "update-branch", "1"]) == .updateBranch)
        #expect(GHFeature.needed(by: ["run", "view", "--job", "5", "--log-failed"]) == .failedLog)
        #expect(GHFeature.needed(by: ["pr", "edit", "1", "--add-reviewer", "ann,@copilot"]) == .copilotReviewer)
        #expect(GHFeature.needed(by: ["pr", "edit", "1", "--add-reviewer", "ann"]) == nil)
        #expect(GHFeature.needed(by: ["pr", "comment", "1", "--body", "x"]) == nil)
    }

    @Test func anOldGhIsNamedInsteadOfItsOwnError() async throws {
        let gh = try ScriptedGh(rules: [
            .init(match: "--version", stdout: "gh version 2.30.0 (2023-06-13)\n"),
            .init(match: "pr update-branch", stderr: "unknown command \"update-branch\" for \"gh pr\"", code: 1),
        ])
        let message = await GitHub.$executable.withValue(gh.path) { () async -> String? in
            do { try await GitHub.updateBranch(ref, caller: "t"); return nil } catch { return "\(error)" }
        }
        #expect(message == "gh 2.30.0 is too old for updating a pull request's branch (it needs 2.53.0): "
            + "upgrade with brew upgrade gh")
        // Said at the first failing use, not before: no version was asked until the call failed.
        #expect(gh.count("--version") == 1)
    }

    @Test func aCurrentGhKeepsItsOwnError() async throws {
        let gh = try ScriptedGh(rules: [
            .init(match: "--version", stdout: "gh version 2.96.0 (2026-07-02)\n"),
            .init(match: "pr update-branch", stderr: "gh: Pull request is not behind", code: 1),
        ])
        let message = await GitHub.$executable.withValue(gh.path) { () async -> String? in
            do { try await GitHub.updateBranch(ref, caller: "t"); return nil } catch { return "\(error)" }
        }
        #expect(message == "gh: Pull request is not behind")
    }

    @Test func aFailureOfACommandWithNoNewFeatureNeverAsksTheVersion() async throws {
        let gh = try ScriptedGh(rules: [.init(match: "pr comment", stderr: "gh: HTTP 500", code: 1)])
        await GitHub.$executable.withValue(gh.path) {
            _ = try? await GitHub.comment(ref, body: "x", caller: "t")
        }
        #expect(gh.count("--version") == 0)
    }

    @Test func aMissingGhIsSaidInPlainWords() async {
        // A name that is on no path: the tool locator says "not found (set [tools] ...)".
        let message = await GitHub.$executable.withValue("heed-no-such-gh-binary") { () async -> String? in
            do { try await GitHub.updateBranch(ref, caller: "t"); return nil } catch { return "\(error)" }
        }
        #expect(message == "gh is not installed (brew install gh), or its place is not set: [tools] gh in config.toml")
        let result = ProcessResult(status: 1, stdout: "", stderr: "could not start (No such file)")
        #expect(GitHub.explain(result).hasPrefix("gh is not installed"))
    }

    @Test func signedOutSaysWhatAFinderLaunchMeans() {
        let result = ProcessResult(
            status: 4,
            stdout: "",
            stderr: "To get started with GitHub CLI, please run:  gh auth login"
        )
        let text = GitHub.explain(result)
        #expect(text.hasPrefix("gh is not signed in (gh auth login)"))
        let environment = ProcessInfo.processInfo.environment
        if environment["GH_TOKEN"] == nil, environment["GITHUB_TOKEN"] == nil {
            #expect(text.contains("launched without your shell environment") && text.contains("keychain"))
        }
    }

    @Test func copilotIsLookedForOnEveryPageOfSuggestedActors() async throws {
        let first = #"{"data":{"repository":{"suggestedActors":{"pageInfo":{"hasNextPage":true,"endCursor":"c1"},"nodes":[{"login":"ann"}]}}}}"#
        let second = "{\"data\":{\"repository\":{\"suggestedActors\":{\"pageInfo\":{\"hasNextPage\":false,\"endCursor\":null},"
            + "\"nodes\":[null,{\"login\":\"\(CopilotAsk.login)\"}]}}}}"
        let gh = try ScriptedGh(rules: [
            .init(match: "after=c1", stdout: second),
            .init(match: "api graphql", stdout: first),
        ])
        let found = try await GitHub.$executable.withValue(gh.path) {
            try await GitHub.copilotAvailable(Repo(org: "globex", name: "api"), caller: "t")
        }
        #expect(found && gh.calls.count == 2)
    }
}
