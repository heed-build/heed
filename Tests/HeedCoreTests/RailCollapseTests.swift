import Foundation
import Testing

@testable import HeedCore

@Suite("A collapsed rail stays collapsed")
struct RailCollapseTests {
    @Test func everyRailStartsOpen() {
        let state = RailCollapse.standard
        for rail in ["insights", "goals", "browse", "recall"] {
            #expect(!state.isCollapsed(rail))
        }
    }

    @Test func toggleCollapsesAndOpensOneRailOnly() {
        var state = RailCollapse()
        state.toggle("insights")
        #expect(state.isCollapsed("insights"))
        #expect(!state.isCollapsed("goals"))
        state.toggle("insights")
        #expect(!state.isCollapsed("insights"))
    }

    @Test func setIsIdempotent() {
        var state = RailCollapse()
        state.set("goals", collapsed: true)
        state.set("goals", collapsed: true)
        #expect(state.collapsed == ["goals"])
        state.set("goals", collapsed: false)
        state.set("goals", collapsed: false)
        #expect(state.collapsed.isEmpty)
    }

    @Test func aRailWithNoNameIsIgnored() {
        var state = RailCollapse(collapsed: [""])
        state.toggle("")
        #expect(state.collapsed.isEmpty)
    }

    @Test func theStateSurvivesARelaunch() throws {
        var state = RailCollapse()
        state.set("insights", collapsed: true)
        state.set("browse", collapsed: true)
        let stored = try #require(state.encoded())
        #expect(RailCollapse.decode(stored) == state)
        #expect(RailCollapse.decode(stored).isCollapsed("browse"))
    }

    @Test func theSameSetIsTheSameBytes() throws {
        let one = try #require(RailCollapse(collapsed: ["b", "a", "c"]).encoded())
        let two = try #require(RailCollapse(collapsed: ["c", "a", "b"]).encoded())
        #expect(one == two)
        #expect(String(decoding: one, as: UTF8.self) == "[\"a\",\"b\",\"c\"]")
    }

    @Test func nothingStoredOrAnUnreadableValueMeansEveryRailOpen() {
        #expect(RailCollapse.decode(nil) == .standard)
        #expect(RailCollapse.decode(Data("not json".utf8)) == .standard)
        #expect(RailCollapse.decode(Data("{\"a\":1}".utf8)) == .standard)
    }
}

@Suite("The main switcher lists the five views")
struct MainSwitcherTests {
    @Test func theViewsAreInTheDesignedOrder() {
        #expect(MainSwitcher.items.map(\.title) == ["Sessions", "Browse", "Goals", "Recall", "Insights"])
        #expect(MainSwitcher.items.map(\.id) == ["sessions", "browse", "goals", "recall", "history"])
    }

    @Test func everyViewHasItsOwnGlyph() {
        let glyphs = MainSwitcher.items.map(\.glyph)
        #expect(Set(glyphs).count == glyphs.count)
        #expect(glyphs.allSatisfy { !$0.isEmpty })
    }

    @Test func autopilotIsNotAView() {
        #expect(MainSwitcher.item("autopilot") == nil)
        #expect(MainSwitcher.item("history")?.title == "Insights")
    }

    @Test func aDotMeansSomethingThereNeedsYou() {
        let waiting = ["sessions": 2, "goals": 0]
        #expect(MainSwitcher.dot("sessions", needsYou: waiting))
        #expect(!MainSwitcher.dot("goals", needsYou: waiting))
        #expect(!MainSwitcher.dot("recall", needsYou: waiting))
    }
}

@Suite("A view knows its rail")
struct RailForViewTests {
    @Test func everyInsightsViewSharesOneRail() {
        for pane in HistoryPaneTabs
            .panes
        {
            #expect(RailCollapse.rail(forView: pane.pane) == "insights", "\(pane.pane)")
        }
    }

    @Test func browseAndItsAutopilotTabShareOne() {
        for view in ["browse", "repos", "notes", "watch", "autopilot", "where", "autopilotrepo", "done"] {
            #expect(RailCollapse.rail(forView: view) == "browse", "\(view)")
        }
    }

    @Test func goalsAndRecallHaveTheirOwnAndSessionsHasNone() {
        #expect(RailCollapse.rail(forView: "goals") == "goals")
        #expect(RailCollapse.rail(forView: "recall") == "recall")
        #expect(RailCollapse.rail(forView: "sessions") == nil)
        #expect(RailCollapse.rail(forView: "trace") == nil)
    }
}

@Suite("A rail's groups fold on their own")
struct RailGroupFoldTests {
    @Test func aGroupFoldsIndependentlyOfItsRailAndOfTheOtherGroups() {
        var state = RailCollapse.standard
        state.toggle(RailCollapse.groupKey(rail: "browse", group: "foryou"))
        #expect(state.isGroupFolded(rail: "browse", group: "foryou"))
        #expect(!state.isGroupFolded(rail: "browse", group: "queries"))
        #expect(!state.isCollapsed("browse"))
        state.toggle("browse")
        #expect(state.isGroupFolded(rail: "browse", group: "foryou"))
        state.toggle(RailCollapse.groupKey(rail: "browse", group: "foryou"))
        #expect(!state.isGroupFolded(rail: "browse", group: "foryou"))
    }

    @Test func aFoldedGroupIsRememberedAcrossARelaunch() {
        var state = RailCollapse.standard
        state.toggle(RailCollapse.groupKey(rail: "browse", group: "repos"))
        let back = RailCollapse.decode(state.encoded())
        #expect(back.isGroupFolded(rail: "browse", group: "repos"))
        #expect(!back.isGroupFolded(rail: "browse", group: "autopilot"))
    }
}
