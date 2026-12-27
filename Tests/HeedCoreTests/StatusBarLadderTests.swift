import Testing

@testable import HeedCore

@Suite struct StatusBarLadderTests {
    private func content(long: Bool = true) -> StatusBarContent {
        var content = StatusBarContent(mode: "NORMAL")
        content.sessionKey = "ul"
        content.stepper = StatusStepper(number: 3, count: 14)
        content.crumb = StatusCrumb(
            host: "mac", repo: "curb", folder: long ? "fix-redirect-loop-in-the-proxy" : "fix", pr: 44
        )
        content.sync = StatusSync(ahead: 2, changedFiles: 3)
        content.diff = StatusElements.Diff(files: 4, added: 180, removed: 40)
        content.hints = [
            .init(key: "F", label: "keys"), .init(key: "?", label: "help"), .init(key: "⌘K", label: "go to"),
        ]
        return content
    }

    @Test func aWideBarDropsNothing() {
        let resolved = StatusBarMetrics.resolve(content(), barWidth: 2000)
        #expect(resolved.dropped.isEmpty && !resolved.overflow)
    }

    @Test func overflowIsWhenTheTwoColumnsAndTheirGapDoNotFit() {
        #expect(StatusBarLadder.overflows(barWidth: 400, widths: .init(left: 200, right: 200)))
        #expect(!StatusBarLadder.overflows(barWidth: 460, widths: .init(left: 200, right: 200)))
    }

    @Test func theLadderIsOneListTakenInOrderCheapestFirst() {
        // No soft and hard steps any more: with nothing to keep on the centre, every step waits for the overflow.
        #expect(StatusBarLadder.Step.allCases == [
            .updateText, .diffFiles, .diffBar, .prNumber, .stepperWords, .folderTo128, .repoName, .noticeText,
            .hintWords,
            .hintKeys, .stepperKeys, .dirtyDot, .sync, .folderTo70, .prSegment, .diff, .railReview, .railPorts,
            .stepper, .crumb, .updateDot,
        ])
    }

    @Test func aStepIsTakenOnlyWhileTheBarOverflows() {
        for width in stride(from: 1800.0, through: 500, by: -20) {
            let resolved = StatusBarMetrics.resolve(content(), barWidth: width)
            guard let last = StatusBarLadder.Step.allCases.last(where: resolved.dropped.contains) else { continue }
            // Without the last step taken, the bar still overflowed: nothing was dropped for nothing.
            var before = resolved.dropped
            before.remove(last)
            let widths = StatusBarMetrics.widths(content(), dropped: before)
            #expect(
                StatusBarLadder.overflows(barWidth: width, widths: widths),
                "\(last) dropped needlessly at \(width)"
            )
        }
    }

    @Test func narrowingNeverWidensAColumnAndDroppedStepsOnlyGrow() {
        for step in StatusBarLadder.Step.allCases {
            let before = StatusBarMetrics.widths(content(), dropped: [])
            let after = StatusBarMetrics.widths(content(), dropped: [step])
            #expect(after.left <= before.left && after.right <= before.right, "\(step) widened the bar")
        }
        var previous: Set<StatusBarLadder.Step> = []
        for width in stride(from: 1800.0, through: 400.0, by: -20) {
            let resolved = StatusBarMetrics.resolve(content(), barWidth: width)
            #expect(previous.isSubset(of: resolved.dropped), "narrower window kept less dropped at \(width)")
            previous = resolved.dropped
        }
    }

    @Test func aVeryNarrowBarShedsEverythingTheLadderHasAndStillMayOverflow() {
        let resolved = StatusBarMetrics.resolve(content(), barWidth: 200)
        // With no update to show the last step, the update's dot, has nothing to give up and is never taken.
        #expect(resolved.dropped == Set(StatusBarLadder.Step.allCases).subtracting([.updateDot]))
        var update = content()
        update.update = .available(version: "0.54.27")
        #expect(StatusBarMetrics.resolve(update, barWidth: 100).dropped == Set(StatusBarLadder.Step.allCases))
    }

    @Test func theFreedClusterWidthIsUsedByKeepingMoreOfTheBarWhole() {
        // The cluster (about 200 pt and its gaps) is gone, so a bar that dropped steps for it keeps them: at 1100 the
        // whole bar still has its words.
        let resolved = StatusBarMetrics.resolve(content(), barWidth: 1100)
        #expect(!resolved.dropped.contains(.hintWords) && !resolved.dropped.contains(.repoName))
    }

    @Test func theBarFitsFromMediumDownInEveryModeWithTheFullContent() {
        for width in stride(from: 1440.0, through: 560, by: -40) {
            #expect(!StatusBarMetrics.resolve(content(), barWidth: width).overflow, "overflows at \(width)")
        }
    }

    // MARK: Stepper and hints

    @Test func theStepperIsDrawnOnlyWhereTheListHasTheFocus() {
        #expect(StatusStepper.visible(.normal) && StatusStepper.visible(.visual) && StatusStepper.visible(.hint))
        #expect(!StatusStepper.visible(.insert) && !StatusStepper.visible(.command))
        #expect(StatusStepper.usesKeycaps(.normal) && !StatusStepper.usesKeycaps(.visual))
    }

    @Test func theHintsStepBackToHalf() {
        #expect(StatusCard.hintOpacity == 0.5)
    }
}
