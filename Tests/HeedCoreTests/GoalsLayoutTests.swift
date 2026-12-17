import Testing

@testable import HeedCore

@Suite struct GoalsLayoutTests {
    @Test func aNarrowPageIsOneColumn() {
        #expect(GoalsLayout.columns(pageWidth: 420) == .one)
        #expect(GoalsLayout.columns(pageWidth: 939) == .one)
    }

    @Test func aWidePageIsTwoColumnsWithAReadableChat() {
        #expect(GoalsLayout.columns(pageWidth: 940) == .two)
        // The chat column is what is left of the page after the rail and the gap, never under the minimum.
        let chat = 940 - GoalsLayout.railWidth - 16
        #expect(chat >= GoalsLayout.minChatWidth)
        #expect(GoalsLayout.columns(pageWidth: 1100) == .two)
    }

    @Test func theRailShutsOnANarrowWindow() {
        #expect(GoalsLayout.railShut(windowWidth: 760))
        #expect(!GoalsLayout.railShut(windowWidth: 900))
        #expect(!GoalsLayout.railShut(windowWidth: 1440))
    }
}

@Suite struct DashboardTileTests {
    @Test func aTileHoldsAFigureAndTwoLabelLinesInTheScale() {
        #expect(CalmType.tileHeight == 2 * CalmSpace.xl + CalmType.figure.line + CalmSpace.xs + 2 * CalmType.secondary
            .line)
        #expect(CalmType.tileHeight == 106)
    }
}

@Suite struct SparkRunsTests {
    @Test func aLineNeedsTwoNeighbouringPoints() {
        #expect(SparkRuns.hasLine([1, 2]))
        #expect(SparkRuns.hasLine([nil, 1, 2, nil]))
        #expect(!SparkRuns.hasLine([]))
        #expect(!SparkRuns.hasLine([3]))
        #expect(!SparkRuns.hasLine([1, nil, 2]), "points split by a gap are dots, not a line")
        #expect(!SparkRuns.hasLine([nil, nil, 4]))
    }
}
