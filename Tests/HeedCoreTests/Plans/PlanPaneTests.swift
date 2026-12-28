import Foundation
@testable import HeedCore
import Testing

struct PlanPaneTests {
    private let now = Date(timeIntervalSince1970: 3_000_000)

    private func layout() -> SessionLayout {
        let agent = PaneSpec(id: "agent", role: .agent, title: "claude", directory: "/w")
        let shell = PaneSpec(id: "shell", role: .shell, title: "zsh", directory: "/w")
        var tab = PaneTab(id: "t1", title: "main", tree: .leaf(agent))
        tab.split(.vertical, with: shell)
        tab.focused = "agent"
        return SessionLayout(tabs: [
            tab,
            PaneTab(id: "t2", title: "x", tree: .leaf(PaneSpec(id: "o", role: .shell, title: "o", directory: "/"))),
        ])
    }

    @Test func showingSplitsTheTerminalToTheRightAndRemembersTheChoice() throws {
        var layout = layout()
        let opened = layout.showPlan(inTab: 0, focus: true, at: now)
        #expect(opened)
        let panes = layout.tabs[0].tree.panes
        #expect(panes.map(\.role) == [.agent, .plan, .shell])
        #expect(layout.tabs[0].focused == panes[1].id)
        #expect(layout.planState == PlanPaneState(choice: .shown, seenAt: now))
        // Open already: nothing more.
        let openedAgain = layout.showPlan(inTab: 0, focus: true, at: now)
        #expect(!openedAgain)
        #expect(layout.tabs[0].tree.panes.count == 3)
    }

    @Test func openingByItselfLeavesFocusWhereItWas() {
        var layout = layout()
        layout.showPlan(inTab: 0, focus: false, at: now)
        #expect(layout.tabs[0].focused == "agent")
    }

    @Test func hidingClosesItRemembersAndReturnsFocusToTheTerminal() {
        var layout = layout()
        layout.showPlan(inTab: 0, focus: true, at: now)
        let later = now.addingTimeInterval(60)
        let hidden = layout.hidePlan(at: later)
        #expect(hidden)
        #expect(layout.tabs[0].tree.panes.map(\.id) == ["agent", "shell"])
        #expect(layout.tabs[0].focused == "agent")
        #expect(layout.planState == PlanPaneState(choice: .hidden, seenAt: later))
        let hiddenAgain = layout.hidePlan(at: later)
        #expect(!hiddenAgain)
    }

    @Test func droppingForNoPlanKeepsTheChoice() {
        var layout = layout()
        layout.showPlan(inTab: 0, focus: true, at: now)
        let dropped = layout.dropPlanPane()
        #expect(dropped)
        #expect(!layout.showsPlan)
        #expect(layout.planState?.choice == .shown)
    }

    @Test func aPlanAppearingNeverOpensThePane() {
        for choice in [nil, PlanPaneState.Choice.hidden] {
            var layout = layout()
            if let choice { layout.planState = PlanPaneState(choice: choice, seenAt: now) }
            let before = layout
            let changed = layout.followPlan(exists: true)
            #expect(!changed)
            #expect(layout == before)
            #expect(!layout.showsPlan)
        }
    }

    @Test func thePaneGoesWithThePlanAndKeepsTheChoice() {
        var layout = layout()
        layout.showPlan(inTab: 0, focus: true, at: now)
        let changed = layout.followPlan(exists: false)
        #expect(changed)
        #expect(!layout.showsPlan)
        #expect(layout.planState?.choice == .shown)
    }

    @Test func aHiddenPlanThatChangedWearsTheDot() {
        let hidden = PlanPaneState(choice: .hidden, seenAt: now)
        #expect(PlanPaneRules.showsChangedMarker(hidden, planUpdatedAt: now.addingTimeInterval(1), shown: false))
        #expect(!PlanPaneRules.showsChangedMarker(hidden, planUpdatedAt: now, shown: false))
        #expect(!PlanPaneRules.showsChangedMarker(hidden, planUpdatedAt: now.addingTimeInterval(1), shown: true))
        #expect(!PlanPaneRules.showsChangedMarker(hidden, planUpdatedAt: nil, shown: false))
    }

    // MARK: Layouts from another build

    @Test func aLayoutWithThePlanRoundTrips() throws {
        var layout = layout()
        layout.showPlan(inTab: 0, focus: true, at: now)
        let data = try JSONEncoder.heed.encode(layout)
        #expect(try JSONDecoder.heed.decode(SessionLayout.self, from: data) == layout)
    }

    private func json(_ layout: SessionLayout) throws -> String {
        try String(decoding: JSONEncoder.heed.encode(layout), as: UTF8.self)
    }

    @Test func aPaneWithARoleThisBuildDoesNotKnowIsDroppedNotTheLayout() throws {
        var layout = layout()
        layout.showPlan(inTab: 0, focus: true, at: now)
        let plan = try #require(layout.tabs[0].planPane)
        let text = try json(layout).replacingOccurrences(of: "\"plan\"", with: "\"canvas\"")
        #expect(text.contains("canvas"))
        _ = plan
        let read = try JSONDecoder.heed.decode(SessionLayout.self, from: Data(text.utf8))
        #expect(read.tabs[0].tree.panes.map(\.id) == ["agent", "shell"])
        // The focus was on the dropped pane: it moves to one that is there.
        #expect(read.tabs[0].tree.contains(read.tabs[0].focused))
        #expect(read.tabs.count == 2)
    }

    @Test func aTabOfOnlyUnknownPanesIsLeftOutAndTheActiveTabFollows() throws {
        var layout = layout()
        layout.activeTab = 1
        let text = try json(layout).replacingOccurrences(of: "\"shell\"", with: "\"canvas\"")
        // Tab one keeps its agent; tab two (one shell pane) goes.
        let read = try JSONDecoder.heed.decode(SessionLayout.self, from: Data(text.utf8))
        #expect(read.tabs.map(\.id) == ["t1"])
        #expect(read.activeTab == 0)
    }

    @Test func aLayoutOfNothingReadableFailsAloneAndTheDomainKeepsTheRest() throws {
        let good = layout()
        let domain = Domain(layouts: [
            "good": good,
            "bad": SessionLayout(tabs: [PaneTab(
                title: "t",
                tree: .leaf(PaneSpec(role: .plan, title: "p", directory: "/"))
            )]),
        ])
        let text = try String(decoding: JSONEncoder.heed.encode(domain), as: UTF8.self)
            .replacingOccurrences(of: "\"plan\"", with: "\"canvas\"")
        let read = try JSONDecoder.heed.decode(Domain.self, from: Data(text.utf8))
        #expect(read.layouts.keys.sorted() == ["good"])
    }

    @Test func aLayoutFromBeforePlansReads() throws {
        let text = try json(layout())
            .replacingOccurrences(of: ",\"planState\":null", with: "")
        let read = try JSONDecoder.heed.decode(SessionLayout.self, from: Data(text.utf8))
        #expect(read.planState == nil)
        #expect(read.tabs.count == 2)
    }
}
