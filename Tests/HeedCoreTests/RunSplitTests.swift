import Foundation
import Testing

@testable import HeedCore

@Suite struct RunSplitTests {
    @Test func atFirstUseItIsARaisedButtonThatRunsTheLastTaskOrTheListWhenNoneRan() {
        let face = RunSplit.face(.idle, duration: nil, hovering: false)
        #expect(face.shell == .raised && face.glyph == .play && face.word == "Run" && face.time == nil)
        #expect(face.command == "task.rerun" && face.menuCommand == "task.run" && face.enabled)
    }

    @Test func aRunningRunIsOneSunkenCapsuleWithTheElapsedTimeAndNoMenuHalf() {
        let face = RunSplit.face(.running(task: "test", elapsed: "0:42"), duration: nil, hovering: false)
        #expect(face.shell == .sunken && face.glyph == .playBusy && face.time == "0:42" && face.word == nil)
        #expect(face.command == "task.show" && face.menuCommand == nil)
    }

    @Test func hoveringARunningRunOffersToStopIt() {
        let face = RunSplit.face(.running(task: "test", elapsed: "0:42"), duration: nil, hovering: true)
        #expect(face.glyph == .stop && face.command == "task.stop")
    }

    @Test func afterARunTheShellHoldsTheVerdictAndTheTime() {
        let passed = RunSplit.face(.passed(task: "test", age: "now"), duration: "0:18", hovering: false)
        #expect(passed.glyph == .tick && passed.time == "0:18" && passed.verdict && passed.shell == .raised)
        let failed = RunSplit.face(.failed(task: "test", age: "now"), duration: "0:18", hovering: false)
        #expect(failed.glyph == .cross && failed.time == "0:18")
        let stopped = RunSplit.face(.stopped(task: "test", age: "now"), duration: "0:03", hovering: false)
        #expect(stopped.glyph == .stopped)
    }

    @Test func hoveringAfterARunSaysRunAgainAndRunsTheLastTask() {
        for state in [
            RunControl.State.passed(task: "t", age: "1m"), .failed(task: "t", age: "1m"), .stopped(
                task: "t",
                age: "1m"
            ),
        ] {
            let face = RunSplit.face(state, duration: "0:18", hovering: true)
            #expect(face.glyph == .play && face.word == "Run again" && face.time == nil)
            #expect(face.command == "task.rerun" && face.menuCommand == "task.run")
        }
    }

    @Test func noTasksAndHeldAreDisabledWithTheirReason() {
        let none = RunSplit.face(.none, duration: nil, hovering: false)
        #expect(!none.enabled && none.title.contains("No tasks"))
        #expect(!RunSplit.face(.held, duration: nil, hovering: false).enabled)
    }

    @Test func theLastDurationIsTheLastRunsOwn() {
        let start = Date(timeIntervalSince1970: 1000)
        var runs = TaskRuns()
        let task = TaskSpec(name: "test", command: "mise run test", source: .mise)
        _ = runs.start(task, directory: "/w", location: .local, now: start, paneID: "p")
        #expect(RunSplit.lastDuration(of: runs.tabs) == nil)
        runs.finish(pane: "p", code: 0, at: start.addingTimeInterval(78))
        #expect(RunSplit.lastDuration(of: runs.tabs) == "1:18")
    }
}

@Suite struct DiffWellTests {
    @Test func countsAreCompactWithOneDecimalUnder100k() {
        #expect(DiffWell.compact(0) == "0" && DiffWell.compact(980) == "980" && DiffWell.compact(999) == "999")
        #expect(DiffWell.compact(1000) == "1.0k" && DiffWell.compact(1234) == "1.2k")
        #expect(DiffWell.compact(12449) == "12.4k" && DiffWell.compact(99949) == "99.9k")
        #expect(DiffWell.compact(124_000) == "124k" && DiffWell.compact(999_400) == "999k")
        #expect(DiffWell.compact(1_250_000) == "1.3M" || DiffWell.compact(1_250_000) == "1.2M")
    }

    @Test func theFiguresReadPlusAndMinusWithATypographicMinus() {
        let well = DiffWell(files: 4, added: 12400, removed: 980)
        #expect(well.addedText == "+12.4k" && well.removedText == "−980" && well.filesText == "4")
    }

    @Test func theBarIsTheAdditionsShare() {
        #expect(DiffWell(files: 1, added: 180, removed: 40).addedShare == 180.0 / 220.0)
        #expect(DiffWell(files: 1, added: 0, removed: 0).addedShare == 0.5)
        #expect(DiffWell(files: 1, added: 0, removed: 5).addedShare == 0)
    }

    @Test func nothingChangedMeansNoWell() {
        #expect(DiffWell(files: 0, added: 0, removed: 0).isZero)
        #expect(!DiffWell(files: 1, added: 0, removed: 0).isZero)
    }

    @Test func theSpokenFormHasTheWordsTheWellLacks() {
        #expect(DiffWell(files: 1, added: 3, removed: 2)
            .spoken == "1 file changed, 3 added, 2 removed against the base")
    }
}

@Suite struct TaskHistoryTests {
    @Test func itKeepsTheNewestEightAndTheMedianPass() {
        var history = TaskHistory()
        for index in 0 ..< 10 {
            history.record(.init(
                duration: Double(index + 1),
                exit: index == 9 ? 1 : 0,
                at: Date(timeIntervalSince1970: Double(index))
            ))
        }
        #expect(history.entries.count == TaskHistory.capacity)
        #expect(history.entries.first?.duration == 10)
        // Passes among the newest eight: durations 3...9.
        #expect(history.typical == 6)
        #expect(history.heights.first == 1)
    }
}

@Suite struct NoticeUnreadTests {
    @Test func theDotIsTheWorstUnreadSeverityAndGoesWhenTheLogIsOpened() {
        var log = NoticeLog()
        #expect(log.unreadSeverity == nil)
        log.post("saved", severity: .info, source: "heed")
        #expect(log.unreadSeverity == .info)
        log.post("mise config is not trusted", severity: .warn, source: "mise")
        #expect(log.unreadSeverity == .warn)
        log.post("push failed", severity: .error, source: "git")
        #expect(log.unreadSeverity == .error && log.unreadCount == 3)
        log.markRead()
        #expect(log.unreadSeverity == nil)
        log.post("saved again", severity: .info, source: "heed")
        #expect(log.unreadSeverity == .info && log.unreadCount == 1)
    }

    @Test func aMessageSaidAgainIsUnreadAgain() {
        var log = NoticeLog()
        log.post("b is not bound", severity: .info, source: "keys")
        log.markRead()
        log.post("b is not bound", severity: .info, source: "keys")
        #expect(log.unreadSeverity == .info)
    }

    @Test func clearingTheLogLeavesNothingUnread() {
        var log = NoticeLog()
        log.post("push failed", severity: .error, source: "git")
        log.clear()
        #expect(log.unreadSeverity == nil)
        log.post("next", severity: .info, source: "heed")
        #expect(log.unreadCount == 1)
    }
}

@Suite struct TaskPickerDetailTests {
    @Test func theTailIsTheLastLinesWithoutTrailingBlanksAndCutToWidth() {
        let output = "a\nb\nc\n\n  \n"
        #expect(TaskPalette.tail(of: output, lines: 2) == ["b", "c"])
        let long = String(repeating: "x", count: 200)
        #expect(TaskPalette.tail(of: long, width: 10) == [String(repeating: "x", count: 9) + "…"])
        #expect(TaskPalette.tail(of: "").isEmpty)
    }

    @Test func recentsGoFirstInTheirOrderUnderTheirOwnHeading() {
        let tasks = [
            TaskSpec(name: "deploy", command: "d", source: .config), TaskSpec(
                name: "test",
                command: "t",
                source: .config
            ),
            TaskSpec(name: "lint", command: "l", source: .mise),
        ]
        let ordered = TaskPalette.ordered(tasks, recents: ["lint", "test"])
        #expect(ordered.map(\.name) == ["lint", "test", "deploy"])
        #expect(TaskPalette.heading(for: ordered[0], after: nil, recents: ["lint", "test"]) == "Recent")
        #expect(TaskPalette.heading(for: ordered[1], after: ordered[0], recents: ["lint", "test"]) == nil)
        #expect(TaskPalette.heading(for: ordered[2], after: ordered[1], recents: ["lint", "test"]) == "Pinned")
    }

    @Test func noRecentsLeavesTheOldOrder() {
        let tasks = [
            TaskSpec(name: "a", command: "a", source: .mise),
            TaskSpec(name: "b", command: "b", source: .config),
        ]
        #expect(TaskPalette.ordered(tasks).map(\.name) == ["b", "a"])
    }

    @Test func aTasksHistoryKeyNamesWhereSourceAndName() {
        #expect(TaskPalette.historyKey(directory: "/w", source: .mise, name: "test") == "/w|mise|test")
    }
}
