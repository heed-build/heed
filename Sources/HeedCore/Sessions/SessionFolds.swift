import Foundation

/// Which of the sidebar's groups you folded (`sessions.fold`, a click on a header's chevron). Kept per Mac, like
/// `SessionsView`. Parked starts folded: it is an archive of what you set aside.
public struct SessionFolds: Hashable, Sendable, Codable {
    public var folded: Set<String>

    public init(folded: Set<String> = ["status:\(SessionGroup.parked.rawValue)"]) {
        self.folded = folded
    }

    public static let standard = SessionFolds()

    public func isFolded(_ section: String) -> Bool { folded.contains(section) }

    /// Folds an open section, opens a folded one.
    public mutating func toggle(_ section: String) {
        if folded.contains(section) { folded.remove(section) } else { folded.insert(section) }
    }

    /// Opens a section, for a session inside it that something else asked to select.
    public mutating func open(_ section: String) { folded.remove(section) }
}
