import Foundation
@testable import HeedCore
import Testing

/// The order sessions were used in, and ⌃Tab's walk through it.
struct SessionRecencyTests {
    private func session(_ id: String, touched: TimeInterval?) -> Session {
        var made = Session(
            id: id, title: id, repos: [Fixtures.docsToolkit], branch: id, agent: "claude",
            state: ObservedState(.working), activity: ""
        )
        made.createdAt = Date(timeIntervalSince1970: 0)
        made.lastTouched = touched.map { Date(timeIntervalSince1970: $0) }
        return made
    }

    @Test func touchingPromotesToTheFront() {
        var recency = SessionRecency(["a", "b", "c"])
        recency.touch("c")
        #expect(recency.order == ["c", "a", "b"])
        recency.touch("c")
        #expect(recency.order == ["c", "a", "b"])
        recency.touch("new")
        #expect(recency.order == ["new", "c", "a", "b"])
        #expect(recency.previous == "c")
    }

    @Test func theSeedIsTheNewestTouchedFirstAndStable() {
        let recency = SessionRecency(sessions: [
            session("old", touched: 10), session("never", touched: nil), session("new", touched: 99),
            session("tie1", touched: 50), session("tie2", touched: 50),
        ])
        #expect(recency.order == ["new", "tie1", "tie2", "old", "never"])
    }

    @Test func closedSessionsLeaveAndNewOnesJoinBehind() {
        var recency = SessionRecency(["a", "b", "c"])
        let first = recency.reconcile(live: ["c", "x", "a", "y"])
        #expect(first)
        #expect(recency.order == ["a", "c", "x", "y"])
        let second = recency.reconcile(live: ["a", "c", "x", "y"])
        #expect(!second)
    }

    @Test func duplicatesCollapse() {
        #expect(SessionRecency(["a", "b", "a"]).order == ["a", "b"])
    }

    @Test func sortedPutsUnknownSessionsLastInTheirOrder() {
        let recency = SessionRecency(["b", "a"])
        let sessions = ["a", "z", "b", "y"].map { session($0, touched: nil) }
        #expect(recency.sorted(sessions).map(\.id) == ["b", "a", "z", "y"])
    }

    @Test func oneTapGoesToThePreviousSession() throws {
        let cycle = try #require(RecencyCycle(order: ["a", "b", "c"]))
        #expect(cycle.target == "b")
        #expect(cycle.committed == "b")
    }

    @Test func tappingAgainWalksDeeperAndWraps() throws {
        var cycle = try #require(RecencyCycle(order: ["a", "b", "c"]))
        cycle.step(backward: false)
        #expect(cycle.target == "c")
        cycle.step(backward: false)
        #expect(cycle.target == "a")
        #expect(cycle.committed == nil, "back where it began: nothing to switch to")
        cycle.step(backward: false)
        #expect(cycle.target == "b")
    }

    @Test func shiftGoesTheOtherWay() throws {
        var cycle = try #require(RecencyCycle(order: ["a", "b", "c", "d"], backward: true))
        #expect(cycle.target == "d", "⌃⇧Tab starts at the oldest")
        cycle.step(backward: true)
        #expect(cycle.target == "c")
        cycle.step(backward: false)
        #expect(cycle.target == "d")
    }

    @Test func twoSessionsToggleAndOneOrNoneCannotCycle() throws {
        var cycle = try #require(RecencyCycle(order: ["a", "b"]))
        #expect(cycle.target == "b")
        cycle.step(backward: false)
        #expect(cycle.committed == nil)
        #expect(RecencyCycle(order: ["a"]) == nil)
        #expect(RecencyCycle(order: []) == nil)
    }

    @Test func theOriginIsTheSessionThatWasCurrent() throws {
        let cycle = try #require(RecencyCycle(order: ["a", "b", "c"]))
        #expect(cycle.origin == "a")
    }
}
