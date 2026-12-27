import Foundation
@testable import HeedCore
import Testing

struct ZenColumnsTests {
    /// The real cell is measured; the tests assume JetBrains Mono's 7.2 points: a column of 120 is 892 points.
    private let column = ZenColumns.terminalColumn()

    @Test func bothRailsFrom900AndTheContextYieldsFirst() {
        #expect(ZenColumns.at(width: 900).contextRail == 140 && ZenColumns.at(width: 900).sessionsRail == 140)
        let slim = ZenColumns.at(width: 1100)
        #expect(slim.sessionsRail == 140 && slim.contextRail == 140 && !slim.chips && slim.form == .lines)
        let narrow = ZenColumns.at(width: 899)
        #expect(narrow.contextRail == 0 && narrow.sessionsRail == 120 && narrow.chips && !narrow.sessionsRow)
        #expect(ZenColumns.at(width: 800).sessionsRail == 120)
        let row = ZenColumns.at(width: 799)
        #expect(row.sessionsRow && row.sessionsRail == 0 && row.contextRail == 0 && row.chips)
        #expect(ZenColumns.at(width: 320).sessionsRow)
    }

    @Test func theTerminalColumnIs120ColumnsOfTheCellAndItsPadding() {
        #expect(column == 892)
        #expect(ZenColumns.terminalColumn(cell: 7.5) == 928)
        #expect(ZenColumns.terminalColumn(cell: 7.0) == 868)
        #expect(ZenColumns.compositionMax() == 1492)
    }

    @Test func railsStayBuiltUntil1180ThenGrowAsLines() {
        #expect(ZenColumns.at(width: 1179).sessionsRail == 140)
        let start = ZenColumns.at(width: 1180)
        // 144 at 1180: (1180 - 892) / 2, a few points over the slim 140, so nothing jumps.
        #expect(start.sessionsRail == 144 && start.contextRail == 144 && start.gutter == 0 && start.form == .lines)
        #expect(start.terminalWidth(window: 1180) == 892)
        let wider = ZenColumns.at(width: 1280)
        #expect(wider.sessionsRail == 194 && wider.contextRail == 194 && wider.form == .lines)
        #expect(wider.sessionsShowKey && !start.sessionsShowKey && !ZenColumns.at(width: 1100).sessionsShowKey)
        #expect(wider.terminalWidth(window: 1280) == column)
    }

    @Test func cardsStartAt1336() {
        let cards = ZenColumns.at(width: 1336)
        #expect(cards.sessionsRail == 222 && cards.form == .cards && cards.gutter == 0)
        #expect(ZenColumns.at(width: 1331).form == .lines && ZenColumns.at(width: 1332).form == .cards)
        let wide = ZenColumns.at(width: 1440)
        #expect(wide.sessionsRail == 274 && wide.contextRail == 274 && wide.form == .cards && wide.gutter == 0)
        #expect(wide.terminalWidth(window: 1440) == 892)
    }

    @Test func pastTheCompositionTheRailsLeaveTheEdgesAndTheTerminalStaysAColumn() {
        for width in [1728.0, 2056, 2560] {
            let columns = ZenColumns.at(width: width)
            #expect(columns.sessionsRail == 300 && columns.contextRail == 300 && columns.form == .cards)
            #expect(columns.gutter == ((width - 1492) / 2).rounded(.down))
            let terminal = columns.terminalWidth(window: width)
            #expect(terminal >= column && terminal <= column + 1)
            // Both sides carry the same field: the composition is centred.
            #expect(abs(2 * columns.gutter + columns.sessionsRail + columns.contextRail + terminal - width) < 0.001)
        }
        #expect(ZenColumns.at(width: 1492).gutter == 0 && ZenColumns.at(width: 1492).sessionsRail == 300)
        #expect(ZenColumns.at(width: 1728).gutter == 118)
        #expect(ZenColumns.at(width: 2056).gutter == 282)
        #expect(ZenColumns.at(width: 2560).gutter == 534)
    }

    @Test func splitPanesEachGetTheirOwn120ColumnsAndTheGuttersShrinkFirst() {
        #expect(ZenColumns.terminalColumn(panes: 1) == column)
        #expect(ZenColumns.terminalColumn(panes: 2) == 2 * column + 1)
        #expect(ZenColumns.terminalColumn(panes: 3) == 3 * column + 2)
        // One pane is the ladder as it was.
        for width in [1440.0, 1728, 2056, 2560] {
            #expect(ZenColumns.at(width: width, panes: 1) == ZenColumns.at(width: width))
        }
        // 2056, two panes: no gutter, rails at their minimum, the terminal takes the rest (each pane ~123 columns).
        let two = ZenColumns.at(width: 2056, panes: 2)
        #expect(two.gutter == 0 && two.sessionsRail == 140 && two.terminalWidth(window: 2056) == 1776)
        // 2560, two panes: the room is more than both columns and rails need, so the gutters appear, centred.
        let wide = ZenColumns.at(width: 2560, panes: 2)
        #expect(wide.sessionsRail == 300 && wide.gutter == ((2560 - 600 - 1785) / 2).rounded(.down) && wide.gutter > 0)
        #expect(abs(2 * wide.gutter + wide.sessionsRail + wide.contextRail + wide.terminalWidth(window: 2560) - 2560) <
            0.001)
        #expect(ZenColumns.at(width: 2560, panes: 3).gutter == 0)
        // 1440 and 1728: rails give way to the panes until 140, never below, panes shrink after that.
        for panes in 1 ... 3 {
            for width in [1440.0, 1728, 2056, 2560] {
                let columns = ZenColumns.at(width: width, panes: panes)
                #expect(columns.sessionsRail >= 140 && columns.sessionsRail <= 300)
                let paneWidth = columns.terminalWidth(window: width) / Double(panes)
                // A pane is never wider than its 120 columns plus a pixel, and while there is a gutter all are.
                #expect(paneWidth <= column + 1)
                if columns.gutter > 0 { #expect(paneWidth >= column) }
                #expect(columns.composition(window: width) == width - 2 * columns.gutter)
            }
        }
        #expect(ZenColumns.at(width: 1440, panes: 2).terminalWidth(window: 1440) == 1160)
        #expect(ZenColumns.at(width: 1728, panes: 3).sessionsRail == 140)
    }

    @Test func aWiderCellWidensTheColumnAndTheCompositionTogether() {
        let big = ZenColumns.at(width: 1728, cell: 9)
        #expect(ZenColumns.terminalColumn(cell: 9) == 1108)
        #expect(big.sessionsRail == 300 && big.gutter == ((1728 - 600 - 1108) / 2).rounded(.down))
    }

    @Test func theTerminalKeepsWhatTheRailsLeave() {
        #expect(ZenColumns.at(width: 900).terminalWidth(window: 900) == 620)
        #expect(ZenColumns.at(width: 1100).terminalWidth(window: 1100) == 820)
        #expect(ZenColumns.at(width: 720).terminalWidth(window: 720) == 720)
        #expect(ZenColumns.bare.terminalWidth(window: 500) == 500)
    }

    @Test func theCardCapIsSixAndTheLineCapEight() {
        #expect(ZenSessionRail.cap(for: .cards) == 6 && ZenSessionRail.cap(for: .lines) == 8)
    }

    @Test func fieldsArePureBlackAndWhite() {
        #expect(ZenField.hex(dark: true) == "000000")
        #expect(ZenField.hex(dark: false) == "ffffff")
        #expect(TerminalPalette.zen(dark: true).background == "000000")
        #expect(TerminalPalette.zen(dark: false).background == "ffffff")
        // Only the pane's background changes: the text and the colours are heed's own.
        #expect(TerminalPalette.zen(dark: true).foreground == TerminalPalette.dark.foreground)
        #expect(TerminalPalette.zen(dark: false).ansi == TerminalPalette.light.ansi)
        #expect(TerminalPalette.zen(dark: true).ghosttyColors.contains("background = 000000"))
        #expect(TerminalPalette.dark.ghosttyColors.contains("background = 0c0d0f"))
    }
}

struct ZenSessionRailTests {
    private func lines(_ count: Int, current: Int = 0, asking: Set<Int> = []) -> [ZenSessionLine] {
        (0 ..< count).map {
            ZenSessionLine(
                id: "s\($0)",
                title: "Session \($0)",
                state: asking.contains($0) ? .asking : .idle,
                current: $0 == current
            )
        }
    }

    @Test func fewerThanTheCapShowAllWithNoMore() {
        let rail = ZenSessionRail.make(lines(5))
        #expect(rail.lines.count == 5 && rail.more == 0 && !rail.moreNeedYou)
    }

    @Test func twelveSessionsAreEightLinesAndPlusFour() {
        let rail = ZenSessionRail.make(lines(12))
        #expect(rail.lines.count == 8 && rail.more == 4)
        #expect(rail.lines.map(\.id) == (0 ..< 8).map { "s\($0)" })
    }

    @Test func openShowsEveryoneInOrderAndTheToggleSaysHow() {
        let closed = ZenSessionRail.make(lines(12, asking: [9]))
        #expect(closed.hasToggle && closed.toggleLabel == "+4 more" && closed.toggleHelp == "Show all 12 sessions")
        #expect(closed.toggleSpoken == "Show all 12 sessions, 4 more, some of them need you")
        let open = ZenSessionRail.make(lines(12, asking: [9]), expanded: true)
        #expect(open.lines.map(\.id) == (0 ..< 12).map { "s\($0)" } && open.more == 0 && open.expanded)
        #expect(open.hasToggle && open.toggleLabel == "show fewer" && open.toggleHelp == "Show fewer")
        // Few enough to fit: no toggle either way.
        #expect(!ZenSessionRail.make(lines(5)).hasToggle && !ZenSessionRail.make(lines(5), expanded: true).hasToggle)
        #expect(ZenSessionRail.expandKey.hasPrefix("zen:") && ZenGroup.isZenFold(ZenSessionRail.expandKey))
        // Closed again, the one in view is still never the hidden one.
        #expect(ZenSessionRail.make(lines(12, current: 10)).lines.contains { $0.current })
    }

    @Test func theCurrentSessionIsNeverTheHiddenOne() {
        let rail = ZenSessionRail.make(lines(12, current: 10))
        #expect(rail.lines.count == 8 && rail.lines.last?.id == "s10" && rail.more == 4)
        #expect(rail.lines.filter(\.current).count == 1)
    }

    @Test func aHiddenAskColoursThePlusN() {
        #expect(ZenSessionRail.make(lines(12, asking: [9])).moreNeedYou)
        #expect(!ZenSessionRail.make(lines(12, asking: [2])).moreNeedYou)
    }

    @Test func needsYouIsAskingOrBlocked() {
        #expect(ZenSessionLine(id: "a", title: "t", state: .asking, current: false).needsYou)
        #expect(ZenSessionLine(id: "a", title: "t", state: .blocked, current: false).needsYou)
        #expect(!ZenSessionLine(id: "a", title: "t", state: .working, current: false).needsYou)
    }

    @Test func theRowSaysWhereTheCurrentOneIs() {
        let row = ZenSessionRail.row(lines(12, current: 1))
        #expect(row?.position == "2 of 12" && row?.line.id == "s1")
        #expect(ZenSessionRail.row([]) == nil)
    }

    @Test func everyLineHasASpokenSentence() {
        let line = ZenSessionLine(id: "a", title: "Fix the loop", state: .asking, current: true)
        #expect(line.spoken == "Fix the loop, asks you a question, the session in view")
    }
}

struct ZenContextTests {
    private func pull(
        _ number: Int,
        _ mark: ZenPullLine.Mark,
        passed: Int = 0,
        failed: Int = 0,
        pending: Int = 0
    ) -> ZenPullLine {
        ZenPullLine(number: number, mark: mark, passed: passed, failed: failed, pending: pending)
    }

    @Test func pullsAreWorstFirstThreeThenPlusN() {
        let pulls = ZenPulls.make([
            pull(55, .ready), pull(53, .running), pull(44, .changes), pull(48, .failing), pull(51, .failing),
        ])
        #expect(pulls.lines.map(\.number) == [48, 51, 44])
        #expect(pulls.more == 2)
        #expect(ZenPulls.make([pull(1, .ready)]).more == 0)
    }

    @Test func aPullLineIsNumberMarkAndChecks() {
        let line = pull(44, .failing, passed: 3, failed: 1, pending: 1)
        #expect(line.note == "3/5" && line.mark.glyph == "✗")
        #expect(line.spoken == "Pull request 44 has a failing check, 3/5")
        #expect(ZenPullLine(number: 9, mark: .waiting, passed: 0, failed: 0, pending: 0, isDraft: true).note == "draft")
    }

    @Test func theMarkFollowsTheChecks() {
        #expect(ZenPullLine.mark(failed: 1, pending: 1, changesRequested: true, ready: false) == .failing)
        #expect(ZenPullLine.mark(failed: 0, pending: 1, changesRequested: true, ready: false) == .changes)
        #expect(ZenPullLine.mark(failed: 0, pending: 2, changesRequested: false, ready: false) == .running)
        #expect(ZenPullLine.mark(failed: 0, pending: 0, changesRequested: false, ready: true) == .ready)
        #expect(ZenPullLine.mark(failed: 0, pending: 0, changesRequested: false, ready: false) == .waiting)
    }

    private let steps: [(title: String, state: PlanStepState, needsYou: Bool)] = [
        ("Read", .done, false), ("Reproduce", .done, false), ("Cache the lookup", .current, false), (
            "Ship",
            .next,
            false
        ),
    ]

    @Test func thePlanLineIsTheCurrentStep() {
        let line = ZenPlanLine.make(steps: steps, working: true)
        #expect(line?.fraction == "3/4" && line?.step == "Cache the lookup" && line?.tone == .moving)
        #expect(ZenPlanLine.make(steps: steps, working: false)?.tone == .rest)
        #expect(ZenPlanLine.make(steps: [], working: true) == nil)
    }

    @Test func aStepThatWaitsOnYouIsPurple() {
        var waiting = steps
        waiting[2].needsYou = true
        #expect(ZenPlanLine.make(steps: waiting, working: false)?.tone == .waiting)
        #expect(ZenPlanLine.make(steps: waiting, working: true)?.tone == .waiting)
    }

    @Test func aFinishedPlanDoesNotMove() {
        let done: [(title: String, state: PlanStepState, needsYou: Bool)] = [("A", .done, false), ("B", .done, false)]
        let line = ZenPlanLine.make(steps: done, working: true)
        #expect(line?.fraction == "2/2" && line?.tone == .rest)
    }

    @Test func theSummaryIsItsFirstSentence() {
        #expect(ZenSummary.sentence("Stops the redirect loop. It also adds a test.") == "Stops the redirect loop.")
        #expect(ZenSummary.sentence("Stops the loop.\nSecond line.") == "Stops the loop.")
        #expect(ZenSummary.sentence("Bumps v1.2 of the parser. Done.") == "Bumps v1.2 of the parser.")
        #expect(ZenSummary.sentence("No full stop at all") == "No full stop at all")
        #expect(ZenSummary.sentence("   ") == nil && ZenSummary.sentence(nil) == nil)
    }

    @Test func aLongSentenceIsCutAtAWordWithAnEllipsis() {
        let long = "Redirect targets are now checked against the headings they point at, page by page, on every build of the site."
        let short = ZenSummary.sentence(long)
        #expect(short == "Redirect targets are now checked against the headings they…")
        #expect((short?.count ?? 0) <= ZenSummary.maxCharacters)
    }

    @Test func contextIsEmptyWithNothingToSay() {
        #expect(ZenContext(summary: nil, pulls: ZenPulls.make([]), plan: nil, looseEnds: 0).isEmpty)
        #expect(!ZenContext(summary: nil, pulls: ZenPulls.make([]), plan: nil, looseEnds: 2).isEmpty)
    }
}

struct ZenStatusLineTests {
    private func line(
        mode: String = "NORMAL", asks: Int = 0, failing: Int = 0, first: String? = nil, notice: String? = nil,
        chips: [ZenChip] = []
    ) -> ZenStatusLine {
        ZenStatusLine.make(
            mode: mode, key: "ul", repo: "docs-builder", branch: "fix-redirect-loop", asks: asks,
            failingChecks: failing,
            firstFailing: first, notice: notice, chips: chips
        )
    }

    @Test func theModePillIsThereInEveryMode() {
        for mode in ["NORMAL", "INSERT", "COMMAND", "VISUAL", "HINT", "FILTER"] {
            #expect(line(mode: mode).mode == mode)
        }
    }

    @Test func keyAndCrumb() {
        let status = line()
        #expect(status.key == "ul" && status.crumb == "docs-builder / fix-redirect-loop" && status.attention == nil)
        #expect(ZenStatusLine.crumb(repo: "repo", branch: "repo") == "repo")
        #expect(ZenStatusLine.crumb(repo: nil, branch: nil) == nil)
    }

    @Test func atMostOneAttentionItemAnAskFirst() {
        #expect(line(asks: 1, failing: 2).attention?.kind == .ask)
        #expect(line(failing: 1, first: "lint").attention?.text == "✗ lint")
        #expect(line(failing: 2).attention?.text == "✗ 2")
        #expect(line(asks: 1, failing: 1, notice: "Zen: zQ leaves").attention?.kind == .notice)
    }

    @Test func chipsAreTheThreeFactsThatMatter() {
        let chips = ZenChip.make(asks: 1, failingPulls: 1, looseEnds: 2)
        #expect(chips.map(\.text) == ["? 1", "⑂✗", "⚑ 2"])
        #expect(ZenChip.make(asks: 0, failingPulls: 0, looseEnds: 0).isEmpty)
        #expect(ZenChip.make(asks: 0, failingPulls: 0, looseEnds: 3).map(\.kind) == [.looseEnds])
        #expect(chips.allSatisfy { !$0.spoken.isEmpty })
    }

    @Test func withChipsTheyCarryTheAskNotTheAttentionItem() {
        let chips = ZenChip.make(asks: 1, failingPulls: 0, looseEnds: 0)
        let status = line(asks: 1, chips: chips)
        #expect(status.chips == chips && status.attention == nil)
        #expect(line(notice: "pinned", chips: chips).attention?.kind == .notice)
    }
}

struct ZenPaneGeometryTests {
    /// The split that jumped: a focus change must move nothing, with or without a tab bar, in Zen or out of it.
    @Test func focusNeverChangesAPanesMeasures() {
        for tabs in [1, 2, 5] {
            for panes in [1, 2, 4] {
                for flat in [false, true] {
                    let focused = PaneChrome.metrics(paneFocused: true, tabCount: tabs, paneCount: panes, flat: flat)
                    let other = PaneChrome.metrics(paneFocused: false, tabCount: tabs, paneCount: panes, flat: flat)
                    #expect(focused == other, "tabs \(tabs) panes \(panes) flat \(flat)")
                }
            }
        }
    }

    @Test func theHeaderRowIsOneHeightForTheTab() {
        // No bar: the focused pane's controls live in the header, and every header has room for them.
        #expect(PaneChrome.headerHeight(tabCount: 1) == PaneChrome.headerHeightWithTools)
        #expect(PaneChrome.headerHeight(tabCount: 3) == PaneChrome.headerHeightWithBar)
        #expect(PaneChrome.headerHeightWithTools >= PaneChrome.headerHeightWithBar)
    }

    @Test func zenHasNoRingAndNoMargin() {
        for focused in [true, false] {
            for insert in [true, false] {
                #expect(PaneChrome.ring(paneFocused: focused, insert: insert, flat: true) == .none)
            }
        }
        #expect(PaneChrome.inset(flat: true) == 0)
        #expect(PaneChrome.inset(flat: false) == PaneChrome.ringWidth)
        #expect(PaneChrome.ring(paneFocused: true, insert: true, flat: false) == .input)
    }

    @Test func aLoneZenPaneIsTheTerminalAloneAndSplitPanesAllHaveHeaders() {
        #expect(!PaneChrome.showsHeader(flat: true, paneCount: 1))
        #expect(PaneChrome.showsHeader(flat: true, paneCount: 2))
        #expect(PaneChrome.showsHeader(flat: false, paneCount: 1))
    }
}

struct ZenContextGroupsTests {
    private func finished(_ count: Int) -> [ZenFinishedLine] {
        (0 ..< count).map {
            ZenFinishedLine(
                ref: PullRef(repo: Repo(org: "o", name: "r"), number: $0),
                merged: $0 % 2 == 0,
                title: "t\($0)"
            )
        }
    }

    @Test func aGroupShowsFiveLinesThenPlusN() {
        let group = ZenFolded.make(finished(96))
        #expect(group.lines.count == 5 && group.total == 96 && group.more == 91)
        #expect(ZenFolded.make(finished(3)).more == 0)
        #expect(ZenFolded<ZenFinishedLine>.none.isEmpty)
    }

    @Test func theDisclosureLineSaysWhatIsFoldedAndRemembersPerSession() {
        #expect(ZenGroup.closed.label(count: 96, open: false) == "▸ 96 closed")
        #expect(ZenGroup.closed.label(count: 96, open: true) == "▾ 96 closed")
        #expect(ZenGroup.issues.label(count: 1, open: false) == "▸ 1 issue")
        #expect(ZenGroup.issues.label(count: 3, open: false) == "▸ 3 issues")
        #expect(ZenGroup.closed.foldKey(session: "s1") != ZenGroup.issues.foldKey(session: "s1"))
        #expect(ZenGroup.closed.foldKey(session: "s1") != ZenGroup.closed.foldKey(session: "s2"))
        for group in ZenGroup.allCases {
            #expect(ZenGroup.isZenFold(group.foldKey(session: "x")))
        }
        #expect(!ZenGroup.isZenFold("issues:s1"))
    }

    @Test func openIssuesComeBeforeClosedOnes() {
        let repo = Repo(org: "o", name: "r")
        let lines = [
            ZenIssueLine(ref: IssueRef(repo: repo, number: 1), closed: true, title: "a"),
            ZenIssueLine(ref: IssueRef(repo: repo, number: 2), closed: false, title: "b"),
            ZenIssueLine(ref: IssueRef(repo: repo, number: 3), closed: true, title: "c"),
        ]
        #expect(ZenIssueLine.ordered(lines).map(\.number) == [2, 1, 3])
    }

    @Test func theGroupsAloneMakeAContext() {
        let none = ZenContext(summary: nil, pulls: ZenPulls.make([]), plan: nil, looseEnds: 0)
        #expect(none.isEmpty)
        let some = ZenContext(
            summary: nil, pulls: ZenPulls.make([]), plan: nil, looseEnds: 0, finished: ZenFolded.make(finished(1))
        )
        #expect(!some.isEmpty)
    }
}

struct ZenCardDataTests {
    @Test func aPullCardSaysChecksReviewAndWhatIsReady() {
        let failing = ZenPullLine(
            number: 5472, mark: .failing, passed: 27, failed: 1, pending: 0, title: "Deflate", failedName: "build"
        )
        #expect(failing.status == "27/28 · build failing · no review")
        let ready = ZenPullLine(
            number: 5471, mark: .ready, passed: 32, failed: 0, pending: 0, review: .approved
        )
        #expect(ready.status == "32/32 · approved · ready to merge")
        let running = ZenPullLine(number: 1, mark: .running, passed: 27, failed: 0, pending: 1)
        #expect(running.status == "27/28 · 1 running · no review")
        let changes = ZenPullLine(
            number: 2,
            mark: .changes,
            passed: 30,
            failed: 0,
            pending: 0,
            review: .changesRequested
        )
        #expect(changes.status == "30/30 · all passed · changes requested")
    }

    @Test func aPullWithNothingKnownFallsBackToTheShorterForm() {
        let bare = ZenPullLine(number: 3, mark: .waiting, passed: 0, failed: 0, pending: 0)
        #expect(bare.status == "no review" && bare.title.isEmpty && bare.checkShares == (0, 0, 0))
        #expect(ZenPullLine(number: 3, mark: .waiting, passed: 0, failed: 0, pending: 0, isDraft: true)
            .status == "draft")
    }

    @Test func theChecksLineIsTheSharesOfPassedFailedAndRunning() {
        let line = ZenPullLine(number: 1, mark: .failing, passed: 2, failed: 1, pending: 1)
        #expect(line.checkShares == (0.5, 0.25, 0.25))
    }

    @Test func theCardSentenceNamesTheTitleAndTheStatus() {
        let line = ZenPullLine(number: 7, mark: .failing, passed: 1, failed: 1, pending: 0, title: "Fix it")
        #expect(line.cardSpoken.hasPrefix("Pull request 7 Fix it has a failing check, 1/2, 1 failing"))
    }

    @Test func thePlanCardKnowsProgressAndTheNextStep() {
        let steps: [(title: String, state: PlanStepState, needsYou: Bool)] = [
            ("a", .done, false), ("b", .done, false), ("c", .current, false), ("d", .next, false), ("e", .next, false),
        ]
        let plan = ZenPlanLine.make(steps: steps, working: true)
        #expect(plan?.done == 2 && plan?.next == "d" && plan?.progress == 0.4 && plan?.position == 3)
        let last = ZenPlanLine.make(steps: [("a", .done, false), ("b", .current, false)], working: true)
        #expect(last?.next == nil)
    }

    @Test func theCardSummaryIsLongerThanTheLinesAndNeverLongerThanFourLines() {
        let text = String(repeating: "word ", count: 60)
        let context = ZenContext(summary: text, pulls: ZenPulls.make([]), plan: nil, looseEnds: 0)
        #expect((context.summary?.count ?? 0) <= ZenSummary.maxCharacters)
        #expect((context.cardSummary?.count ?? 0) <= ZenSummary.maxCardCharacters)
        #expect((context.cardSummary?.count ?? 0) > (context.summary?.count ?? 0))
    }

    @Test func atMostThreeLooseEndsAreKept() {
        let context = ZenContext(
            summary: nil, pulls: ZenPulls.make([]), plan: nil, looseEnds: 9, looseEndTexts: ["a", "b", "c", "d"]
        )
        #expect(context.looseEndTexts == ["a", "b", "c"] && !context.isEmpty)
    }

    @Test func theFoldsReadAsCardLines() {
        #expect(ZenGroup.issues.cardLabel(count: 2, open: false) == "› 2 linked issues")
        #expect(ZenGroup.issues.cardLabel(count: 1, open: false) == "› 1 linked issue")
        #expect(ZenGroup.closed.cardLabel(count: 96, open: false) == "› 96 merged")
        #expect(ZenGroup.closed.cardLabel(count: 96, open: true, word: "merged or closed") == "⌄ 96 merged or closed")
    }

    @Test func aSessionLineCarriesItsKeyAndNote() {
        let line = ZenSessionLine(
            id: "a",
            title: "t",
            state: .asking,
            current: false,
            key: "ur",
            note: "asked a question"
        )
        #expect(line.key == "ur" && line.note == "asked a question")
    }
}

struct ZenSplitCountTests {
    private func leaf(_ id: String, _ role: PaneSpec.Role = .shell) -> PaneTree {
        .leaf(PaneSpec(id: id, role: role, title: id, directory: "/"))
    }

    @Test func sideBySideCountsTheWidestRow() {
        #expect(leaf("a").sideBySide == 1)
        #expect(PaneTree.split(.horizontal, leaf("a"), leaf("b"), ratio: 0.5).sideBySide == 2)
        let three = PaneTree.split(
            .horizontal,
            leaf("a"),
            .split(.horizontal, leaf("b"), leaf("c"), ratio: 0.5),
            ratio: 0.5
        )
        #expect(three.sideBySide == 3)
        // A vertical stack is one wide; beside a pane it is two.
        let stack = PaneTree.split(.vertical, leaf("a"), leaf("b"), ratio: 0.5)
        #expect(stack.sideBySide == 1)
        #expect(PaneTree.split(.horizontal, stack, leaf("c"), ratio: 0.5).sideBySide == 2)
        // The plan is text, not a terminal.
        #expect(PaneTree.split(.horizontal, leaf("a"), leaf("p", .plan), ratio: 0.5).sideBySide == 1)
    }

    @Test func zenHasNoRoundCornersAndOtherPagesKeepTheirs() {
        #expect(PaneChrome.roundedEdges(.all, flat: true).isEmpty)
        #expect(PaneChrome.roundedEdges(.all, flat: false) == .all)
        #expect(!PaneChrome.roundedEdges(.all, flat: true).roundsTopLeading)
    }

    @Test func theRunControlSaysRunOrTheTask() {
        #expect(RunSplit.zenLabel(.none) == "Run" && RunSplit.zenLabel(.idle) == "Run" && RunSplit
            .zenLabel(.held) == "Run")
        #expect(RunSplit.zenLabel(.failed(task: "test", age: "2m")) == "test")
        #expect(RunSplit
            .zenLabel(.running(task: "a-very-long-task-name-indeed", elapsed: "0:03")) == "a-very-long-tas…")
        #expect(RunSplit.zenEnabled(.none) && RunSplit.zenEnabled(.idle) && !RunSplit.zenEnabled(.held))
    }
}
