import Foundation

/// When a collapsed rail's flyout opens and closes under the pointer: a pure state machine with no timers of its own.
/// The caller reports where the pointer went and when (`now` is seconds on any monotonic clock, injected so a test
/// drives it without waiting), asks `deadline` for the next moment something is due, and calls `tick(at:)` then.
///
/// - Resting on a glyph opens its flyout after `openDelay` (a pointer crossing the strip does not flicker a flyout
///   open on each glyph it passes). While a flyout is open, another glyph takes over at once.
/// - Leaving the glyph or the flyout starts `closeDelay`; entering either (or another glyph) cancels it. That delay
///   is the grace that lets the pointer cross the gap from the glyph into the flyout. The flyout is an overlay, so
///   none of this resizes the terminal.
/// - A click pins: a pinned flyout stays through leaving and closes only on `dismiss()` (⎋, a click away) or a click
///   on its own glyph, as the keyboard flow always did. A flyout the keyboard opened is adopted as pinned.
public struct HoverFlyout<ID: Hashable & Sendable>: Equatable, Sendable {
    public static var openDelay: Double { 0.12 }
    public static var closeDelay: Double { 0.25 }

    /// The flyout showing now.
    public private(set) var open: ID?
    public private(set) var pinned = false

    private var overGlyph: ID?
    private var overFlyout = false
    private var openingDue: Double?
    private var openingID: ID?
    private var closingDue: Double?

    public init() {}

    /// The next moment `tick(at:)` has something to do; nil while nothing is waiting.
    public var deadline: Double? {
        [openingDue, closingDue].compactMap(\.self).min()
    }

    // MARK: The pointer

    public mutating func enterGlyph(_ id: ID, at now: Double) {
        overGlyph = id
        closingDue = nil
        if open == id {
            openingDue = nil
        } else if open != nil {
            // Another flyout is showing: switch at once. A pinned one stays pinned, on the new glyph.
            open = id
            openingDue = nil
        } else {
            openingID = id
            openingDue = now + Self.openDelay
        }
    }

    public mutating func leaveGlyph(_ id: ID, at now: Double) {
        guard overGlyph == id else { return }
        overGlyph = nil
        if openingID == id { openingDue = nil }
        startClosing(at: now)
    }

    public mutating func enterFlyout(at _: Double) {
        overFlyout = true
        closingDue = nil
    }

    public mutating func leaveFlyout(at now: Double) {
        overFlyout = false
        startClosing(at: now)
    }

    private mutating func startClosing(at now: Double) {
        guard open != nil, !pinned, overGlyph == nil, !overFlyout else { return }
        closingDue = now + Self.closeDelay
    }

    // MARK: Time

    /// Applies what has come due by `now`; true when `open` changed.
    @discardableResult
    public mutating func tick(at now: Double) -> Bool {
        let before = open
        if let due = openingDue, now >= due {
            openingDue = nil
            if overGlyph == openingID { open = openingID }
        }
        if let due = closingDue, now >= due {
            closingDue = nil
            if !pinned, overGlyph == nil, !overFlyout { open = nil }
        }
        return open != before
    }

    // MARK: Clicks and keys

    /// A click on the glyph: it pins the flyout open (opening it first when it is not), and a click on the glyph of a
    /// pinned flyout closes it.
    public mutating func click(_ id: ID) {
        openingDue = nil
        closingDue = nil
        if open == id, pinned {
            open = nil
            pinned = false
        } else {
            open = id
            pinned = true
        }
    }

    /// ⎋ or a click away.
    public mutating func dismiss() {
        open = nil
        pinned = false
        openingDue = nil
        closingDue = nil
        overFlyout = false
    }

    /// The flyout was opened or closed from elsewhere (the keyboard): what it opened stays until it is closed.
    public mutating func adopt(_ id: ID?) {
        guard open != id || (id != nil && !pinned) else { return }
        open = id
        pinned = id != nil
        openingDue = nil
        closingDue = nil
    }
}
