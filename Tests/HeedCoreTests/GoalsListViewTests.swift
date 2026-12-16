import Foundation
@testable import HeedCore
import Testing

/// The Goals list rail's grouping, ordering, filtering and the controls bar's cells.
struct GoalsListViewTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// One entry per state, newest first by their order in the array (index 0 touched last).
    private func entries(repos: [String?] = []) -> [GoalsListView.Entry] {
        GoalPhaseFixtures.glances(now: now).enumerated().map { index, glance in
            var goal = HeedGoal(
                id: "g\(index)", title: "Goal \(Character(UnicodeScalar(UInt8(97 + (7 - index)))))", createdAt: now,
                updatedAt: now.addingTimeInterval(Double(-index) * 60)
            )
            goal.score = glance.confidence
            let repo = repos.indices.contains(index) ? repos[index] : nil
            return GoalsListView.Entry(goal: goal, glance: glance, repo: repo)
        }
    }

    @Test func statusGroupsRunInStateOrderWithNeedsYouFirstAndArchivedLast() {
        let sections = GoalsListView().sections(entries())
        #expect(sections.compactMap(\.phase) == [
            .needsYou, .running, .planning, .stalled, .failed, .paused, .done, .archived,
        ])
        #expect(sections.first?.title == "Needs you")
        #expect(GoalsListView.phaseOrder.count == GoalPhase.allCases.count)
    }

    @Test func emptyGroupsAreLeftOut() {
        let only = entries().filter { $0.glance.phase == .running || $0.glance.phase == .done }
        #expect(GoalsListView().sections(only).map(\.key) == ["running", "done"])
    }

    @Test func theFilterCellNarrowsToWhatNeedsYouOrWhatRuns() {
        var view = GoalsListView()
        view.show = .needsYou
        #expect(Set(view.visible(entries()).map(\.glance.phase)) == [.needsYou, .stalled, .failed])
        view.show = .running
        #expect(view.visible(entries()).map(\.glance.phase) == [.running])
    }

    @Test func sortingOrdersInsideAGroupAndNotAcrossGroups() {
        let all = entries()
        var view = GoalsListView()
        view.sort = .name
        let names = view.visible(all).map(\.goal.title)
        #expect(names == names.sorted())
        view.sort = .recent
        #expect(view.visible(all).map(\.id) == all.map(\.id))
        // Two running goals: recent puts the one touched last first, progress the furthest along.
        var a = all[1]
        a.goal.updatedAt = now.addingTimeInterval(-5000)
        a.glance.done = 5
        a.glance.total = 10
        var b = a
        b.goal.id = "other"
        b.goal.updatedAt = now.addingTimeInterval(-10)
        b.glance.done = 1
        view.sort = .recent
        #expect(view.sections([a, b]).first?.entries.map(\.id) == ["other", a.id])
        view.sort = .progress
        #expect(view.sections([a, b]).first?.entries.map(\.id) == [a.id, "other"])
    }

    @Test func groupByRepoKeepsGoalsWithoutOneLast() {
        var view = GoalsListView()
        view.grouping = .repo
        let list = entries(repos: ["zeta", "alpha", nil, "alpha", "zeta"])
        let sections = view.sections(list)
        #expect(sections.map(\.title) == ["alpha", "zeta", "No repo"])
        #expect(sections.first?.entries.count == 2)
        #expect(sections.allSatisfy { $0.phase == nil })
    }

    @Test func groupByNoneIsOneList() {
        var view = GoalsListView()
        view.grouping = .none
        #expect(view.sections(entries()).count == 1)
        #expect(view.sections([]).isEmpty)
    }

    @Test func aFoldedGroupLeavesTheWalkButStaysInTheList() {
        let view = GoalsListView()
        let all = entries()
        let walk = view.ordered(all, folded: ["needsYou"])
        #expect(walk.count == all.count - 1)
        #expect(!walk.contains { $0.glance.phase == .needsYou })
        #expect(view.ordered(all).count == all.count)
    }

    @Test func eachCellCyclesAndTintsOnlyWhenNotTheDefault() {
        var view = GoalsListView()
        for control in GoalsListView.Control.allCases {
            #expect(!view.isChanged(control))
            let first = view.value(control)
            view.next(control)
            #expect(view.isChanged(control))
            #expect(view.value(control) != first)
        }
        // Group has three values: three clicks come back.
        var group = GoalsListView()
        for _ in 0 ..< 3 {
            group.next(.group)
        }
        #expect(group.grouping == .status)
    }

    @Test func aTypedWordSetsACellAndAWrongOneChangesNothing() {
        var view = GoalsListView()
        #expect(view.set(.group, to: "repo") && view.grouping == .repo)
        #expect(view.set(.show, to: "needs") && view.show == .needsYou)
        #expect(view.set(.rows, to: "Dense") && view.dense)
        #expect(!view.set(.sort, to: "bogus") && view.sort == .recent)
    }

    @Test func theGapAboveAGroupIsTwentyQuietAndEighteenDenseWithNoneAboveTheFirstHairline() {
        var view = GoalsListView()
        #expect(view.gap(first: false) == 20)
        view.rows = .dense
        #expect(view.gap(first: false) == 18)
        #expect(view.rowHeight < GoalsListView().rowHeight)
        #expect(!SessionListLayout.hasHairline(first: true))
    }

    @Test func theCollapsedRailMarksWhatNeedsYou() {
        #expect(GoalsListView.attention(entries()) == 3)
    }

    @Test func theViewSurvivesBeingKept() throws {
        var view = GoalsListView()
        view.grouping = .repo
        view.rows = .dense
        let data = try JSONEncoder().encode(view)
        #expect(try JSONDecoder().decode(GoalsListView.self, from: data) == view)
    }
}
