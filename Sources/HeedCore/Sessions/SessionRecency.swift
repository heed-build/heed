import Foundation

/// The sessions in the order you last used them, most recent first: the order ⌃Tab walks (the collapsed rail follows
/// creation instead: `CollapsedSessionRail.ordered`).
/// A session is used when it becomes the current one. The first entry is therefore the current session, and the
/// second is the one ⌃Tab goes back to.
public struct SessionRecency: Equatable, Sendable {
    public private(set) var order: [String]

    public init(_ order: [String] = []) {
        var seen = Set<String>()
        self.order = order.filter { seen.insert($0).inserted }
    }

    /// Seeds from what is persisted: `touched` (typed in, opened or answered), the newest first; ties keep the order
    /// given, so the seed is stable.
    public init(sessions: [Session]) {
        let indexed = sessions.enumerated().sorted {
            $0.element.touched != $1.element.touched ? $0.element.touched > $1.element.touched : $0.offset < $1.offset
        }
        self.init(indexed.map(\.element.id))
    }

    /// `id` was used now: it goes first, whether it was in the list or not.
    public mutating func touch(_ id: String) {
        if order.first == id { return }
        order.removeAll { $0 == id }
        order.insert(id, at: 0)
    }

    /// Follows the live sessions: those that closed leave the list, new ones join behind the used ones (in the order
    /// `live` gives them), and what stays keeps its place. True when the list changed.
    @discardableResult
    public mutating func reconcile(live: [String]) -> Bool {
        let before = order
        let liveSet = Set(live)
        order.removeAll { !liveSet.contains($0) }
        let known = Set(order)
        order.append(contentsOf: live.filter { !known.contains($0) })
        return order != before
    }

    /// The session ⌃Tab goes back to.
    public var previous: String? { order.count > 1 ? order[1] : nil }

    /// `sessions` in this order, those it does not know last, in the order they came.
    public func sorted(_ sessions: [Session]) -> [Session] {
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return sessions.enumerated().sorted {
            let (lhs, rhs) = (rank[$0.element.id] ?? Int.max, rank[$1.element.id] ?? Int.max)
            return lhs != rhs ? lhs < rhs : $0.offset < $1.offset
        }.map(\.element)
    }
}

/// One ⌃Tab hold: the order as it was when ⌃Tab went down, and where in it the walk is. Nothing is selected while it
/// runs, so the list neither moves nor records the sessions walked past; letting go of ⌃ commits the one it stands on.
public struct RecencyCycle: Equatable, Sendable {
    public let order: [String]
    /// Where the walk is. Starts one step from the current session (the first entry), the other way for ⌃⇧Tab.
    public private(set) var index: Int

    /// Nil with fewer than two sessions: there is nowhere to go.
    public init?(order: [String], backward: Bool = false) {
        guard order.count > 1 else { return nil }
        self.order = order
        index = backward ? order.count - 1 : 1
    }

    /// ⌃Tab steps further back in time, ⌃⇧Tab forward again; both wrap.
    public mutating func step(backward: Bool) {
        let count = order.count
        index = ((index + (backward ? -1 : 1)) % count + count) % count
    }

    public var target: String { order[index] }
    /// The session that was current when the hold began.
    public var origin: String { order[0] }
    /// Letting go of ⌃: the session to go to; nil when the walk came back to where it began.
    public var committed: String? { index == 0 ? nil : order[index] }
}
