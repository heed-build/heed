import Foundation
@testable import HeedCore
import Testing

struct MergedPullListTests {
    @Test func aShortListShowsEveryRowAndALongOneCapsAtNineWithAPeek() {
        #expect(MergedPullList.height(count: 0) == 0)
        #expect(MergedPullList.height(count: 3) == 3 * MergedPullList.rowHeight)
        #expect(MergedPullList.height(count: 9) == 9 * MergedPullList.rowHeight)
        #expect(MergedPullList.height(count: 96) == 9 * MergedPullList.rowHeight + MergedPullList.peek)
        // The height never grows with the count: 96 rows cost what ten do.
        #expect(MergedPullList.height(count: 96) == MergedPullList.height(count: 10))
    }

    @Test func theLeadNamesTheRepoAndTheNumber() {
        #expect(MergedPullList.lead(repo: "docs-builder", number: 5466) == "docs-builder #5466")
        #expect(MergedPullList.lead(repo: "docs-builder", number: 5466, own: true) == "#5466")
    }

    @Test func eachOutcomeHasItsOwnWordAndGlyph() {
        #expect(MergedPullList.Outcome.merged.word == "merged")
        #expect(MergedPullList.Outcome.closed.word == "closed")
        #expect(MergedPullList.Outcome.merged.symbol != MergedPullList.Outcome.closed.symbol)
    }
}
