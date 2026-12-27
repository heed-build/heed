@testable import HeedCore
import Testing

/// The minimum-width invariant of the narrow states: at every width the rungs allow, what a layout asks of its column
/// is at most the column (the shot run's `fit/` audit checks the drawn regions; these hold the rules behind it).
@Suite struct NarrowFitTests {
    private static let widths: [Double] = [360, 400, 480, 560, 640, 720, 900, 1180, 1440]

    @Test func theSidePaneNeverAsksForMoreThanTheColumn() {
        for width in Self.widths {
            let column = width - 20
            #expect(SidePaneFit.required(column: column, gap: 10) <= column)
        }
    }

    @Test func narrowColumnsGiveTheSidePaneTheWholeColumnAndWideOnesKeepTheTerminal() {
        #expect(SidePaneFit.layout(column: 340, gap: 10) == .fills)
        #expect(SidePaneFit.layout(column: 580, gap: 10) == .fills)
        // 44% of 700 is 308, held up to 380: 700 - 10 - 380 leaves 310 for the terminal.
        #expect(SidePaneFit.layout(column: 700, gap: 10) == .beside(width: 380))
        #expect(SidePaneFit.layout(column: 1700, gap: 10) == .beside(width: 560))
    }

    @Test func besideAlwaysLeavesTheTerminalItsMinimum() {
        for column in stride(from: 300.0, through: 2000, by: 7) {
            if case let .beside(width) = SidePaneFit.layout(column: column, gap: 10) {
                #expect(column - 10 - width >= SidePaneFit.centerMinimum)
                #expect(width >= SidePaneFit.minimum && width <= SidePaneFit.maximum)
            }
        }
    }
}
