import Foundation
@testable import HeedCore
import Testing

/// A failure told for the message log: the grouped entry, the fix that is safe and the ones that are not, the notice
/// that carries it, and a real clash in real git fixed and retried.
struct DiagnosticTests {
    private func failure(
        _ path: String,
        _ reason: String = "its saved-work name clashes with another saved name",
        command: String? = nil,
        fix: DiagnosticFix? = nil,
        shell: String? = nil
    ) -> Sweep.Failure {
        Sweep.Failure(
            subject: path, reason: reason, detail: "\(path): detail", command: command, output: "exit 128 · fatal",
            why: "because", fix: fix, shellPath: shell
        )
    }

    private func many(_ count: Int) -> Diagnostic {
        let list = (0 ..< count).map { failure(
            "/work/r\($0)/wt\($0)",
            command: "git update-ref x HEAD",
            shell: "/work/r\($0)/wt\($0)"
        ) }
        return Sweep.Report.make(done: "", failures: list).diagnostic!
    }

    @Test func oneHeadlineGroupsEveryItem() {
        let diagnostic = many(11)
        #expect(diagnostic.headline == "Cleanup skipped 11 worktrees")
        // A long cause stays out of the status line; the log has it.
        #expect(diagnostic.summary == "Cleanup skipped 11 worktrees")
        #expect(Sweep.Report.make(done: "", failures: [failure("/a", "the folder is gone")]).diagnostic?.summary
            == "Cleanup skipped 1 worktree · the folder is gone")
        #expect(diagnostic.items.count == 11)
        #expect(diagnostic.shown(expanded: false).count == Diagnostic.shownItems)
        #expect(diagnostic.hiddenCount == 8)
        #expect(diagnostic.shown(expanded: true).count == 11)
        #expect(diagnostic.command == "git update-ref x HEAD")
        #expect(diagnostic.retry == .cleanup)
    }

    @Test func noPathDumpInTheStatusLine() {
        let diagnostic = many(2)
        #expect(!diagnostic.summary.contains("/work"))
        #expect(diagnostic.items[0].label == "r0/wt0")
        #expect(diagnostic.items[0].subject == "/work/r0/wt0")
    }

    @Test func theLargestGroupLeadsAndTheRestSaySo() {
        let diagnostic = Sweep.Report.make(done: "", failures: [
            failure("/a", "git is busy in that repository"),
            failure("/b", "the folder is gone"),
            failure("/c", "the folder is gone"),
        ]).diagnostic!
        #expect(diagnostic.leadReason == "the folder is gone")
        #expect(diagnostic.summary == "Cleanup skipped 3 worktrees · 2 different reasons")
        #expect(diagnostic.note(diagnostic.items[1]) == "same reason")
        #expect(diagnostic.note(diagnostic.items[0]) == "git is busy in that repository")
    }

    @Test func archivesAndFoldersCountByWhatTheyAre() {
        let diagnostic = Sweep.Report.make(done: "", failures: [
            Sweep.Failure(subject: "a", reason: "r", detail: "a", noun: "archive"),
            Sweep.Failure(subject: "b", reason: "r", detail: "b", noun: "archive"),
        ]).diagnostic!
        #expect(diagnostic.headline == "Cleanup skipped 2 archives")
        #expect(Sweep.Report.make(done: "x", failures: []).diagnostic == nil)
    }

    @Test func aShellOpensOnlyWhereTheFolderIs() {
        let diagnostic = Sweep.Report.make(done: "", failures: [
            failure("/gone"), failure("/here", shell: "/here"),
        ]).diagnostic!
        #expect(diagnostic.firstShellPath == "/here")
    }

    @Test func outputKeepsTheEndNotTheBanner() {
        let text = (1 ... 20).map { "line \($0)" }.joined(separator: "\n") + "\n\n  \n"
        let tail = Diagnostic.tail(text)
        #expect(tail.split(separator: "\n").count == Diagnostic.outputLines)
        #expect(tail.hasSuffix("line 20"))
        #expect(!tail.contains("line 1\n"))
    }

    @Test func copyDiagnosticsHasTheCommandAndTheOutput() {
        let text = many(3).copyText
        #expect(text.contains("What ran: git update-ref x HEAD"))
        #expect(text.contains("Output: exit 128 · fatal"))
        #expect(text.contains("- /work/r0/wt0 · same reason"))
    }

    // MARK: The fix

    private func clash(_ ref: String) -> ProcessError {
        ProcessError(
            command: "git update-ref refs/heed/archive/spike HEAD",
            result: ProcessResult(
                status: 128, stdout: "",
                stderr: "error: cannot lock ref 'refs/heed/archive/spike': '\(ref)' exists; cannot create 'refs/heed/archive/spike'\n"
            ),
            reason: "exit 128"
        )
    }

    @Test func onlyARefThatIsNeverAnArchiveIsCleared() {
        let repo = RepoRecord(repo: Repo(org: "o", name: "r"), path: "/r")
        #expect(GitFailure.fix(clash("refs/heed/archive"), in: repo) == .clearArchiveNameClash(
            repo: repo,
            ref: "refs/heed/archive"
        ))
        #expect(GitFailure.fix(clash("refs/heed"), in: repo) != nil)
        // An existing archive is saved work: renaming is the answer, never deleting.
        #expect(GitFailure.fix(clash("refs/heed/archive/spike"), in: repo) == nil)
        #expect(GitFailure.fix(clash("refs/heads/main"), in: repo) == nil)
        #expect(GitFailure.why(clash("refs/heed/archive"))?.contains("refs/heed/archive") == true)
    }

    @Test func aClashIsFixedAndTheRetryPasses() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("heed-diag-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: base) }
        func git(_ path: String, _ args: [String]) async throws -> String {
            try await ProcessRunner.output("git", ["-C", path] + args, caller: "test")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let clone = base + "/clone", path = base + "/wt/r/spike"
        try FileManager.default.createDirectory(atPath: base, withIntermediateDirectories: true)
        _ = try await ProcessRunner.output("git", ["init", "-q", "-b", "main", clone], caller: "test")
        try "one\n".write(toFile: clone + "/a.txt", atomically: true, encoding: .utf8)
        for args in [
            ["config", "user.email", "t@t"], ["config", "user.name", "t"], ["add", "."], ["commit", "-q", "-m", "a"],
            ["worktree", "add", "-q", "-b", "spike", path],
        ] {
            _ = try await git(clone, args)
        }
        try "two\n".write(toFile: path + "/a.txt", atomically: true, encoding: .utf8)
        _ = try await git(path, ["commit", "-q", "-am", "spike work"])
        let head = try await git(clone, ["rev-parse", "HEAD"])
        // The clash: a ref where the archive refs' folder should be.
        _ = try await git(clone, ["update-ref", "refs/heed/archive", head])

        let record = RepoRecord(repo: Repo(org: "o", name: "r"), path: clone)
        let worktree = Worktree(
            repo: record.repo, path: path, branch: "spike", head: String(head.prefix(7)), isMain: false,
            status: WorktreeStatus(ahead: 1)
        )
        let plan = SweepPlan(
            removals: [SweepPlan.Removal(worktree: worktree, idleDays: 0, sessions: [], deleteBranch: true)],
            skips: [], next: nil
        )
        let domain = Domain(repos: [record])
        let first = await Sweep.execute(plan, domain: domain)
        #expect(first.failures.count == 1)
        let diagnostic = try #require(Sweep.Report.make(done: "", failures: first.failures).diagnostic)
        #expect(diagnostic.command?.contains("update-ref") == true)
        #expect(diagnostic.output?.contains("exit 128") == true)
        #expect(diagnostic.shown(expanded: false).first?.shellPath == path)
        let fix = try #require(diagnostic.fix)
        #expect(FileManager.default.fileExists(atPath: path))

        try await fix.apply()
        let second = await Sweep.execute(plan, domain: domain)
        #expect(second.failures.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: path))
        let refs = try await git(clone, ["for-each-ref", "refs/heed/"])
        #expect(refs.contains("refs/heed/archive/spike"))
    }

    // MARK: The notice that carries it

    @Test func theNoticeShowsTheSummaryAndKeepsTheEntry() {
        var log = NoticeLog()
        let diagnostic = many(11)
        let notice = log.post(diagnostic, source: "cleanup")
        #expect(notice.text == diagnostic.summary)
        #expect(notice.severity == .error)
        #expect(notice.diagnostic == diagnostic)
        #expect(log.newestDiagnostic?.id == notice.id)
        #expect(log.errorCount == 1)
        log.post("b is not bound")
        #expect(log.newestDiagnostic?.id == notice.id)
        #expect(log.notice(notice.id)?.diagnostic != nil)
    }

    @Test func theSameFailureAgainReplacesTheEntry() {
        var log = NoticeLog()
        log.post(many(3), source: "cleanup")
        var newer = many(3)
        newer.output = "exit 1 · changed"
        log.post(newer, source: "cleanup")
        #expect(log.notices.count == 1)
        #expect(log.notices[0].diagnostic?.output == "exit 1 · changed")
    }

    // MARK: First-run steps

    @Test func aFailedFirstRunStepIsToldInPlainWords() {
        let failure = ToolchainFailure(
            command: "pnpm install", status: 1, reason: "exit 1",
            output: "Progress: resolved 1\nERR_PNPM_META_FETCH_FAIL getaddrinfo ENOTFOUND registry.npmjs.org"
        )
        let step = ToolchainStep(.packages, commands: ["pnpm install"], state: .failed(failure))
        let diagnostic = Diagnostic.toolchain(
            step: step,
            failure: failure,
            repo: "docs-toolkit",
            worktree: "/w/a",
            paneID: "p1"
        )
        #expect(diagnostic.why == "The network did not answer.")
        #expect(diagnostic.command == "pnpm install")
        #expect(diagnostic.output?.hasPrefix("exit 1 · ") == true)
        #expect(diagnostic.output?.contains("ENOTFOUND") == true)
        #expect(diagnostic.retry == .toolchain(paneID: "p1"))
        #expect(diagnostic.fix == nil)
        #expect(diagnostic.firstShellPath == "/w/a")
        #expect(diagnostic.summary.contains("No internet connection"))
    }
}
