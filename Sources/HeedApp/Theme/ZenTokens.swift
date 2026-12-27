import HeedCore
import SwiftUI

// Zen's two tokens, the flat field: pure black in dark, pure white in light (`ZenField` in HeedCore, which the
// terminal's background override uses too, so the two are one colour). The Zen views use these and the theme's text
// tones and state colours, and nothing else (`ZenViewsGuardTests`).

extension Theme {
    /// The window's flat colour in Zen.
    static let zenField = Color(nsColor: NSColor(name: nil) { appearance in
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return NSColor(hex: UInt32(ZenField.hex(dark: dark), radix: 16) ?? 0)
    })
}

private struct ZenFlatKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Zen's page is on: a surface (island, section, rail) draws nothing of its own, only its content.
    var zenFlat: Bool {
        get { self[ZenFlatKey.self] }
        set { self[ZenFlatKey.self] = newValue }
    }
}

extension View {
    /// A pane's own colour, or in Zen the flat field, so the terminal has no edge against the window.
    func zenPaneBackground() -> some View { modifier(ZenPaneBackground()) }
}

private struct ZenPaneBackground: ViewModifier {
    @Environment(\.zenFlat) private var zenFlat

    func body(content: Content) -> some View { content.background(zenFlat ? Theme.zenField : Theme.pane) }
}

extension ColorScheme {
    /// The scheme `[zen] appearance` forces, nil when Zen follows the window.
    init?(_ zen: ZenAppearance) {
        guard let dark = zen.forcedDark else { return nil }
        self = dark ? .dark : .light
    }
}

/// Zen's forced scheme, applied at the root of everything Zen draws (the page, the overlays and popovers over it): the
/// colour scheme of the environment, which every dynamic token resolves against, and the window's own, which system
/// controls and popovers follow. `nil` follows the window, and it is exactly the window's again when Zen is left.
private struct ZenScheme: ViewModifier {
    let forced: ColorScheme?
    @Environment(\.colorScheme) private var inherited

    func body(content: Content) -> some View {
        content.environment(\.colorScheme, forced ?? inherited).preferredColorScheme(forced)
    }
}

extension View {
    func zenScheme(_ forced: ColorScheme?) -> some View { modifier(ZenScheme(forced: forced)) }
}
