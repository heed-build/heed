import Foundation

/// The terminal's text size, in three steps (`terminal.larger`, `terminal.smaller`, `terminal.reset`). A real font
/// size, never a scaled layer: a scaled layer is soft, and the pointer and the input method would need mapping back.
/// The pty follows, because the surface derives its rows and columns from its pixels.
public enum TerminalStep: Int, CaseIterable, Comparable, Sendable, Codable {
    case normal = 0, large, larger

    public static func < (lhs: TerminalStep, rhs: TerminalStep) -> Bool { lhs.rawValue < rhs.rawValue }

    /// The size heed's Ghostty overrides give every pane (`font-size = 12`).
    public static let basePoints = 12.0

    public var scale: Double {
        switch self {
        case .normal: 1.0
        case .large: 1.25
        case .larger: 1.5
        }
    }

    public var points: Double { Self.basePoints * scale }

    public var bigger: TerminalStep { TerminalStep(rawValue: rawValue + 1) ?? self }
    public var smaller: TerminalStep { TerminalStep(rawValue: rawValue - 1) ?? self }

    /// What a window starts at: the person's own step when they chose one, else 12 pt. Zen keeps it: its columns
    /// leave the terminal 520 to 1160 points, and the text size is the person's.
    public static func effective(chosen: TerminalStep?) -> TerminalStep { chosen ?? .normal }
}
