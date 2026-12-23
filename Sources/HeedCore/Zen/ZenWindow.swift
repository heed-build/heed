import Foundation

/// A rectangle in screen points, y up (AppKit's), so this file needs no AppKit and is tested without a screen.
public struct ZenRect: Equatable, Sendable, Codable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var maxX: Double { x + width }
}

/// Where `zen.toggle` puts the window, and how it comes back.
public enum ZenWindow {
    /// The Side size: 480 wide (inside Side's 400 to 759), the screen's whole visible height.
    public static let sideWidth = 480.0

    /// The window docked to the right edge of `visible` (a screen's visible frame, below the menu bar and above the
    /// Dock). The width is never more than the screen's.
    public static func docked(in visible: ZenRect) -> ZenRect {
        let width = min(sideWidth, visible.width)
        return ZenRect(x: visible.maxX - width, y: visible.y, width: width, height: visible.height)
    }

    /// Whether `frame` is the frame `docked(in:)` makes (within a point): the window is docked, whoever moved it there.
    public static func isDocked(_ frame: ZenRect, in visible: ZenRect) -> Bool {
        let target = docked(in: visible)
        return abs(frame.x - target.x) < 1 && abs(frame.y - target.y) < 1
            && abs(frame.width - target.width) < 1 && abs(frame.height - target.height) < 1
    }

    /// A frame kept to come back to must still be reachable: moved onto a screen that is gone it would hang off the
    /// edge, so it is placed inside `visible` (shrunk to fit if need be).
    public static func restorable(_ frame: ZenRect, in visible: ZenRect) -> ZenRect {
        let width = min(frame.width, visible.width)
        let height = min(frame.height, visible.height)
        let x = min(max(frame.x, visible.x), visible.maxX - width)
        let y = min(max(frame.y, visible.y), visible.y + visible.height - height)
        return ZenRect(x: x, y: y, width: width, height: height)
    }
}

/// Zen's window state: whether the window is docked, the frame before it was, and whether it is pinned. Pure
/// transitions; the app layer applies each result to the NSWindow.
public struct ZenWindowState: Equatable, Sendable {
    public var previous: ZenRect?
    public var pinned: Bool
    /// Pinned because Zen pinned it, not because the person did: leaving Zen unpins only what Zen pinned.
    public var pinnedByZen: Bool

    public init(previous: ZenRect? = nil, pinned: Bool = false, pinnedByZen: Bool = false) {
        self.previous = previous
        self.pinned = pinned
        self.pinnedByZen = pinnedByZen
    }

    public var docked: Bool { previous != nil }

    public enum Move: Equatable, Sendable {
        case frame(ZenRect)
    }

    /// `zen.toggle`: from a window not docked, remember `current` and dock (pinned, the default: Zen exists to sit
    /// beside another app); from a docked one, go back to the remembered frame and drop the pin Zen added.
    public mutating func toggle(current: ZenRect, visible: ZenRect, pinOnEnter: Bool = true) -> Move {
        if let back = previous {
            previous = nil
            if pinnedByZen { pinned = false }
            pinnedByZen = false
            return .frame(ZenWindow.restorable(back, in: visible))
        }
        previous = current
        if pinOnEnter, !pinned {
            pinned = true
            pinnedByZen = true
        }
        return .frame(ZenWindow.docked(in: visible))
    }

    /// `window.pin`: float or not. A pin the person made is theirs: Zen leaving no longer undoes it.
    public mutating func togglePin() {
        pinned.toggle()
        pinnedByZen = false
    }

    /// Mini's pill: ⎋ on the card shrinks the window to a strip, and the same key brings the frame back.
    public static func pill(from frame: ZenRect) -> ZenRect {
        ZenRect(
            x: frame.x, y: frame.y + frame.height - MiniForm.pillHeight,
            width: frame.width, height: MiniForm.pillHeight
        )
    }
}
