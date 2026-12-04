import Foundation

/// How often to look for ports. A session's ports change when you start or stop a dev server, which is rare, so
/// the interval starts short (so a server you just started appears quickly) and doubles while nothing changes, up
/// to a ceiling; any change, or a session coming into view, brings it back. Nothing is scanned while no session is
/// visible, and nothing is scanned on a keystroke: only the timer asks.
public struct PortPolling: Equatable, Sendable {
    public var base: Duration
    public var ceiling: Duration
    /// How many unchanged scans pass before the interval doubles.
    public var patience: Int
    public private(set) var interval: Duration
    private var quiet = 0

    public init(base: Duration = .seconds(3), ceiling: Duration = .seconds(24), patience: Int = 3) {
        self.base = base
        self.ceiling = ceiling
        self.patience = patience
        interval = base
    }

    /// Notes a scan's outcome and returns the wait before the next.
    @discardableResult
    public mutating func scanned(changed: Bool) -> Duration {
        if changed {
            reset()
        } else {
            quiet += 1
            if quiet >= patience {
                quiet = 0
                interval = min(interval * 2, ceiling)
            }
        }
        return interval
    }

    /// A session came into view, or a change is expected: look soon, often.
    public mutating func reset() {
        quiet = 0
        interval = base
    }
}
