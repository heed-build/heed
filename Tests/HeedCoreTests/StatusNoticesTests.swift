import Foundation
@testable import HeedCore
import Testing

struct StatusNoticesTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    private func armed(_ text: String, severity: NoticeSeverity? = nil, at now: Date) -> NoticeLog {
        var log = NoticeLog()
        log.post(text, severity: severity, at: now)
        log.arm(now: now)
        return log
    }

    @Test func infoGoesAfterThreeSeconds() {
        let log = armed("b is not bound", at: t0)
        #expect(log.current(now: t0.addingTimeInterval(2.9), blocked: false)?.text == "b is not bound")
        #expect(log.current(now: t0.addingTimeInterval(3), blocked: false) == nil)
    }

    @Test func aWarningGoesAfterSixSeconds() {
        let log = armed("mise config is not trusted", severity: .warn, at: t0)
        #expect(log.current(now: t0.addingTimeInterval(5.9), blocked: false) != nil)
        #expect(log.current(now: t0.addingTimeInterval(6), blocked: false) == nil)
    }

    @Test func anErrorStaysUntilDismissed() {
        var log = armed("GitHub sync failed", severity: .error, at: t0)
        #expect(log.current(now: t0.addingTimeInterval(3600), blocked: false) != nil)
        log.dismiss(errors: false, now: t0)
        #expect(log.current(now: t0, blocked: false) != nil)
        log.dismiss(errors: true, now: t0)
        #expect(log.current(now: t0, blocked: false) == nil)
        // The log still has it.
        #expect(log.notices.count == 1)
    }

    @Test func aNoticeWaitsWhileAModeOwnsTheBar() {
        var log = NoticeLog()
        log.post("b is not bound", at: t0)
        // Posted while HINT owns the bar: not armed, so its clock has not started.
        #expect(log.current(now: t0, blocked: true) == nil)
        let later = t0.addingTimeInterval(30)
        #expect(log.current(now: later, blocked: false) == nil)
        log.arm(now: later)
        #expect(log.current(now: later.addingTimeInterval(1), blocked: false)?.text == "b is not bound")
        #expect(log.current(now: later.addingTimeInterval(1), blocked: true) == nil)
        #expect(log.current(now: later.addingTimeInterval(4), blocked: false) == nil)
    }

    @Test func theNewestShowsAndTheCountsKeepEverything() {
        var log = NoticeLog()
        log.post("first", severity: .error, at: t0)
        log.post("second", severity: .warn, at: t0)
        log.post("third", severity: .warn, at: t0)
        log.post("fourth", at: t0)
        log.arm(now: t0)
        #expect(log.current(now: t0, blocked: false)?.text == "fourth")
        #expect(log.errorCount == 1)
        #expect(log.warningCount == 2)
        #expect(log.tabCount(.all) == 4)
        #expect(log.listed(.warnings).map(\.text) == ["third", "second"])
        #expect(log.listed(.errors).map(\.text) == ["first"])
        #expect(log.listed(.all).first?.text == "fourth")
    }

    @Test func theSameWordsTwiceAreOneMessage() {
        var log = NoticeLog()
        log.post("b is not bound", at: t0)
        log.post("b is not bound", at: t0.addingTimeInterval(1))
        #expect(log.notices.count == 1)
        #expect(log.notices[0].at == t0.addingTimeInterval(1))
        log.post("x is not bound", at: t0.addingTimeInterval(2))
        log.post("b is not bound", at: t0.addingTimeInterval(3))
        #expect(log.notices.count == 3)
    }

    @Test func theLogIsBounded() {
        var log = NoticeLog()
        for index in 0 ..< NoticeLog.capacity + 25 {
            log.post("message \(index)", at: t0)
        }
        #expect(log.notices.count == NoticeLog.capacity)
        #expect(log.notices.first?.text == "message 25")
        #expect(log.notices.last?.text == "message \(NoticeLog.capacity + 24)")
    }

    @Test func clearEmptiesTheLogAndTheCounts() {
        var log = armed("could not write config.toml", at: t0)
        #expect(log.errorCount == 1)
        log.clear()
        #expect(log.notices.isEmpty)
        #expect(log.errorCount == 0)
        #expect(log.current(now: t0, blocked: false) == nil)
    }

    @Test func expiryNamesWhenTheCardClears() {
        let info = armed("copied", at: t0)
        #expect(info.expiry(now: t0, blocked: false) == t0.addingTimeInterval(3))
        #expect(info.expiry(now: t0, blocked: true) == nil)
        let error = armed("failed", severity: .error, at: t0)
        #expect(error.expiry(now: t0, blocked: false) == nil)
    }

    @Test func plainWordsGetASeverityAndASource() {
        #expect(NoticeSeverity.infer("b is not bound") == .info)
        #expect(NoticeSeverity.infer("copied ~/x") == .info)
        #expect(NoticeSeverity.infer("could not write config.toml: nope") == .error)
        #expect(NoticeSeverity.infer("@mac does not answer: gH shows why") == .warn)
        #expect(NoticeSeverity.infer("VS Code is not installed") == .warn)
        #expect(NoticeSource.infer("b is not bound") == "keys")
        #expect(NoticeSource.infer("hooks: nope") == "hooks")
        #expect(NoticeSource.infer("Settings: advanced settings shown") == "settings")
        #expect(NoticeSource.infer("@mac does not answer") == "hosts")
        #expect(NoticeSource.infer("copied the path") == "heed")
        // A long sentence before a colon is not a source.
        #expect(NoticeSource.infer("the quick brown fox jumps: over") == "heed")
    }

    @Test func ageReadsShort() {
        let now = t0.addingTimeInterval(100_000)
        #expect(NoticeAge.text(from: now.addingTimeInterval(-2), to: now) == "now")
        #expect(NoticeAge.text(from: now.addingTimeInterval(-42), to: now) == "42 s")
        #expect(NoticeAge.text(from: now.addingTimeInterval(-120), to: now) == "2 m")
        #expect(NoticeAge.text(from: now.addingTimeInterval(-3700), to: now) == "1 h")
        #expect(NoticeAge.text(from: now.addingTimeInterval(-90000), to: now) == "1 d")
    }

    @Test func copyAllListsEveryMessageOldestFirst() {
        var log = NoticeLog()
        log.post("first", severity: .error, source: "github", at: t0)
        log.post("second", severity: .info, source: "keys", at: t0.addingTimeInterval(60))
        let text = log.copyText(.all, now: t0.addingTimeInterval(120))
        #expect(text == "error · github · 2 m · first\ninfo · keys · 1 m · second")
        #expect(log.copyText(.errors, now: t0.addingTimeInterval(120)) == "error · github · 2 m · first")
    }

    @Test func theFilterCycles() {
        #expect(NoticeFilter.all.next == .errors)
        #expect(NoticeFilter.errors.next == .warnings)
        #expect(NoticeFilter.warnings.next == .all)
    }
}

struct StatusElementsTests {
    @Test func aPathIsCutFromTheLeftOnWholeFolders() {
        let home = "/Users/me"
        #expect(StatusElements.shorten("/Users/me/code/wt/docs-builder/work-53441", home: home, columns: 80)
            == "~/code/wt/docs-builder/work-53441")
        #expect(StatusElements.shorten("/Users/me/code/wt/docs-builder/work-53441", home: home, columns: 32)
            == "../wt/docs-builder/work-53441")
        #expect(StatusElements.shorten("/Users/me/code/wt/docs-builder/work-53441", home: home, columns: 8)
            == "../work-53441")
    }

    @Test func theDiffElementReads() {
        let diff = StatusElements.Diff(files: 3, added: 39, removed: 2)
        #expect(diff.text == "3 files +39 −2")
        #expect(StatusElements.Diff(files: 1, added: 0, removed: 0).filesText == "1 file")
        #expect(StatusElements.Worktree(path: "/x", ahead: 0, behind: 148).counts == "↑0 ↓148")
    }

    @Test func updateAndPushAreOnlyOfferedWhenSafe() {
        let menu = WorktreeMenu.entries(
            ahead: 0,
            behind: 148,
            hasUpstream: true,
            isBranchOwn: true,
            base: "origin/main"
        )
        let update = menu.first { $0.command == "worktree.update" }
        #expect(update?.enabled == true)
        #expect(update?.detail == "148 behind")
        #expect(menu.first { $0.command == "worktree.push" }?.enabled == false)
        #expect(menu.first { $0.command == "worktree.push" }?.detail == "nothing to push")
        // Never the default branch.
        #expect(!WorktreeMenu.canPush(ahead: 3, hasUpstream: true, isBranchOwn: false))
        #expect(WorktreeMenu.canPush(ahead: 3, hasUpstream: true, isBranchOwn: true))
        #expect(WorktreeMenu.canPush(ahead: 0, hasUpstream: false, isBranchOwn: true))
        #expect(!WorktreeMenu.canUpdate(behind: 3, hasUpstream: false))
    }

    @Test func gitIsAskedForNothingThatForcesOrMerges() {
        let push = WorktreeMenu.pushArguments(path: "/w", branch: "fix-x", hasUpstream: true)
        #expect(push == ["-C", "/w", "push", "origin", "fix-x:refs/heads/fix-x"])
        #expect(!push.contains("--force") && !push.contains("-f"))
        #expect(WorktreeMenu.pushArguments(path: "/w", branch: "fix-x", hasUpstream: false).contains("-u"))
        #expect(WorktreeMenu.updateArguments(path: "/w") == ["-C", "/w", "merge", "--ff-only", "@{u}"])
    }
}
