/// Which sides of the pane area a pane touches. A focus ring and the clip behind it round a corner only where both
/// sides that meet there are the section's edge; a corner at a divider stays square.
public struct PaneEdges: OptionSet, Sendable, Equatable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let top = PaneEdges(rawValue: 1)
    public static let leading = PaneEdges(rawValue: 2)
    public static let bottom = PaneEdges(rawValue: 4)
    public static let trailing = PaneEdges(rawValue: 8)
    public static let all: PaneEdges = [.top, .leading, .bottom, .trailing]

    /// The edges of the first and second side of a split, given the edges of the whole: the divider is a new edge
    /// between them, so the first loses its far side and the second its near side.
    public func split(_ axis: PaneTree.Axis) -> (first: PaneEdges, second: PaneEdges) {
        var first = self
        var second = self
        switch axis {
        case .horizontal:
            first.remove(.trailing)
            second.remove(.leading)
        case .vertical:
            first.remove(.bottom)
            second.remove(.top)
        }
        return (first, second)
    }

    public var roundsTopLeading: Bool { contains([.top, .leading]) }
    public var roundsTopTrailing: Bool { contains([.top, .trailing]) }
    public var roundsBottomLeading: Bool { contains([.bottom, .leading]) }
    public var roundsBottomTrailing: Bool { contains([.bottom, .trailing]) }
}
