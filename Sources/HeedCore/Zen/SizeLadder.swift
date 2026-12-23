import Foundation

/// The rungs of the size ladder, chosen from the window's width and height alone: there is no setting. Dragging a
/// window narrow is entering a smaller rung (Zen design, `DECISIONS.md`: Full 1180 and up, Medium 760 to 1179, Side
/// 400 to 759, Slim 320 to 399, Mini under 320 or under 380 high).
public enum SizeClass: Int, Comparable, CaseIterable, Sendable {
    case mini, slim, side, medium, full

    public static func < (lhs: SizeClass, rhs: SizeClass) -> Bool { lhs.rawValue < rhs.rawValue }

    public var title: String {
        switch self {
        case .mini: "Mini"
        case .slim: "Slim"
        case .side: "Side"
        case .medium: "Medium"
        case .full: "Full"
        }
    }

    /// The width each rung starts at (Mini has none: it is whatever is under Slim).
    public var minimumWidth: Double {
        switch self {
        case .mini: 0
        case .slim: 320
        case .side: 400
        case .medium: 760
        case .full: 1180
        }
    }
}

/// A window's shape: its rung, and whether it is short (Compact: Medium or wider, under 600 high).
public struct WindowShape: Equatable, Sendable {
    public var size: SizeClass
    public var compact: Bool

    public init(size: SizeClass, compact: Bool = false) {
        self.size = size
        self.compact = compact
    }

    /// Full-size windows are the app as it was: nothing of the ladder applies.
    public static let full = WindowShape(size: .full)
}

public enum SizeLadder {
    /// A boundary is crossed upward 12 points above it and downward 12 below it: 24 points of play, so a drag that
    /// hovers on 760 does not flicker between two layouts.
    public static let hysteresis = 24.0
    /// Under this height the window is Mini whatever its width.
    public static let miniHeight = 380.0
    /// Under this height a Medium or Full window is Compact.
    public static let compactHeight = 600.0
    /// The smallest window the app allows: a Mini pill (see `MiniForm`) fits in it.
    public static let minimumWidth = 220.0
    public static let minimumHeight = 44.0

    private static var half: Double { hysteresis / 2 }

    /// Whether a value has reached `boundary` going up, given whether it was already on the upper side.
    private static func atOrAbove(_ value: Double, _ boundary: Double, wasAbove: Bool) -> Bool {
        wasAbove ? value >= boundary - half : value >= boundary + half
    }

    /// The shape of a `width` by `height` window. With no `previous` the boundaries are exact; with one, each is
    /// moved 12 points away from the side the window is on.
    public static func classify(width: Double, height: Double, previous: WindowShape? = nil) -> WindowShape {
        func above(_ value: Double, _ boundary: Double, _ was: Bool) -> Bool {
            previous == nil ? value >= boundary : atOrAbove(value, boundary, wasAbove: was)
        }
        let prior = previous?.size
        // Mini: too short (a boundary like the others: a window leaves it 12 points over), or too narrow.
        let tallEnough = above(height, miniHeight, prior.map { $0 != .mini } ?? true)
        var size: SizeClass = .mini
        for rung in [SizeClass.slim, .side, .medium, .full] {
            let was = prior.map { $0 >= rung } ?? false
            if above(width, rung.minimumWidth, was) { size = rung }
        }
        if !tallEnough { size = .mini }
        let wasCompact = previous?.compact ?? false
        let wide = size >= .medium
        let short = wide && (previous == nil ? height < compactHeight : (wasCompact
                ? height < compactHeight + half : height < compactHeight - half))
        return WindowShape(size: size, compact: short)
    }
}

/// What a Mini window shows: the card, or the pill it collapses to. Chosen from the height, so dragging the window
/// down to a strip collapses it and the same drag back opens the card again.
public enum MiniForm: Equatable, Sendable {
    case card, pill

    /// Under this height there is no room for the card.
    public static let pillBelow = 120.0
    /// What the window is resized to when the pill is chosen (⎋ on the card), and the width it keeps.
    public static let pillHeight = 44.0

    public static func form(height: Double) -> MiniForm { height < pillBelow ? .pill : .card }
}
