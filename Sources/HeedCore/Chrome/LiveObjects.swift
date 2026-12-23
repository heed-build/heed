import Foundation

/// Hands out opaque tokens for objects a C library calls back about, and answers only while the object is alive.
///
/// libghostty passes a surface's `userdata` back to heed's callbacks, often from another thread, and heed hops to the
/// main actor before using it. A raw pointer to the view can be dangling by then (the pane closed in between); a token
/// is only a number: looked up on the main actor it finds the view or nothing. Tokens are never reused, so a callback
/// that outlives its view cannot reach a newer view that took its memory address.
@MainActor
public final class LiveObjects<Object: AnyObject> {
    private struct Weak { weak var object: Object? }
    private var entries: [UInt: Weak] = [:]
    private var last: UInt = 0

    public init() {}

    /// A fresh token (never 0, which C treats as null) for `object`, valid until it is removed or deallocated.
    public func register(_ object: Object) -> UInt {
        last += 1
        entries[last] = Weak(object: object)
        return last
    }

    /// The object behind a token, or nil when it was removed, has gone, or the token was never handed out.
    public func object(for token: UInt) -> Object? {
        guard let entry = entries[token] else { return nil }
        if let object = entry.object { return object }
        entries[token] = nil
        return nil
    }

    public func remove(_ token: UInt) {
        entries[token] = nil
    }

    public var count: Int { entries.count }
}
