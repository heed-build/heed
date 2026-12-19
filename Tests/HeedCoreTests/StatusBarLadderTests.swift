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
        content.hasRun = true
        content.diff = StatusElements.Diff(files: 4, added: 180, removed: 40)
        content.hints = [
            .init(key: "F", label: "keys"), .init(key: "?", label: "help"), .init(key: "⌘K", label: "go to"),
        ]
        return content
    }

    @Test func aWideBarDropsNothingAndCentresTheCluster() {
        let resolved = StatusBarMetrics.resolve(content(), barWidth: 2000)
        #expect(resolved.dropped.isEmpty)
        #expect(resolved.placement.isCentred && !resolved.placement.overflow)
        #expect(abs(resolved.placement.centreMinX + resolved.widths.centre / 2 - 1000) <= 0.75)
    }

    @Test func theClusterShiftsRightRatherThanOverlapTheLeftColumn() {
        let widths = StatusBarLadder.Widths(left: 700, centre: 150, right: 200)
        let placement = StatusBarLadder.place(barWidth: 1200, widths: widths)
        #expect(!placement.overflow)
        #expect(placement.shift > 0 && !placement.isCentred)
        // The cluster starts a gap after the left column, never before.
        #expect(placement.centreMinX == StatusBarLadder.padding + 700 + StatusBarLadder.gap)
    }

    @Test func overflowIsWhenTheThreeColumnsAndTheirGapsDoNotFit() {
        let tight = StatusBarLadder.place(barWidth: 500, widths: .init(left: 200, centre: 100, right: 200))
        #expect(tight.overflow)
        let fits = StatusBarLadder.place(barWidth: 600, widths: .init(left: 200, centre: 100, right: 200))
        #expect(!fits.overflow)
    }

    @Test func softStepsKeepTheCentreAndComeBeforeTheOnesThatOnlyFitTheBar() {
        let soft = StatusBarLadder.Step.allCases.filter(\.isSoft)
        #expect(soft == [.prNumber, .diffFiles, .stepperWords, .folderTo128, .diffBar, .repoName])
        let hard = StatusBarLadder.Step.allCases.filter { !$0.isSoft }.first
        #expect(hard == .noticeText)
    }

    @Test func aBarThatMissesTheCentreByALittleSpendsOnlySoftSteps() {
        // The left column is a little too wide for the cluster to stay centred: soft steps buy the centre back and the
        // hard steps (the right column's, the cluster's) stay.
        var found = false
        for width in stride(from: 1800.0, through: 700.0, by: -20) {
            let resolved = StatusBarMetrics.resolve(content(), barWidth: width)
            if !resolved.dropped.isEmpty, resolved.dropped.allSatisfy(\.isSoft) {
                found = true
                #expect(!resolved.placement.overflow)
            }
        }
        #expect(found)
    }

    @Test func narrowingNeverWidensAColumnAndTheLadderTakesStepsInOrder() {
        let all = StatusBarLadder.Step.allCases
        for step in all {
            let before = StatusBarMetrics.widths(content(), dropped: [])
            let after = StatusBarMetrics.widths(content(), dropped: [step])
            #expect(after.left <= before.left && after.right <= before.right, "\(step) widened the bar")
        }
        var previous: Set<StatusBarLadder.Step> = []
        for width in stride(from: 1800.0, through: 400.0, by: -20) {
            let resolved = StatusBarMetrics.resolve(content(), barWidth: width)
            #expect(previous.isSubset(of: resolved.dropped), "narrower window kept less dropped at \(width)")
            // What is dropped is a prefix of the ladder, apart from steps that were not needed on their turn.
            previous = resolved.dropped
        }
    }

    @Test func aVeryNarrowBarShedsEverythingTheLadderHasAndStillMayOverflow() {
        let resolved = StatusBarMetrics.resolve(content(), barWidth: 300)
        #expect(resolved.dropped == Set(StatusBarLadder.Step.allCases))
    }

    @Test func theLeftSectionIsAlwaysHeldWholeBeforeTheCentreMoves() {
        for width in stride(from: 1600.0, through: 900.0, by: -20) {
            let resolved = StatusBarMetrics.resolve(content(), barWidth: width)
            if !resolved.placement.overflow {
                #expect(
                    resolved.placement.centreMinX >= StatusBarLadder.padding + resolved.widths.left
                        + StatusBarLadder.gap - 0.001
                )
            }
        }
    }
}
