import Foundation

/// The rows picked in the Sessions list while VISUAL is on (board `tree-v3b`). It holds session ids, never row
/// numbers, so a rebuild that moves, adds or drops rows leaves the picks on the sessions they were made on.
///
/// What is picked is the rows you toggled plus the range from where the selection started to the cursor, so `j` and `k`
/// extend it. Space (or a click) folds the range into the picks, flips the row under the cursor and starts a new range
/// from it when it is now picked.
public struct SessionSelection: Equatable, Sendable {
    /// What the bar's Pin button does to the picks.
    public enum PinChange: Equatable, Sendable {
        case pin([String])
        case unpin([String])
        /// Pinning these would pass the limit; this many pins are left.
        case noRoom(Int)
        case nothing
    }

    /// The buttons of the selection bar, left to right. Pin and Delete act on the picks; Done only leaves select mode,
    /// as Esc does, with no action and no confirmation. Park (`zz`) and Close (`x`) are keys only.
    public enum BarButton: CaseIterable, Equatable, Sendable {
        case pin, delete, done

        /// The command the button runs.
        public var command: String {
            switch self {
            case .pin: "select.pin"
            case .delete: "session.delete"
            case .done: "mode.normal"
            }
        }

        public var symbol: String {
            switch self {
            case .pin: "pin"
            case .delete: "trash"
            case .done: "xmark"
            }
        }

        /// Whether the button does something to the picked sessions.
        public var acts: Bool { self != .done }
    }

    public private(set) var isOn = false
    /// Rows picked on their own, outside the live range.
    public private(set) var picked: Set<String> = []
    /// Where the live range starts; its end is the cursor.
    public private(set) var anchor: String?

    public init() {}

    /// VISUAL starts on the focused row, which is picked at once.
    public mutating func begin(on id: String?) {
        isOn = true
        picked = []
        anchor = id
    }

    /// Esc, or an action that ends VISUAL.
    public mutating func end() {
        self = SessionSelection()
    }

    /// The ids picked, in list order. `ordered` is the rows on screen; a pick whose session is not among them (gone,
    /// closed, folded away or filtered out) is not acted on.
    public func ids(in ordered: [String], cursor: String?) -> [String] {
        guard isOn else { return [] }
        let range = Self.range(anchor, cursor, in: ordered)
        return ordered.filter { picked.contains($0) || range.contains($0) }
    }

    /// The picked sessions, in list order: what a bulk action (Delete, Close, Park) acts on. Only sessions on screen.
    public func sessions(in ordered: [Session], cursor: String?) -> [Session] {
        let picked = Set(ids(in: ordered.map(\.id), cursor: cursor))
        return ordered.filter { picked.contains($0.id) }
    }

    public func contains(_ id: String, in ordered: [String], cursor: String?) -> Bool {
        ids(in: ordered, cursor: cursor).contains(id)
    }

    /// Space or a click on `id`: picks it when it is not picked, drops it when it is. `cursor` is where the cursor was
    /// before the click moved it (for space, `id` itself), so a click far away adds that row and not the ones between.
    public mutating func toggle(_ id: String, in ordered: [String], cursor: String?) {
        guard isOn else { return }
        let current = Set(ids(in: ordered, cursor: cursor))
        picked = current
        if current.contains(id) {
            picked.remove(id)
            anchor = nil
        } else {
            picked.insert(id)
            anchor = id
        }
    }

    /// The list was rebuilt: picks whose session is gone are dropped, and so is a range start that is.
    public mutating func reconcile(with ordered: [String]) {
        guard isOn else { return }
        let present = Set(ordered)
        picked.formIntersection(present)
        if let anchor, !present.contains(anchor) { self.anchor = nil }
    }

    /// The Pin button and `m`: pin them all, or unpin them all when every one is pinned already.
    public static func pinChange(for sessions: [Session], pinnedCount: Int, limit: Int = SessionGroup.maxPins)
        -> PinChange
    {
        guard !sessions.isEmpty else { return .nothing }
        if sessions.allSatisfy(\.pinned) { return .unpin(sessions.map(\.id)) }
        let changing = sessions.filter { !$0.pinned }.map(\.id)
        let room = max(limit - pinnedCount, 0)
        return changing.count <= room ? .pin(changing) : .noRoom(room)
    }

    private static func range(_ anchor: String?, _ cursor: String?, in ordered: [String]) -> Set<String> {
        guard let anchor, let cursor, let from = ordered.firstIndex(of: anchor),
              let to = ordered.firstIndex(of: cursor) else { return [] }
        return Set(ordered[min(from, to) ... max(from, to)])
    }
}
