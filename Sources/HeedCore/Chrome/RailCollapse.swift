import Foundation

/// Which of the left rails you collapsed to glyphs (a rail's collapse button, board "left" of the views system). Kept
/// per Mac, like `SessionFolds`: a rail you collapsed stays collapsed after a relaunch. Every rail is open until it is
/// collapsed. A rail is named by a stable id (`insights`, `goals`, `browse`, `recall`), never by its title.
public struct RailCollapse: Hashable, Sendable, Codable {
    public private(set) var collapsed: Set<String>

    public init(collapsed: Set<String> = []) {
        self.collapsed = collapsed.filter { !$0.isEmpty }
    }

    public static let standard = RailCollapse()

    public func isCollapsed(_ rail: String) -> Bool { collapsed.contains(rail) }

    /// The name a group of a rail is kept under (`browse/foryou`): groups share the rail state's storage, and a `/`
    /// keeps them apart from the rail ids. `rail.toggle` takes it as it takes a rail's id.
    public static func groupKey(rail: String, group: String) -> String { "\(rail)/\(group)" }

    public func isGroupFolded(rail: String, group: String) -> Bool {
        isCollapsed(Self.groupKey(rail: rail, group: group))
    }

    /// Collapses an open rail, opens a collapsed one.
    public mutating func toggle(_ rail: String) { set(rail, collapsed: !isCollapsed(rail)) }

    public mutating func set(_ rail: String, collapsed isCollapsed: Bool) {
        guard !rail.isEmpty else { return }
        if isCollapsed { collapsed.insert(rail) } else { collapsed.remove(rail) }
    }

    /// The rail a view has, by its `AppView` raw value: every Insights view shares `insights`. Sessions' rail keeps its
    /// own state (`sidebar.toggle`) and Settings keeps its tree, so neither is named here.
    public static func rail(forView view: String) -> String? {
        if HistoryPaneTabs.contains(view) { return "insights" }
        switch view {
        case "goals": return "goals"
        case "browse", "repos", "notes", "watch", "autopilot", "where", "autopilotrepo", "done": return "browse"
        case "recall": return "recall"
        default: return nil
        }
    }

    // MARK: Storage

    /// What was stored, or no collapsed rail when nothing was or it cannot be read: a rail never stays shut because a
    /// stored value went bad.
    public static func decode(_ data: Data?) -> RailCollapse {
        guard let data, let value = try? JSONDecoder().decode(RailCollapse.self, from: data) else { return .standard }
        return value
    }

    public func encoded() -> Data? { try? JSONEncoder().encode(self) }

    /// A sorted list, so the same set is always the same bytes.
    public init(from decoder: Decoder) throws {
        try self.init(collapsed: Set(decoder.singleValueContainer().decode([String].self)))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(collapsed.sorted())
    }
}
