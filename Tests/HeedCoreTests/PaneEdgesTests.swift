@testable import HeedCore
import Testing

struct PaneEdgesTests {
    @Test func `a lone pane rounds all four corners`() {
        let edges = PaneEdges.all
        #expect(edges.roundsTopLeading && edges.roundsTopTrailing && edges.roundsBottomLeading && edges
            .roundsBottomTrailing)
    }

    @Test func `side by side panes round only their outer corners`() {
        let (left, right) = PaneEdges.all.split(.horizontal)
        #expect(left.roundsTopLeading && left.roundsBottomLeading)
        #expect(!left.roundsTopTrailing && !left.roundsBottomTrailing)
        #expect(right.roundsTopTrailing && right.roundsBottomTrailing)
        #expect(!right.roundsTopLeading && !right.roundsBottomLeading)
    }

    @Test func `stacked panes round only their outer corners`() {
        let (top, bottom) = PaneEdges.all.split(.vertical)
        #expect(top.roundsTopLeading && top.roundsTopTrailing)
        #expect(!top.roundsBottomLeading && !top.roundsBottomTrailing)
        #expect(bottom.roundsBottomLeading && bottom.roundsBottomTrailing)
        #expect(!bottom.roundsTopLeading && !bottom.roundsTopTrailing)
    }

    @Test func `a nested pane keeps only the corner on both of the section's edges`() {
        // a | (b / c): c is the bottom right corner of the section and nothing else.
        let (_, right) = PaneEdges.all.split(.horizontal)
        let (_, c) = right.split(.vertical)
        #expect(c.roundsBottomTrailing)
        #expect(!c.roundsTopLeading && !c.roundsTopTrailing && !c.roundsBottomLeading)
    }
}
