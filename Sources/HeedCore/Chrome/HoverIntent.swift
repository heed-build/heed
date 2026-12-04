/// Whether a hover flyout is wanted: open after the pointer rests on its card, stay while the pointer is on the card
/// or the flyout, close a moment after it leaves both. The moment lets the pointer cross the gap between them. Pure;
/// the view owns the clock and asks `wantsOpen` when a delay ends.
public struct HoverIntent: Equatable, Sendable {
    public static let openDelay = 0.35
    public static let closeDelay = 0.2

    public enum Source: Sendable { case card, flyout }

    public private(set) var card = false
    public private(set) var flyout = false

    public init() {}

    public mutating func set(_ source: Source, hot: Bool) {
        switch source {
        case .card: card = hot
        case .flyout: flyout = hot
        }
    }

    /// The pointer is on either of the two.
    public var wantsOpen: Bool { card || flyout }

    /// How long to wait before acting on `wantsOpen` when the flyout is `open` now: nil when nothing changes.
    public func delay(open: Bool) -> Double? {
        if wantsOpen == open { return nil }
        return wantsOpen ? Self.openDelay : Self.closeDelay
    }
}
