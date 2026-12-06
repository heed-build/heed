import Foundation
@testable import HeedCore
import Testing

/// The footer's Run control: one state from the session's Runs card.
struct RunControlTests {
    private let t0 = Date(timeIntervalSince1970: 3_000_000)
    private let test = TaskSpec(name: "test", command: "mise run test", source: .mise)
    private let build = TaskSpec(name: "build", command: "mise run build", source: .mise)

    private func card(_ steps: (TaskSpec, started: TimeInterval, exit: Int?, took: TimeInterval?)...) -> [TaskRun] {
        var runs = TaskRuns()
        for step in steps {
            let begin = t0.addingTimeInterval(step.started)
            _ = runs.start(step.0, directory: "/w", location: .local, now: begin, paneID: step.0.name)
            if let took = step.took {
                if let exit = step.exit {
                    runs.finish(pane: step.0.name, code: exit, at: begin.addingTimeInterval(took))
                } else {
                    runs.stopped(pane: step.0.name, at: begin.addingTimeInterval(took))
                }
            }
        }
        return runs.tabs
    }

    @Test func noTasksAndNoRunsIsNone() {
        #expect(RunControl.state(of: [], hasTasks: false, now: t0) == .none)
    }

    @Test func tasksThatNeverRanIsIdle() {
        #expect(RunControl.state(of: [], hasTasks: true, now: t0) == .idle)
    }

    @Test func aRunInProgressShowsItsElapsedTime() {
        let runs = card((test, 0, nil, nil))
        #expect(RunControl.state(of: runs, hasTasks: true, now: t0.addingTimeInterval(42)) == .running(
            task: "test", elapsed: "0:42"
        ))
    }

    @Test func aRunningTaskBeatsALaterFinishedOne() {
        let runs = card((test, 0, nil, nil), (build, 10, 0, 5))
        #expect(RunControl.state(of: runs, hasTasks: true, now: t0.addingTimeInterval(60)) == .running(
            task: "test", elapsed: "1:00"
        ))
    }

    @Test func passedAndFailedCarryTheTaskAndHowLongAgoItEnded() {
        let passed = card((test, 0, 0, 100))
        #expect(RunControl.state(of: passed, hasTasks: true, now: t0.addingTimeInterval(220)) == .passed(
            task: "test", age: "2m"
        ))
        let failed = card((test, 0, 1, 100))
        #expect(RunControl.state(of: failed, hasTasks: true, now: t0.addingTimeInterval(400)) == .failed(
            task: "test", age: "5m"
        ))
    }

    @Test func theLatestFinishedRunSpeaksNotTheLatestStarted() {
        // `test` started first but ended last; `build` started later and ended first.
        let runs = card((test, 0, 1, 300), (build, 10, 0, 20))
        #expect(RunControl.state(of: runs, hasTasks: true, now: t0.addingTimeInterval(400)) == .failed(
            task: "test", age: "1m"
        ))
    }

    @Test func aFailureStaysUntilALaterRunReplacesIt() {
        let runs = card((test, 0, 1, 10), (build, 100, 0, 10))
        #expect(RunControl.state(of: runs, hasTasks: true, now: t0.addingTimeInterval(3 * 3600 + 110)) == .passed(
            task: "build", age: "3h"
        ))
        let onlyFailure = card((test, 0, 1, 10))
        #expect(RunControl
            .state(of: onlyFailure, hasTasks: true, now: t0.addingTimeInterval(3 * 86400 + 10)) == .failed(
                task: "test",
                age: "3d"
            ))
    }

    @Test func aStoppedRunIsNeitherPassedNorFailed() {
        let runs = card((test, 0, nil, 5))
        #expect(RunControl.state(of: runs, hasTasks: true, now: t0.addingTimeInterval(65)) == .stopped(
            task: "test", age: "1m"
        ))
    }

    @Test func onlyAFinishedRunCanBeRunAgainFromTheControl() {
        #expect(RunControl.State.passed(task: "t", age: "now").rerunnable == "t")
        #expect(RunControl.State.failed(task: "t", age: "now").rerunnable == "t")
        #expect(RunControl.State.stopped(task: "t", age: "now").rerunnable == "t")
        #expect(RunControl.State.running(task: "t", elapsed: "0:01").rerunnable == nil)
        #expect(RunControl.State.idle.rerunnable == nil)
        #expect(RunControl.State.none.rerunnable == nil)
    }

    @Test func theResultPartRunsAgainOrOpensTheFailure() {
        #expect(RunControl.resultCommand(.passed(task: "t", age: "1m")) == "task.rerun")
        #expect(RunControl.resultCommand(.stopped(task: "t", age: "1m")) == "task.rerun")
        #expect(RunControl.resultCommand(.failed(task: "t", age: "1m")) == "task.show")
        #expect(RunControl.resultCommand(.running(task: "t", elapsed: "0:01")) == "task.show")
        #expect(RunControl.resultCommand(.idle) == nil && RunControl.resultCommand(.none) == nil)
    }

    @Test func ageAndClockRead() {
        #expect(RunControl.age(0) == "now" && RunControl.age(59) == "now" && RunControl.age(-5) == "now")
        #expect(RunControl.age(60) == "1m" && RunControl.age(3599) == "59m")
        #expect(RunControl.age(3600) == "1h" && RunControl.age(86399) == "23h" && RunControl.age(86400) == "1d")
        #expect(RunControl.clock(0) == "0:00" && RunControl.clock(42) == "0:42" && RunControl.clock(725) == "12:05")
        #expect(RunControl.clock(3723) == "1:02:03")
    }

    @Test func aPaletteRowsBadgeIsItsLastRunGlyph() {
        let now = t0.addingTimeInterval(700)
        let tabs = card((test, 0, 0, 100), (build, 0, 1, 100), (TaskSpec(name: "slow", command: "x"), 0, nil, nil))
        #expect(RunControl.badge(of: tabs[0], now: now) == ("✓", "10m"))
        #expect(RunControl.badge(of: tabs[1], now: now) == ("✕", "10m"))
        #expect(RunControl.badge(of: tabs[2], now: now) == ("…", ""))
        #expect(RunControl.badge(of: nil, now: now) == ("○", ""))
        let stopped = card((test, 0, nil, 100))
        #expect(RunControl.badge(of: stopped[0], now: now) == ("■", "10m"))
    }
}

struct RunControlFitTests {
    private let widths = RunControl.Widths(glyphs: 60, age: 30, task: 50, key: 20)

    @Test func partsGoInOrderKeyThenTaskThenAge() {
        #expect(RunControl.fit(free: 160, widths: widths) == .full)
        #expect(RunControl.fit(free: 159, widths: widths) == .withTask)
        #expect(RunControl.fit(free: 139, widths: widths) == .withAge)
        #expect(RunControl.fit(free: 89, widths: widths) == .glyphs)
        #expect(RunControl.fit(free: 59, widths: widths) == .hidden)
    }

    @Test func aWiderBarNeverShowsLess() {
        var last = RunControl.Fit.hidden
        for free in stride(from: 0.0, through: 200, by: 1) {
            let fit = RunControl.fit(free: free, widths: widths)
            #expect(fit >= last)
            last = fit
        }
    }

    @Test func theCentreIsFreeOnlyBetweenWhatSitsEitherSide() {
        // 1000 wide, 300 of branch on the left, 200 of path on the right: the centred control has 200 each way.
        #expect(RunControl.centredFree(total: 1000, left: 300, right: 200, gap: 0) == 400)
        #expect(RunControl.centredFree(total: 1000, left: 300, right: 200) == 376)
        #expect(RunControl.centredFree(total: 1000, left: 600, right: 100) == 0)
    }
}
