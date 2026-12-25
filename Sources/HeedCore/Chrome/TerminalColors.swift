import Foundation

/// The colours a terminal pane actually draws with, as `rrggbb`: its surface, its text, its 16 ANSI colours and its
/// selection. Things that sit beside a terminal and must look like part of it (the plan pane) draw from these, never
/// from the window's own appearance: a light window can hold a dark terminal (`[ui] dark_terminal`), and a Ghostty
/// theme can recolour the 16 under either.
public struct TerminalColors: Equatable, Sendable {
    public var background: String
    public var foreground: String
    /// ANSI 0...15.
    public var ansi: [String]
    public var selection: String

    public init(background: String, foreground: String, ansi: [String], selection: String) {
        precondition(ansi.count == 16, "a terminal has 16 ANSI colours")
        self.background = background
        self.foreground = foreground
        self.ansi = ansi
        self.selection = selection
    }

    /// Ghostty's own 16, which a dark terminal keeps when the user's config sets none.
    public static let ghosttyDefaultAnsi = [
        "1d1f21", "cc6666", "b5bd68", "f0c674", "81a2be", "b294bb", "8abeb7", "c5c8c6",
        "666666", "d54e53", "b9ca4a", "e7c547", "7aa6da", "c397d8", "70c0b1", "eaeaea",
    ]

    /// What a scheme draws when nothing has been read back from the terminal (before the first pane, in fixtures):
    /// the scheme's own colours, with Ghostty's defaults where the scheme leaves the 16 to it.
    public init(scheme palette: TerminalPalette) {
        self.init(
            background: palette.background, foreground: palette.foreground,
            ansi: palette.ansi ?? Self.ghosttyDefaultAnsi,
            selection: palette.selectionBackground
                ?? TerminalPalette.blend(palette.foreground, over: palette.background, opacity: 0.18)
        )
    }

    public static func scheme(dark: Bool) -> TerminalColors { TerminalColors(scheme: .scheme(dark: dark)) }

    /// Whether the terminal's surface is dark.
    public var isDark: Bool { TerminalPalette.luminance(background) < 0.4 }

    /// Reads a colour the terminal reported back as `#rrggbb` or `rrggbb`; nil when it is not one.
    public static func hex(_ text: String) -> String? {
        let trimmed = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard trimmed.count == 6, trimmed.allSatisfy(\.isHexDigit) else { return nil }
        return trimmed.lowercased()
    }
}
