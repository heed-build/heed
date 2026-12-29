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

    @Test func onlyAFinishedPullHasAnOutcome() {
        #expect(MergedPullList.Outcome.of(.open) == nil)
        #expect(MergedPullList.Outcome.of(.merged) == .merged)
        #expect(MergedPullList.Outcome.of(.closed) == .closed)
    }

    /// A finished PR card keeps its surface; a whole-card opacity over glass reads as a flat grey slab.
    @Test func aFinishedPullCardIsNeverDimmedAsAWhole() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appendingPathComponent("Sources/HeedApp/Views/Inspector.swift"), encoding: .utf8
        )
        let start = try #require(source.range(of: "private struct LinkCard"))
        let end = try #require(source.range(
            of: "/// A PR heed has no facts of yet",
            range: start.upperBound ..< source.endIndex
        ))
        let card = source[start.lowerBound ..< end.lowerBound]
        #expect(!card.contains(".opacity("))
        #expect(card.contains("MergedPullList.Outcome.of("))
    }
}
