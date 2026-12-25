import Foundation

/// The colours of a terminal pane, as pure data: the one place the light and dark schemes are defined. The terminal
/// layer turns a scheme into its config (`ghosttyColors`); tests compute the contrast of every pair, so a pale or
/// near-black value fails before it reaches a pane. Truecolor and 256-colour output never passes through here.
public struct TerminalPalette: Equatable, Sendable {
    public let background: String
    public let foreground: String
    public let cursor: String?
    public let selectionBackground: String?
    public let selectionForeground: String?
    /// ANSI 0...15 as `rrggbb`, nil where the terminal keeps its own (dark).
    public let ansi: [String]?
    /// How much of the foreground a faint (SGR 2) cell keeps, 0...1.
    public let faintOpacity: Double?

    /// Dark keeps Ghostty's own 16 colours: only the surface and the text are heed's.
    public static let dark = TerminalPalette(
        background: "0c0d0f", foreground: "cfd3d8", cursor: nil, selectionBackground: nil,
        selectionForeground: nil, ansi: nil, faintOpacity: nil
    )

    /// A light set after GitHub's, tuned so green, yellow and the brights are saturated rather than near-black or
    /// pale: every colour 1...6 and 8...15 reaches 4.5:1 on the background and faint text 3:1.
    public static let light = TerminalPalette(
        background: "ffffff", foreground: "1f2328", cursor: "1f2328",
        selectionBackground: "cfe0f7", selectionForeground: "1f2328",
        ansi: [
            "1f2328", "cf222e", "1a7f37", "9a6700", "0969da", "8250df", "1b7c83", "57606a",
            "6e7781", "e11d48", "15803d", "b45309", "2563eb", "c026d3", "0e7490", "3d444d",
        ],
        faintOpacity: 0.7
    )

    public static func scheme(dark: Bool) -> TerminalPalette { dark ? .dark : .light }

    /// The scheme on Zen's flat field: the same text and colours, the pane's background the window's own pure black or
    /// pure white, so the terminal has no edge. The user's Ghostty theme file is never touched; this is heed's overlay.
    public static func zen(dark: Bool) -> TerminalPalette {
        let base = scheme(dark: dark)
        return TerminalPalette(
            background: ZenField.hex(dark: dark), foreground: base.foreground, cursor: base.cursor,
            selectionBackground: base.selectionBackground, selectionForeground: base.selectionForeground,
            ansi: base.ansi, faintOpacity: base.faintOpacity
        )
    }

    /// The Ghostty config lines for the scheme's colours.
    public var ghosttyColors: String {
        var lines = ["background = \(background)", "foreground = \(foreground)"]
        if let cursor { lines.append("cursor-color = \(cursor)") }
        if let selectionBackground { lines.append("selection-background = \(selectionBackground)") }
        if let selectionForeground { lines.append("selection-foreground = \(selectionForeground)") }
        if let faintOpacity { lines.append("faint-opacity = \(faintOpacity)") }
        for (index, hex) in (ansi ?? []).enumerated() {
            lines.append("palette = \(index)=#\(hex)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Contrast (WCAG 2.x)

    public static func luminance(_ hex: String) -> Double {
        let channels = stride(from: 0, to: 6, by: 2).map { offset -> Double in
            let start = hex.index(hex.startIndex, offsetBy: offset)
            let value = Double(Int(hex[start ..< hex.index(start, offsetBy: 2)], radix: 16) ?? 0) / 255
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }

    public static func contrast(_ a: String, _ b: String) -> Double {
        let (hi, lo) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return (hi + 0.05) / (lo + 0.05)
    }

    /// `foreground` blended over `background` at `opacity`, as a faint cell draws.
    public static func blend(_ foreground: String, over background: String, opacity: Double) -> String {
        func channel(_ hex: String, _ i: Int) -> Double {
            let start = hex.index(hex.startIndex, offsetBy: i * 2)
            return Double(Int(hex[start ..< hex.index(start, offsetBy: 2)], radix: 16) ?? 0)
        }
        let parts = (0 ..< 3).map { i -> String in
            let value = Int((channel(foreground, i) * opacity + channel(background, i) * (1 - opacity)).rounded())
            return String(format: "%02x", value)
        }
        return parts.joined()
    }

    /// The contrast of a faint cell of `foreground` on the background.
    public var faintContrast: Double {
        Self.contrast(Self.blend(foreground, over: background, opacity: faintOpacity ?? 0.5), background)
    }
}
