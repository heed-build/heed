import Foundation
@testable import HeedCore
import Testing

/// Round 2's rows: the tree under a row, the status pill, the right cluster's priority and the extra repos mark.
struct RailTreeTests {
    @Test(arguments: [false, true], [false, true])
    func theLineStartsAtTheParentGlyphsBottomPlusTheGapInBothDensities(dense: Bool, keys: Bool) throws {
        let parent = RailTree.parentGlyph(dense: dense, keysAlways: keys)
        // One child under a row of any height: the first sits wherever the parent's lines end.
        for rowHeight in [dense ? 28.0 : 46.0, 70.0] {
            let child = RailTree.childGlyph(dense: dense, keysAlways: keys, rowTop: rowHeight)
            let connector = try #require(RailTree.connector(parent: parent, children: [child]))
            #expect(connector.top == parent.maxY + 2)
            #expect(connector.x == parent.midX)
            // Centred under the glyph in its 20 pt column.
            #expect(connector.x == RailGrid.contentEdge + (keys ? RailGrid.numberSlot : 0) + 10)
        }
    }

    @Test func theElbowEndsAtTheChildGlyphsLeftEdgeAndTheLastChildEndsTheLine() throws {
        let parent = RailTree.parentGlyph(dense: false, keysAlways: false)
        let kids = (0 ..< 3).map { RailTree.childGlyph(dense: false, keysAlways: false, rowTop: 46 + Double($0) * 26) }
        let connector = try #require(RailTree.connector(parent: parent, children: kids))
        #expect(connector.branches.count == 3)
        for (branch, kid) in zip(connector.branches, kids) {
            #expect(branch.toX == kid.minX)
            #expect(branch.y == kid.midY)
            #expect(branch.fromX == connector.x)
        }
        #expect(connector.bottom == kids[2].midY)
        #expect(connector.branches.map(\.curved) == [false, false, true])
        // The child glyph starts under the parent's title: the line is left of it.
        #expect(connector.x < kids[0].minX)
    }

    @Test func noChildrenNoLine() {
        #expect(RailTree.connector(parent: RailTree.parentGlyph(dense: true, keysAlways: false), children: []) == nil)
    }

    @Test func aChildGlyphIsCentredInItsRowInBothDensities() {
        for dense in [false, true] {
            let glyph = RailTree.childGlyph(dense: dense, keysAlways: false, rowTop: 100)
            #expect(glyph.midY == 100 + RailTree.childHeight(dense: dense) / 2)
        }
        #expect(RailTree.childHeight(dense: false) == 26 && RailTree.childHeight(dense: true) < 26)
    }

    @Test func theLineIsOneHairlineOnTheGrid() {
        #expect(RailTree.lineWidth == 1)
        #expect(RailTree.gap == 2)
    }
}

struct RowPillTests {
    private static let now = Date(timeIntervalSince1970: 1_000_000)

    private func facts(
        _ state: AgentState, ago: Double = 3 * 3600, stalled: Int? = nil, agentless: Bool = false,
        unheard: Bool = false, reason: String? = nil
    ) -> RowPill.Facts {
        .init(
            state: state, unheard: unheard, agentless: agentless, stalledRounds: stalled, reason: reason,
            lastActivity: Self.now.addingTimeInterval(-ago), touched: Self.now.addingTimeInterval(-ago), now: Self.now
        )
    }

    @Test func eachStateHasItsPillAndWorkingAndIdleHaveNone() throws {
        #expect(try #require(RowPill.of(facts(.blocked, ago: 23 * 3600))).kind == .waiting)
        #expect(try #require(RowPill.of(facts(.blocked, ago: 23 * 3600))).time == "23h")
        #expect(try #require(RowPill.of(facts(.asking, ago: 2 * 3600))).kind == .asking)
        #expect(try #require(RowPill.of(facts(.working, stalled: 3))).kind == .stalled)
        #expect(try #require(RowPill.of(facts(.limited))).kind == .rateLimited)
        #expect(try #require(RowPill.of(facts(.exited))).kind == .notRunning)
        #expect(try #require(RowPill.of(facts(.idle, agentless: true))).kind == .notRunning)
        #expect(RowPill.of(facts(.working)) == nil)
        #expect(RowPill.of(facts(.idle)) == nil)
        #expect(RowPill.of(facts(.done)) == nil)
        #expect(RowPill.of(facts(.working, unheard: true)) == nil)
    }

    @Test func aPermissionBeatsAStall() throws {
        #expect(try #require(RowPill.of(facts(.blocked, stalled: 3))).kind == .waiting)
    }

    @Test func theWordsAreInTheTooltipAndKeepWhatTheRowSaid() throws {
        let stalled = try #require(RowPill.of(facts(.working, stalled: 3)))
        #expect(stalled.tooltip == "Stalled after 3 rounds, last output 3h ago")
        let waiting = try #require(RowPill.of(facts(.blocked)))
        #expect(waiting.tooltip.contains("Waiting on you since its agent last did anything"))
        let idle = try #require(RowPill.of(facts(.exited)))
        #expect(idle.tooltip.contains("You last touched it 3h ago"))
        let limited = try #require(RowPill.of(facts(.limited, reason: "rate limited · resets 5pm")))
        #expect(limited.tooltip == "Rate limited · resets 5pm")
    }

    @Test func aRateLimitIsAmberNotTheHintColour() throws {
        #expect(try #require(RowPill.of(facts(.limited))).tone == .amber)
        #expect(try #require(RowPill.of(facts(.asking))).tone == .violet)
        #expect(try #require(RowPill.of(facts(.working, stalled: 2))).tone == .red)
    }

    @Test func onlyTheHighValueStatesEarnTheNarrowDisc() {
        for kind in RowPill.Kind.allCases {
            #expect(kind.highValue == (kind != .notRunning))
        }
    }

    @Test func theTimeIsCompact() {
        #expect(RowPill.compact(seconds: 30) == nil)
        #expect(RowPill.compact(seconds: 48 * 60) == "48m")
        #expect(RowPill.compact(seconds: 23 * 3600) == "23h")
        #expect(RowPill.compact(seconds: 5 * 86400) == "5d")
    }

    @Test func theWordsThatMovedOffTheSecondLineAreTheOnesThePillCarries() throws {
        #expect(try #require(RowPill.of(facts(.working, stalled: 3))).replacesNote)
        #expect(try #require(RowPill.of(facts(.limited))).replacesNote)
        #expect(try !#require(RowPill.of(facts(.blocked))).replacesNote)
    }
}

struct RowClusterTests {
    private func layout(
        _ width: Double, dense: Bool = false, keys: Bool = false, _ row: RowCluster.Presence
    ) -> RowCluster.Layout {
        RowCluster.layout(width: width, dense: dense, keysAlways: keys, row)
    }

    @Test func aWideRailShowsEverythingInTheAgreedOrder() {
        let all = layout(520, .init(extraRepos: 2, hasExternal: true, pull: .failing, pill: .stalled))
        #expect(all.items == [.extraRepos, .external, .pullMark, .pill, .key])
        #expect(all.pill == .full)
    }

    @Test func atTheNormalWidthTheOtherReposGoFirstWhenTheTitleNeedsTheRoom() {
        let crowded = layout(330, .init(extraRepos: 2, hasExternal: true, pull: .failing, pill: .stalled))
        #expect(!crowded.shows(.extraRepos) && crowded.shows(.external) && crowded.shows(.pullMark))
        #expect(crowded.pill == .full)
    }

    @Test func theExtraReposMarkGoesInCondensedAndOnANarrowRail() {
        let row = RowCluster.Presence(extraRepos: 2, pull: .failing)
        #expect(!layout(330, dense: true, row).shows(.extraRepos))
        #expect(!layout(260, row).shows(.extraRepos))
        #expect(layout(330, row).shows(.extraRepos))
    }

    @Test func aNarrowRailDrawsADiscOnlyForHighValueStates() {
        for kind in RowPill.Kind.allCases {
            let narrow = layout(248, .init(pill: kind))
            #expect(narrow.pill == (kind.highValue ? .disc : .none), "\(kind)")
            #expect(layout(330, .init(pill: kind)).pill == .full)
        }
    }

    @Test func aNarrowRailDropsTheQuietGlyphsBeforeTheTitleGetsTooShort() {
        let quiet = layout(248, keys: true, .init(hasExternal: true, pull: .quiet, pill: .waiting))
        #expect(!quiet.shows(.pullMark) && !quiet.shows(.external))
        // What says something stays: a failing PR and the disc, and the id key.
        let loud = layout(248, keys: true, .init(hasExternal: true, pull: .failing, pill: .waiting))
        #expect(loud.shows(.pullMark) && loud.shows(.key) && loud.pill == .disc)
    }

    @Test func aRoomyRailKeepsTheQuietGlyphs() {
        let row = layout(330, .init(hasExternal: true, pull: .quiet, pill: .waiting))
        #expect(row.shows(.pullMark) && row.shows(.external))
    }

    @Test func theTitleKeepsFourteenCharactersWheneverTheCheapItemsCanGo() {
        for width in [248.0, 260, 300, 330] {
            for keys in [false, true] {
                let row = layout(
                    width,
                    dense: false,
                    keys: keys,
                    .init(hasExternal: true, pull: .quiet, pill: nil, hasAge: true)
                )
                let before = SessionListLayout.glyphColumn + SessionListLayout
                    .glyphGap + (keys ? RailGrid.numberSlot : 0)
                let room = width - 2 * RailGrid.contentEdge - before - row.width - RowCluster.gap
                #expect(Int(room / RowCluster.characterWidth) >= RowCluster.minTitleCharacters, "\(width) \(keys)")
            }
        }
    }

    @Test func slotWidthsAreFixed() {
        #expect(RowCluster.slot[.pullMark] == 20 && RowCluster.slot[.pill] == 48 && RowCluster.slot[.key] == 28)
        #expect(RowCluster.discWidth == 20)
    }
}

struct ExtraReposMarkTests {
    private func repos(_ count: Int) -> [Repo] { (0 ..< count).map { Repo(org: "o", name: "r\($0)") } }

    @Test func aSessionInOneRepoDrawsNothing() {
        #expect(ExtraReposMark.of(extra: []) == nil)
    }

    @Test func upToThreeTilesAndAPlusForMoreWithNoCount() throws {
        let three = try #require(ExtraReposMark.of(extra: repos(3)))
        #expect(three.shown.count == 3 && !three.more)
        let many = try #require(ExtraReposMark.of(extra: repos(7)))
        #expect(many.shown.count == 3 && many.more)
        #expect(many.shown.map(\.name) == ["r0", "r1", "r2"])
        #expect(many.width <= RowCluster.slot[.extraRepos]!)
    }

    @Test func theTooltipListsEveryRepoAndKeepsTheTitlesLine() throws {
        let extra = repos(3)
        let mark = try #require(ExtraReposMark.of(extra: extra))
        #expect(mark.tooltip.hasPrefix("Also touches: r0 · r1 · r2"))
        #expect(SessionRowTips.title("base", alsoTouching: extra).contains("Also touches: r0 · r1 · r2"))
    }
}

struct HelperChildTests {
    private static let ref = PullRef(repo: Repo(org: "o", name: "r"), number: 412)
    private static let start = Date(timeIntervalSince1970: 1_000_000)

    private func helper(_ phase: HelperRun.Phase, plan: [ACPPlanEntry] = []) -> HelperRun {
        var run = HelperRun(
            kind: .green, ref: Self.ref, title: "t", agent: "claude", adapter: "claude via ACP", sessionID: "s",
            prBranch: "b", branch: "h", worktree: "/tmp/w", startedAt: Self.start, cap: 0
        )
        run.phase = phase
        run.plan = plan
        return run
    }

    @Test func theLineReadsVerbAndTargetAndTheWhoIsInTheTooltip() {
        let child = HelperChild.of(helper(.working), now: Self.start.addingTimeInterval(180))
        #expect(child.title == "getting #412 green")
        #expect(child.time == "3m 00s")
        #expect(child.tooltip.contains("claude via ACP"))
        #expect(child.state == .working && child.canStop)
    }

    @Test func everyPhaseMapsToOneOfTheFiveStates() {
        #expect(HelperChild.state(of: .working, asking: false) == .working)
        #expect(HelperChild.state(of: .working, asking: true) == .waiting)
        #expect(HelperChild.state(of: .paused, asking: false) == .waiting)
        #expect(HelperChild.state(of: .done(.endTurn), asking: false) == .succeeded)
        #expect(HelperChild.state(of: .failed("x"), asking: false) == .failed)
        #expect(HelperChild.state(of: .stopped("cap"), asking: false) == .stopped)
    }

    @Test func progressComesOnlyFromThePlanAndNeverInventsSteps() {
        let none = HelperChild.of(helper(.working), now: Self.start)
        #expect(none.progress == .indeterminate)
        let plan = [
            ACPPlanEntry(content: "lint", status: .completed), ACPPlanEntry(content: "test", status: .inProgress),
            ACPPlanEntry(content: "build", status: .pending), ACPPlanEntry(content: "push", status: .pending),
        ]
        let child = HelperChild.of(helper(.working, plan: plan), now: Self.start)
        #expect(child.progress == .fraction(0.25, step: "step 2 of 4"))
        #expect(HelperChild.of(helper(.done(.endTurn), plan: plan), now: Self.start).progress == .none)
        #expect(HelperChild.of(helper(.paused, plan: plan), now: Self.start).progress == .none)
    }

    @Test func aRunsProgressIsItsPullsChecks() {
        let run = PilotRun(
            ref: Self.ref, sessionID: "s", goal: .green, agent: "claude", model: nil, startedAt: Self.start, items: 1,
            prBranch: "b", branch: "x", worktree: "/w", startSHA: nil
        )
        let withChecks = HelperChild.of(
            run, lastLine: "running tests…", checks: CheckSummary(passed: 3, failed: 0, pending: 1), now: Self.start
        )
        #expect(withChecks.progress == .fraction(0.75, step: "3 of 4 checks passed"))
        #expect(withChecks.tooltip.contains("running tests…") && withChecks.tooltip.contains("Go to the run's tab"))
        #expect(HelperChild.of(run, lastLine: nil, checks: nil, now: Self.start).progress == .indeterminate)
    }

    @Test func theTimeIsCompactAndMonotone() {
        #expect(HelperChild.elapsed(48) == "48s")
        #expect(HelperChild.elapsed(180) == "3m 00s")
        #expect(HelperChild.elapsed(900) == "15m")
        #expect(HelperChild.elapsed(3900) == "1h 05m")
    }
}
