import Foundation

/// Scrolling a reader by key (`browse.reader.down` and `.up`, ctrl-e and ctrl-y): how far one press moves, kept inside
/// the content.
public enum ReaderScroll {
    /// A press moves a third of what is on screen, and a count multiplies it.
    public static let fraction = 1.0 / 3.0

    /// The next offset from `offset`, with `visible` points on screen of `content`: down is +1, up is -1.
    public static func next(
        offset: Double,
        visible: Double,
        content: Double,
        direction: Int,
        count: Int = 1
    ) -> Double {
        let reach = max(content - visible, 0)
        let moved = offset + Double(direction) * max(visible * fraction, 1) * Double(max(count, 1))
        return min(max(moved, 0), reach)
    }
}
