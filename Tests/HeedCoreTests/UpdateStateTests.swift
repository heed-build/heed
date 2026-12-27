import Foundation
import Testing

@testable import HeedCore

@Suite struct UpdateStateTests {
    private let found = UpdateState.idle.applying(.found(version: "0.54.27"))

    @Test func aScheduledFindShowsTheDotWithoutAnythingElse() {
        #expect(found == .available(version: "0.54.27"))
        #expect(found.label == "update" && found.isShown && !found.pulses && !found.isFailure)
        #expect(found.tooltip == "Heed 0.54.27 is ready to install · click to update")
    }

    @Test func installingPulsesAndSaysUpdating() {
        let state = found.applying(.installStarted)
        #expect(state == .installing(version: "0.54.27"))
        #expect(state.label == "updating" && state.pulses)
        #expect(state.clickCommand == nil)
    }

    @Test func aFailureSaysSoAndAClickTriesAgain() {
        let state = found.applying(.installStarted).applying(.failed(reason: "no space left"))
        #expect(state.label == "update failed" && state.isFailure && !state.pulses)
        #expect(state.tooltip == "The update failed: no space left · click to try again")
        #expect(state.clickCommand == "update.check")
        #expect(state.applying(.installStarted) == .installing(version: "0.54.27"))
    }

    @Test func remindMeLaterKeepsTheDotAndSkippingRemovesIt() {
        #expect(found.applying(.dismissed) == found)
        #expect(found.applying(.installStarted).applying(.dismissed) == found)
        #expect(found.applying(.skipped) == .idle)
        #expect(found.applying(.upToDate) == .idle)
    }

    @Test func aFailedCheckWithNothingPendingIsNotAnUpdateFailure() {
        #expect(UpdateState.idle.applying(.failed(reason: "offline")) == .idle)
        #expect(UpdateState.idle.applying(.dismissed) == .idle)
        // ... and a failed look while an update waits does not turn the dot red.
        #expect(found.applying(.failed(reason: "offline")) == found)
    }

    @Test func aCheckDuringTheInstallDoesNotTakeTheInstallBack() {
        let state = found.applying(.installStarted)
        #expect(state.applying(.found(version: "0.54.27")) == state)
        #expect(state.applying(.found(version: "0.54.28")) == .available(version: "0.54.28"))
    }

    @Test func idleSaysNothing() {
        let idle = UpdateState.idle
        #expect(idle.label == nil && idle.tooltip == nil && idle.clickCommand == nil && !idle.isShown)
    }

    @Test func theFixtureNamesMapToTheStates() {
        #expect(UpdateState.fixture("available").label == "update")
        #expect(UpdateState.fixture("installing").pulses)
        #expect(UpdateState.fixture("failed").isFailure)
        #expect(UpdateState.fixture("").isShown == false)
    }

    // MARK: In the status bar

    private func bar(update: UpdateState, beside: Bool = false) -> StatusBarContent {
        var content = StatusBarContent(mode: "NORMAL")
        content.sessionKey = "ul"
        content.stepper = StatusStepper(number: 3, count: 14)
        content.crumb = StatusCrumb(host: nil, repo: "curb", folder: "fix-redirect", pr: 44)
        content.diff = StatusElements.Diff(files: 4, added: 180, removed: 40)
        content.hints = [.init(key: "F", label: "keys"), .init(key: "?", label: "help")]
        content.update = update
        content.updateBesideMode = beside
        return content
    }

    @Test func theWordIsTheFirstThingTheBarGivesUpAndTheDotTheLast() {
        #expect(StatusBarLadder.Step.allCases.first == .updateText)
        #expect(StatusBarLadder.Step.allCases.last == .updateDot)
        let shown = StatusBarMetrics.widths(bar(update: .available(version: "1")), dropped: [])
        let none = StatusBarMetrics.widths(bar(update: .idle), dropped: [])
        let noWord = StatusBarMetrics.widths(bar(update: .available(version: "1")), dropped: [.updateText])
        #expect(shown.right > noWord.right && noWord.right > none.right)
        #expect(StatusBarMetrics.widths(bar(update: .available(version: "1")), dropped: [.updateText, .updateDot]).right
            == none.right)
    }

    @Test func theDotSurvivesEveryOtherStepWhileTheBarCanStillFitIt() {
        // Narrow enough to drop all the others but the dot: the dot is still in the resolution's kept widths.
        for width in stride(from: 1440.0, through: 560, by: -40) {
            let resolved = StatusBarMetrics.resolve(bar(update: .available(version: "1")), barWidth: width)
            if resolved.dropped.contains(.updateDot) {
                #expect(Set(StatusBarLadder.Step.allCases).subtracting([.updateDot]).isSubset(of: resolved.dropped))
            }
            #expect(!resolved.overflow, "overflows at \(width)")
        }
    }

    @Test func besideTheModePillItIsAWordlessDotOnTheLeft() {
        let wide = StatusBarMetrics.widths(bar(update: .available(version: "1"), beside: true), dropped: [])
        let none = StatusBarMetrics.widths(bar(update: .idle, beside: true), dropped: [])
        #expect(wide.left == none.left + 16 && wide.right == none.right)
    }
}
