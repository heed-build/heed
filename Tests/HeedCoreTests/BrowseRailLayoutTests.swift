import Foundation
import Testing

@testable import HeedCore

@Suite("Browse's rail: repos lead, queries clamp at the foot")
struct BrowseRailLayoutTests {
    @Test func theGroupsRunReposQueriesAutopilot() {
        #expect(BrowseRailLayout.groupOrder == ["repos", "queries", "autopilot"])
    }

    @Test func queriesAreOpenInATallRailAndFoldedInAShortOne() {
        let state = RailCollapse.standard
        #expect(!state.queriesFolded(railHeight: 1000))
        #expect(!state.queriesFolded(railHeight: 900))
        #expect(state.queriesFolded(railHeight: 700))
        #expect(!state.queriesFolded(railHeight: 0))
    }

    @Test func aChoiceBeatsTheHeightAndStays() {
        var state = RailCollapse.standard
        state.toggleQueries(railHeight: 700)  // folded by default: opens
        #expect(!state.queriesFolded(railHeight: 700))
        #expect(!state.queriesFolded(railHeight: 400))
        state.toggleQueries(railHeight: 1200)  // open: folds
        #expect(state.queriesFolded(railHeight: 1200))
        #expect(state.queriesFolded(railHeight: 2000))
        state.toggleQueries(railHeight: 1200)
        #expect(!state.queriesFolded(railHeight: 300))
    }

    @Test func theChoiceSurvivesAnEncodeAndDecode() {
        var state = RailCollapse.standard
        state.toggleQueries(railHeight: 600)
        #expect(!RailCollapse.decode(state.encoded()).queriesFolded(railHeight: 600))
    }

    @Test func theRowsTakeAtMostFortyPercent() {
        #expect(BrowseRailLayout.queriesMaxHeight(railHeight: 1000) == 400)
        #expect(BrowseRailLayout.queriesMaxHeight(railHeight: 0) == nil)
    }
}
