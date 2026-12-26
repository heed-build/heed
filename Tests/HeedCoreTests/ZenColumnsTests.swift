import Foundation
@testable import HeedCore
import Testing

struct ZenColumnsTests {
    @Test func bothRailsFrom900AndTheContextYieldsFirst() {
        let wide = ZenColumns.at(width: 1440)
        #expect(wide.sessionsRail == 140 && wide.contextRail == 140 && !wide.chips && !wide.sessionsRow)
        #expect(ZenColumns.at(width: 900).contextRail == 140)
        let narrow = ZenColumns.at(width: 899)
        #expect(narrow.contextRail == 0 && narrow.sessionsRail == 120 && narrow.chips && !narrow.sessionsRow)
        #expect(ZenColumns.at(width: 800).sessionsRail == 120)
        let row = ZenColumns.at(width: 799)
        #expect(row.sessionsRow && row.sessionsRail == 0 && row.contextRail == 0 && row.chips)
        #expect(ZenColumns.at(width: 320).sessionsRow)
    }

    @Test func theTerminalKeepsWhatTheRailsLeave() {
        #expect(ZenColumns.at(width: 900).terminalWidth(window: 900) == 620)
        #expect(ZenColumns.at(width: 1440).terminalWidth(window: 1440) == 1160)
        #expect(ZenColumns.at(width: 720).terminalWidth(window: 720) == 720)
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
