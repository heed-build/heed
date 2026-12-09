import Foundation
@testable import HeedCore
import Testing

/// What Browse's list costs on the main actor with a cache of 20,000 items: `refilter` filters and sorts the whole
/// cache on every read and every landed answer. `mise run bench` prints it; the suite asserts no duration, only what
/// the cost comes from.
@Suite(.enabled(if: Bench.enabled), .serialized)
struct BrowseBench {
    static let now = Date(timeIntervalSince1970: 2_000_000_000)

    static func cache(_ count: Int) -> [BrowseItem] {
        (0 ..< count).map { index in
            BrowseItem(
                repo: Repo(org: "org\(index % 12)", name: "repo\(index % 40)"), number: index,
                kind: index % 3 == 0 ? .pull : .issue,
                title: ExternalText("Item \(index) about anchors", source: .issueTitle, author: .unknown),
                state: index % 5 == 0 ? .closed : .open, author: "user\(index % 50)",
                labels: index % 2 == 0 ? ["bug", "triage"] : ["docs"], assignees: index % 7 == 0 ? ["me"] : [],
                comments: index % 9, createdAt: now.addingTimeInterval(-Double(index) * 3600 - 86400),
                updatedAt: now.addingTimeInterval(-Double(index) * 300)
            )
        }
    }

    static let query = BrowseQuery(
        tokens: [.state(.open), .label(.any, ["bug"]), .assignee("@me"), .created(.newerThan(3000)), .text("anchors")]
    )

    @Test func filteringAndSortingTwentyThousandItems() {
        let items = Self.cache(20000)
        let filter = BrowseFilter(query: Self.query, viewer: "me", maxAgeDays: 0)
        var kept = 0
        let (median, slowest) = Bench.time(runs: 5) {
            kept = filter.apply(to: items, sort: .updated, now: Self.now).count
        }
        print("browse refilter 20k: median \(Int(median * 1000)) ms, slowest \(Int(slowest * 1000)) ms, kept \(kept)")
    }
}

/// What the cost of a refilter comes from (no timings): the answer is the same however it is computed.
struct BrowseRefilterCostTests {
    @Test func theFilterKeepsTheSameItemsInTheSameOrderWhateverTheCacheSize() {
        let items = BrowseBench.cache(2500)
        let filter = BrowseFilter(query: BrowseBench.query, viewer: "me", maxAgeDays: 0)
        let all = filter.apply(to: items, sort: .updated, now: BrowseBench.now)
        let reversed = filter.apply(to: items.reversed(), sort: .updated, now: BrowseBench.now)
        #expect(all.map(\.id) == reversed.map(\.id), "order is by the sort, not by where the cache held them")
        #expect(all.allSatisfy { $0.state == .open && $0.assignees.contains("me") && $0.labels.contains("bug") })
        #expect(!all.isEmpty)
    }
}
