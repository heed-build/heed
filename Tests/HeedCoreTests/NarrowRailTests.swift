import Testing

@testable import HeedCore

@Suite struct NarrowRailTests {
    private func form(
        content: Double, band: RailBand = .wide, on: Bool = true, quiet: Bool = false, size: SizeClass = .medium,
        session: Bool = true, chat: Bool = false
    ) -> RailForm {
        NarrowRail.form(
            contentWidth: content, band: band, railOn: on, quiet: quiet, size: size, hasSession: session, isChat: chat
        )
    }

    // MARK: Which form

    @Test func theFullColumnKeepsItsRuleAt1180AndUp() {
        #expect(form(content: 1180, size: .full) == .full)
        #expect(form(content: 1420, size: .full) == .full)
        // `zi` hides it and the strip stands in, as the old collapsed rail did.
        #expect(form(content: 1300, on: false, size: .full) == .strip)
        #expect(form(content: 1300, on: false, size: .full, session: false) == .none)
        // With no session the column still draws (it holds the empty rail), as before.
        #expect(form(content: 1300, size: .full, session: false) == .full)
    }

    @Test func belowTheColumnTheStripShowsFrom720AndTheDrawerUnderIt() {
        #expect(form(content: 1100, band: .wide) == .strip)
        #expect(form(content: 740, band: .wide) == .strip)
        #expect(form(content: 700, band: .narrow, size: .side) == .drawer)
        #expect(form(content: 400, band: .narrow, size: .side) == .drawer)
        #expect(form(content: 330, band: .narrow, size: .slim) == .drawer)
    }

    @Test func ziTurnsTheNarrowFormsOffAndNothingBringsThemBackButAnotherZi() {
        #expect(form(content: 1100, on: false) == .none)
        #expect(form(content: 500, band: .narrow, on: false, size: .side) == .none)
    }

    @Test func quietMiniAChatAndNoSessionHaveNoForm() {
        #expect(form(content: 1100, quiet: true) == .none)
        #expect(form(content: 1500, quiet: true, size: .full) == .none)
        #expect(form(content: 300, band: .narrow, size: .mini) == .none)
        #expect(form(content: 1100, chat: true) == .none)
        #expect(form(content: 1100, session: false) == .none)
    }

    @Test func theBoundaryBetweenStripAndDrawerHasPlay() {
        // Dragging narrower: the strip holds until 708. Dragging wider: the drawer holds until 732.
        #expect(NarrowRail.band(windowWidth: 719, previous: .wide) == .wide)
        #expect(NarrowRail.band(windowWidth: 708, previous: .wide) == .wide)
        #expect(NarrowRail.band(windowWidth: 707.9, previous: .wide) == .narrow)
        #expect(NarrowRail.band(windowWidth: 731.9, previous: .narrow) == .narrow)
        #expect(NarrowRail.band(windowWidth: 732, previous: .narrow) == .wide)
        // With no history the boundary is exact.
        #expect(NarrowRail.band(windowWidth: 720, previous: nil) == .wide)
        #expect(NarrowRail.band(windowWidth: 719, previous: nil) == .narrow)
    }

    // MARK: What the bar keeps

    @Test func theBarKeepsWhatTheFormOnScreenDoesNotSay() {
        #expect(NarrowRail.barKeeps(.full) == .nothing)
        #expect(NarrowRail.barKeeps(.strip) == .pair)
        #expect(NarrowRail.barKeeps(.drawer) == .nothing)
        #expect(NarrowRail.barKeeps(.none) == .whole)
    }

    @Test func thePairIsThePRAndTheLooseEndsAndTheWholeAddsReviewAndPorts() {
        let facts = RailFacts(
            pull: .changes, pullCount: 2, ports: 2, looseEnds: 2, changesRequested: true
        )
        #expect(RailBarSummary(facts: facts, keeps: .pair).items == [.pull, .looseEnds])
        #expect(RailBarSummary(facts: facts, keeps: .whole).items == [.pull, .review, .ports, .looseEnds])
        #expect(RailBarSummary(facts: facts, keeps: .nothing).isEmpty)
        // A fact with nothing to say draws no glyph.
        #expect(RailBarSummary(facts: RailFacts(ports: 1), keeps: .pair).isEmpty)
        #expect(RailBarSummary(facts: RailFacts(ports: 1), keeps: .whole).items == [.ports])
    }

    @Test func theBarsLadderDropsTheReviewAndThePortsBeforeThePRAndTheLooseEnds() {
        var content = StatusBarContent(mode: "NORMAL")
        content.hints = [.init(key: "F", label: "keys")]
        let facts = RailFacts(pull: .failing, pullCount: 3, ports: 2, looseEnds: 2, changesRequested: true)
        content.rail = RailBarSummary(facts: facts, keeps: .whole)
        let wide = StatusBarMetrics.resolve(content, barWidth: 1400)
        #expect(wide.dropped.isEmpty)
        // The rail's glyphs are the last to yield: nothing of them goes before the hints have.
        for width in stride(from: 1400.0, through: 300.0, by: -10) {
            let resolved = StatusBarMetrics.resolve(content, barWidth: width)
            if resolved.dropped.contains(.railReview) || resolved.dropped.contains(.railPorts) {
                #expect(resolved.dropped.contains(.hintKeys))
                #expect(resolved.dropped.contains(.diff))
            }
        }
        let withRail = StatusBarMetrics.widths(content, dropped: [])
        content.rail = nil
        let without = StatusBarMetrics.widths(content, dropped: [])
        #expect(withRail.right > without.right)
        #expect(withRail.left == without.left)
        // Dropping the review and the ports narrows it.
        content.rail = RailBarSummary(facts: facts, keeps: .whole)
        #expect(
            StatusBarMetrics.widths(content, dropped: [.railReview, .railPorts]).right
                < StatusBarMetrics.widths(content, dropped: []).right
        )
    }

    // MARK: The strip

    @Test func theStripListsTheCardsWithSomethingAndAlwaysTheActions() {
        let empty = RailStrip.items(RailFacts(), parked: false)
        #expect(empty.map(\.kind) == [.summary, .pulls, .diff, .opinion, .tackle, .park])
        let full = RailStrip.items(
            RailFacts(pull: .failing, pullCount: 2, issues: 1, ports: 2, looseEnds: 2), parked: false
        )
        #expect(full.map(\.kind) == [.summary, .pulls, .issues, .ports, .looseEnds, .diff, .opinion, .tackle, .park])
        #expect(full.first { $0.kind == .pulls }?.dot == .fail)
        #expect(full.first { $0.kind == .pulls }?.count == 2)
        #expect(full.first { $0.kind == .looseEnds }?.dot == .attention)
        #expect(RailStrip.items(RailFacts(pull: .quiet, pullCount: 1), parked: false)[1].dot == nil)
        #expect(RailStrip.items(RailFacts(), parked: true).last?.title == "Unpark")
    }

    @Test func theSummaryGlyphWearsAPurpleDotWhileTheSessionAsksYou() {
        let asking = RailStrip.items(RailFacts(sessionAsks: true), parked: false)
        #expect(asking.first { $0.kind == .summary }?.dot == .ask)
        #expect(RailStrip.items(RailFacts(), parked: false).first { $0.kind == .summary }?.dot == nil)
    }

    @Test func aPRsDotIsRedAmberOrGreenAndAQuietOneHasNone() {
        #expect(RailPRState.failing.dot == .fail)
        #expect(RailPRState.changes.dot == .attention)
        #expect(RailPRState.running.dot == .attention)
        #expect(RailPRState.green.dot == .ok)
        #expect(RailPRState.quiet.dot == nil)
    }

    @Test func tackleIsLockedWhileNothingIsLeft() {
        #expect(RailStrip.items(RailFacts(), parked: false).first { $0.kind == .tackle }?.locked != nil)
        #expect(RailStrip.items(RailFacts(looseEnds: 1), parked: false).first { $0.kind == .tackle }?.locked == nil)
    }

    @Test func aFlyoutsCommandIsRailFlyoutWithItsKindAndTheActionsAreTheDocksOwn() {
        let items = RailStrip.items(RailFacts(issues: 1), parked: false)
        for item in items where item.kind.opensFlyout {
            #expect(item.command == "rail.flyout" && item.arguments == [item.kind.rawValue])
        }
        #expect(items.first { $0.kind == .diff }?.command == "overlay.diff")
        #expect(items.first { $0.kind == .park }?.command == "session.park")
        for item in items {
            #expect(Commands.spec(item.command) != nil, "\(item.command)")
        }
    }

    @Test func jAndKStepThroughTheFlyoutsAndWrap() {
        let kinds = RailStrip.flyouts(RailStrip.items(RailFacts(issues: 1, ports: 1), parked: false))
        #expect(kinds == [.summary, .pulls, .issues, .ports])
        #expect(RailStrip.step(from: nil, by: 1, in: kinds) == .summary)
        #expect(RailStrip.step(from: nil, by: -1, in: kinds) == .ports)
        #expect(RailStrip.step(from: .summary, by: 1, in: kinds) == .pulls)
        #expect(RailStrip.step(from: .ports, by: 1, in: kinds) == .summary)
        #expect(RailStrip.step(from: .summary, by: -1, in: kinds) == .ports)
        #expect(RailStrip.step(from: .ports, by: 1, in: []) == nil)
    }

    // MARK: The drawer

    @Test func theDrawerRestsAtThirtyAndTheCardSnapIsTheHandleTheCardAndTheInset() {
        #expect(RailDrawer.height(.rest, area: 540) == 30)
        #expect(RailDrawer.height(.card, area: 540) == 162)
        #expect(RailDrawer.height(.full, area: 540) == 540)
        // 30 for the handle, 124 for the card, 8 under it.
        #expect(RailDrawer.cardSnapHeight == 30 + NextUp.cardHeight + 8)
        // A short window keeps most of its terminal.
        #expect(RailDrawer.height(.card, area: 200) == 120)
    }

    @Test func onlyTheCardResizesTheTerminal() {
        #expect(RailDrawer.reserve(.rest, area: 540) == 30)
        #expect(RailDrawer.reserve(.card, area: 540) == 162)
        // Full lies over the terminal and keeps the handle's slot: the terminal is not resized, so no reflow.
        #expect(RailDrawer.reserve(.full, area: 540) == 30)
    }

    @Test func aDragSettlesOnTheNearestSnapWhereItIsReleased() {
        #expect(RailDrawer.snap(releasedAt: 40, area: 540) == .rest)
        #expect(RailDrawer.snap(releasedAt: 150, area: 540) == .card)
        #expect(RailDrawer.snap(releasedAt: 340, area: 540) == .card)
        #expect(RailDrawer.snap(releasedAt: 360, area: 540) == .full)
        #expect(RailDrawer.snap(releasedAt: 540, area: 540) == .full)
        // Dragging up grows it, within the handle and the area.
        #expect(RailDrawer.dragged(from: 30, by: -200, area: 540) == 230)
        #expect(RailDrawer.dragged(from: 30, by: 100, area: 540) == 30)
        #expect(RailDrawer.dragged(from: 162, by: -900, area: 540) == 540)
    }

    @Test func zrToggleRestAndTheCardAndFInTheOpenDrawerToggleFull() {
        #expect(RailDrawer.toggled(.rest) == .card)
        #expect(RailDrawer.toggled(.card) == .rest)
        #expect(RailDrawer.toggled(.full) == .rest)
        #expect(RailDrawer.fullToggled(.card) == .full)
        #expect(RailDrawer.fullToggled(.full) == .card)
        #expect(RailDrawer.fullToggled(.rest) == .rest)
    }

    // MARK: The handle

    private let baseline = RailFacts(
        asking: 1, pull: .failing, pullCount: 1, pullsNeedingYou: 1, pullWords: "#44 failing: lint", ports: 2,
        looseEnds: 2, changesRequested: true
    )

    @Test func theBaselineAt560IsThreeChipsAndOnlyAsksIsColoured() {
        let chips = RailHandle.chips(baseline, width: 560)
        #expect(chips.map(\.kind) == [.asks, .pull, .looseEnds])
        #expect(chips.map(\.tone) == [.ask, .plain, .plain])
        #expect(chips.map(\.count) == [1, nil, 2])
        #expect(chips[1].state == .failing)
        // Two things need you (the question and the failing check): no word.
        #expect(chips.allSatisfy { $0.word == nil })
    }

    @Test func chipsFitTheWidthByCapacity() {
        #expect(RailHandle.chips(baseline, width: 720).count == 4)
        #expect(RailHandle.chips(baseline, width: 640).count == 4)
        #expect(RailHandle.chips(baseline, width: 560).count == 3)
        #expect(RailHandle.chips(baseline, width: 480).count == 3)
        #expect(RailHandle.chips(baseline, width: 479).count == 2)
        #expect(RailHandle.chips(baseline, width: 400).count == 2)
        #expect(RailHandle.chips(baseline, width: 320).count == 2)
        #expect(RailHandle.chips(baseline, width: 400).map(\.kind) == [.asks, .pull])
    }

    @Test func aSingleThingThatNeedsYouGetsOneShortWordAndTheColour() {
        let asks = RailFacts(asking: 1, pull: .green, pullCount: 1, pullWords: "#44 checks passed")
        let askChips = RailHandle.chips(asks, width: 560)
        #expect(askChips.first?.word == "asks" && askChips.first?.tone == .ask)
        #expect(askChips.last?.tone == .plain && askChips.last?.word == nil)
        let failing = RailHandle.chips(RailFacts(pull: .failing, pullCount: 1, pullWords: "#44 failing"), width: 480)
        #expect(failing.first?.word == "failing" && failing.first?.tone == .fail)
        let changes = RailHandle.chips(RailFacts(pull: .changes, pullCount: 1), width: 480)
        #expect(changes.first?.word == "changes" && changes.first?.tone == .attention)
        // Loose ends say it with the flag and the number; no word.
        let loose = RailHandle.chips(RailFacts(looseEnds: 3), width: 480)
        #expect(loose.first?.word == nil && loose.first?.tone == .attention)
    }

    @Test func noChipHasMoreThanOneWordAndNoWordComesWithoutTheOnlyOne() {
        for facts in [baseline, RailFacts(asking: 3), RailFacts(pull: .running, pullCount: 1), RailFacts(ports: 1)] {
            for width in [320.0, 400, 480, 560, 720] {
                let words = RailHandle.chips(facts, width: width).compactMap(\.word)
                #expect(words.count <= 1)
                for word in words {
                    #expect(!word.contains(" "))
                }
            }
        }
        // A colour belongs to at most one chip.
        for width in [320.0, 400, 480, 560, 720] {
            #expect(RailHandle.chips(baseline, width: width).count { $0.tone != .plain } <= 1)
        }
    }

    @Test func theWordIsKeptWhenTheChipThatNeedsYouWasCutOff() {
        // Four candidates, room for two: the asks and the failing PR show; nothing is coloured twice.
        let chips = RailHandle.chips(baseline, width: 400)
        #expect(chips.count { $0.tone != .plain } == 1)
    }

    @Test func chipsAreOrderedByUrgencyAndEveryOneHasAFullSentence() {
        let facts = RailFacts(
            asking: 3, pull: .green, pullCount: 14, pullsNeedingYou: 0, pullWords: "#51 checks passed", ports: 1,
            looseEnds: 1
        )
        let chips = RailHandle.chips(facts, width: 720)
        // asks, then looseEnds (amber needs you) ahead of a quiet PR? No: a PR is ranked above counts.
        #expect(chips.map(\.kind) == [.asks, .pull, .looseEnds, .ports])
        for chip in chips {
            #expect(chip.sentence.count > 12, "\(chip.kind)")
        }
        #expect(chips[0].sentence == "3 sessions ask you")
        #expect(chips[1].count == 14)
        #expect(chips[1].sentence.hasPrefix("14 pull requests"))
        #expect(RailHandle.chips(RailFacts(asking: 1), width: 560)[0].sentence == "1 session asks you")
    }

    @Test func aFailingPRRanksAboveALooseEndAndBelowAnAsk() {
        let facts = RailFacts(asking: 1, pull: .failing, pullCount: 1, ports: 1, looseEnds: 5)
        #expect(RailHandle.chips(facts, width: 720).map(\.kind) == [.asks, .pull, .looseEnds, .ports])
        let quietPR = RailFacts(pull: .green, pullCount: 1, ports: 1, looseEnds: 5)
        #expect(RailHandle.chips(quietPR, width: 720).map(\.kind) == [.pull, .looseEnds, .ports])
    }

    @Test func nothingToSayIsNoChips() {
        #expect(RailHandle.chips(RailFacts(), width: 560).isEmpty)
    }

    // MARK: PR state

    @Test func prStatesComeFromThePilotsRankingAndTheWorstWins() {
        #expect(RailPRState.of(.failing(2)) == .failing)
        #expect(RailPRState.of(.conflicted("behind main")) == .failing)
        #expect(RailPRState.of(.changes(1)) == .changes)
        #expect(RailPRState.of(.pending) == .running)
        #expect(RailPRState.of(.green) == .green)
        #expect(RailPRState.of(.passing) == .green)
        #expect(RailPRState.of(.draft) == .quiet)
        #expect(RailPRState.of(.closed(merged: true)) == nil)
        #expect(RailPRState.worst([.green, .changes, .running]) == .changes)
        #expect(RailPRState.worst([.green, .failing, .changes]) == .failing)
        #expect(RailPRState.worst([]) == nil)
    }

    // MARK: Narrow bars

    @Test func aNarrowBarKeepsTheModeAndTheRailsSummaryAndDropsTheCrumbFirst() {
        var content = StatusBarContent(mode: "NORMAL")
        content.sessionKey = "ef"
        content.stepper = StatusStepper(number: 1, count: 5)
        content.crumb = StatusCrumb(host: nil, repo: "docs-toolkit", folder: "fix-anchors-redirects", pr: 44)
        content.hints = [.init(key: "F", label: "keys"), .init(key: "?", label: "help")]
        content.rail = RailBarSummary(
            facts: RailFacts(pull: .failing, pullCount: 2, ports: 2, looseEnds: 4, changesRequested: true),
            keeps: .whole
        )
        for width in stride(from: 700.0, through: 380, by: -20) {
            let resolved = StatusBarMetrics.resolve(content, barWidth: width)
            #expect(!resolved.overflow, "overflows at \(width)")
        }
        let tight = StatusBarMetrics.resolve(content, barWidth: 400)
        #expect(tight.dropped.contains(.crumb) && tight.dropped.contains(.stepper))
        #expect(!tight.dropped.contains(.railReview) || tight.dropped.contains(.railPorts))
        // The wide bar drops none of the narrow steps.
        let wide = StatusBarMetrics.resolve(content, barWidth: 1400)
        #expect(wide.dropped.isDisjoint(with: [.railReview, .railPorts, .stepper, .crumb]))
        // The narrow steps are the last, but for the update's dot, which needs an action and goes after them.
        let last = Array(StatusBarLadder.Step.allCases.dropLast().suffix(4))
        #expect(last == [.railReview, .railPorts, .stepper, .crumb])
    }

    @Test func theTitleBarsZenButtonHasRoomOnlyWhereTheRowDoes() {
        // A row of view tabs fills the strip until 900.
        #expect(TitleBarGeometry.zenButton(width: 1200, tabsAreRow: true) == .inline)
        #expect(TitleBarGeometry.zenButton(width: 988, tabsAreRow: true) == .inline)
        #expect(TitleBarGeometry.zenButton(width: 900, tabsAreRow: true) == .inline)
        #expect(TitleBarGeometry.zenButton(width: 899, tabsAreRow: true) == .none)
        #expect(TitleBarGeometry.zenButton(width: 780, tabsAreRow: true) == .none)
        // The switcher has room down to 460, then the button folds with the pin.
        #expect(TitleBarGeometry.zenButton(width: 700, tabsAreRow: false) == .inline)
        #expect(TitleBarGeometry.zenButton(width: 460, tabsAreRow: false) == .inline)
        #expect(TitleBarGeometry.zenButton(width: 459, tabsAreRow: false) == .overflow)
        #expect(TitleBarGeometry.zenButton(width: 340, tabsAreRow: false) == .overflow)
    }
}
