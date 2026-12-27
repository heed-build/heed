import AppKit
import HeedCore
#if HEED_GHOSTTY
    import HeedTerminal
#endif
import Observation
import SwiftUI

/// The design's tokens (design/html/Main.html), in dark and in light. Every token is dynamic: it resolves against the
/// appearance of the window it is drawn in, which `Appearance` (`[ui] appearance`) sets on the app. Mono type for data
/// and keys, system font for chrome.
enum Theme {
    /// The calm layout's measures: radii from the section down to a chip, and the gap between sections.
    /// Concentric (`CalmRadius`): the window is 26, an island 16, an inset (a row, a field, a thumb) 10.
    enum Radius {
        static let window = CGFloat(CalmRadius.window)
        static let section = CGFloat(CalmRadius.island)
        static let inset = CGFloat(CalmRadius.inset)
        /// A well in the Sessions rail: concentric to the island, `RailGrid`.
        static let railWell = CGFloat(RailGrid.wellRadius)
        static let card: CGFloat = 12
        static let control = CGFloat(CalmRadius.control)
        static let chip = CGFloat(CalmRadius.chip)
    }

    /// The spacing scale (`CalmSpace`): a view takes a step, not a bare number.
    enum Space {
        static let hairline = CGFloat(CalmSpace.hairline)
        static let xs = CGFloat(CalmSpace.xs)
        static let s = CGFloat(CalmSpace.s)
        static let m = CGFloat(CalmSpace.m)
        static let l = CGFloat(CalmSpace.l)
        static let xl = CGFloat(CalmSpace.xl)
        static let xxl = CGFloat(CalmSpace.xxl)
    }

    /// Sections sit this far from each other and from the window's edge; their contents sit `inset` from theirs.
    /// One number everywhere (`Gutters.gap`): section to section, section to window edge, the switcher to both.
    static let gap = CGFloat(Gutters.gap)
    static let inset: CGFloat = 16

    // The calm surfaces (design/calm): a darker canvas the windows sit on, rounded sections on it, raised and selected
    // fills inside a section. The older names below are the same ladder, so a view that has not moved yet still sits
    // right on a section.
    static let canvas = Color(CalmPalette.canvas)
    static let section = Color(CalmPalette.section)
    static let raised = Color(CalmPalette.raised)
    static let raised2 = Color(CalmPalette.raised2)
    /// A one-pixel edge that is felt more than seen.
    static let hairline = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.07) : NSColor(srgbRed: 20 / 255, green: 22 / 255, blue: 26 / 255, alpha: 0.09)
    })
    static let hairline2 = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.10) : NSColor(white: 0, alpha: 0.14)
    })

    /// The accent: the mark of the keyboard on a selected row's key cap and number, an "on" toggle, the live count and
    /// the current tab's glyph. Never a row's fill: a selected row is always sunken.
    static let accent = Color(CalmPalette.accent)
    /// The accent as text on a selected row's sunken well (`CalmPalette.accentOnRow`).
    static let accentRow = Color(CalmPalette.accentOnRow)

    // The sunken style (`Sunken`), one light from the top left: the well's fill, the shade falling inside it from the
    // top left, the hairline inside its edge and the rim of light under it; and one step deeper for a pressed thing.
    static let sunkFill = Color(dark: 0x0A0B0D, light: CalmPalette.well.light)
    static let sunkShade = ink(dark: (0, 0.8), light: (20 / 255, 0.14))
    static let sunkEdge = ink(dark: (0, 0.5), light: (20 / 255, 0.05))
    static let sunkRim = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.08) : NSColor(white: 1, alpha: 0.95)
    })
    static let pressFill = Color(dark: 0x0A0B0C, light: 0xE6E5E0)
    static let pressShade = ink(dark: (0, 0.8), light: (20 / 255, 0.26))
    static let pressEdge = ink(dark: (0, 0.45), light: (20 / 255, 0.10))

    private static func ink(dark: (CGFloat, CGFloat), light: (CGFloat, CGFloat)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let (white, alpha) = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(white: white, alpha: alpha)
        })
    }

    static let bg = Color(dark: 0x0F1114, light: 0xF6F7F8)
    static let bg2 = section
    static let bg3 = raised
    static let line = Color(dark: 0x23272C, light: 0xD5D9DE)
    static let fg = Color.frosted(CalmPalette.fg, ink: { $0.fg })
    static let fg2 = Color.frosted(CalmPalette.fg2, ink: { $0.fg2 })
    static let fg3 = Color.frosted(CalmPalette.fg3, ink: { $0.fg3 })
    /// A session's id: secondary ink, a step above `fg2`.
    static let idInk = Color.frosted(CalmPalette.idInk, hue: { $0.idInk })
    /// The faintest text: ages, counts and other things you only read when you look for them.
    static let fg4 = Color.frosted(CalmPalette.fg4, ink: { $0.fg4 })
    /// A secondary ink as drawn where glass is (`GlassPlan.faintestInkOnGlass`): `fg3` and `fg4` are raised to `fg2`.
    static func glassInk(_ ink: GlassPlan.Ink, onGlass: Bool = true) -> Color {
        switch onGlass ? GlassPlan.inkOnGlass(ink) : ink {
        case .fg: fg
        case .fg2: fg2
        case .fg3: fg3
        case .fg4: fg4
        }
    }

    static let dim = Color(dark: 0x7B828A, light: 0x6A717A)
    static let pane = Color(dark: 0x0C0D0F, light: 0xFFFFFF)
    static let paneHeader = Color(dark: 0x121316, light: 0xF1F2F4)
    static let paneActive = Color(dark: 0xAAB0B8, light: 0x4F565E)
    static let chip = Color(dark: 0x1F2328, light: 0xE4E7EB)
    static let selected = Color(CalmPalette.selected)
    static let keyCap = Color(CalmPalette.keyCap)
    static let keyCapBorder = Color(CalmPalette.keyCapBorder)
    static let inverse = Color(CalmPalette.inverse)
    static let ink = Color(CalmPalette.ink)
    static let terminalText = Color(dark: 0xCFD3D8, light: 0x24292F)
    /// A solid fill for a primary action drawn directly on the window (white in dark, near-black in light), and the
    /// text on it (`ink` is the matching text).
    static func solid(_ dark: UInt32 = 0xFFFFFF) -> Color { Color(dark: dark, light: 0x23272C) }
    /// Text and marks on a `solid` fill.
    static let onSolid = Color(dark: 0x000000, light: 0xFFFFFF)
    /// A line or mark drawn on a bright state fill: black in dark, white in light.
    static func onFill(_ alpha: Double) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(white: 0, alpha: alpha) : NSColor(white: 1, alpha: alpha * 2)
        })
    }

    /// Diagonal hatching for what waits.
    static let hatch = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.06) : NSColor(white: 0, alpha: 0.06)
    })
    /// What dims what is behind a dialog or drawer; a shadow under one.
    static let scrim = Color(dark: 0x000000, light: 0x1B1E22)
    /// What the blue and green buttons write in.
    static let onAccent = Color(CalmPalette.onAccent)

    /// A shadow's colour at `strength` (its dark-mode opacity): in light the same shadow is softer, since a dark
    /// shadow on a pale canvas reads far heavier than on a dark one.
    static func shadow(_ strength: Double) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(white: 0, alpha: dark ? strength : strength * 0.4)
        })
    }

    /// What dims the window behind a dialog: black at half in dark, a lighter veil in light.
    static let veil = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0, alpha: 0.5) : NSColor(white: 0.08, alpha: 0.28)
    })

    /// The soft lift a section has in light, where dark uses its edge alone.
    static let sectionShadow = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .clear : NSColor(white: 0.1, alpha: 0.07)
    })

    /// The inner shade of a sunken well: strong in dark, a light inset in light.
    static let wellShade = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0, alpha: 0.35) : NSColor(white: 0.1, alpha: 0.12)
    })

    // State hues. Org colors never use these.
    static let busy = Color.frosted(CalmPalette.busy, hue: { $0.busy })
    static let block = Color.frosted(CalmPalette.block, hue: { $0.block })
    static let ask = Color.frosted(CalmPalette.ask, hue: { $0.ask })
    static let done = Color.frosted(CalmPalette.done, hue: { $0.done })
    static let err = Color.frosted(CalmPalette.err, hue: { $0.err })

    /// A kind of work's hue: its badge and its Start work chip. Drawn as text on a tint, never as a state dot.
    static func kind(_ kind: WorkKind) -> Color {
        switch kind {
        case .feat: Color.adaptive(0x8FB4FF, lightness: CalmPalette.chipTextLightness)
        case .fix: Color.adaptive(0xFF8F8F, lightness: CalmPalette.chipTextLightness)
        case .refactor: Color.adaptive(0xC9A0FF, lightness: CalmPalette.chipTextLightness)
        case .docs: Color.adaptive(0x7FD1C7, lightness: CalmPalette.chipTextLightness)
        case .chore: Color.adaptive(0x9AA0AD, lightness: CalmPalette.chipTextLightness)
        case .plan: Color.adaptive(0xE8C36A, lightness: CalmPalette.chipTextLightness)
        }
    }

    static func modeColor(_ mode: Mode) -> Color {
        switch mode {
        case .normal: inverse
        case .insert: done
        case .visual: block
        case .command: ask
        case .hint: hint
        }
    }

    /// The status card's pill: the name's colour (`ModeName`): the mode's, or FILTER's blue, ASK's pink, ZOOM's
    /// periwinkle.
    static func modeColor(_ name: ModeName) -> Color {
        switch name {
        case .filter: filter
        case .ask: askMode
        case .run: run
        case .zoom: zoom
        default: modeColor(name.mode)
        }
    }

    /// ASK's pink: the pill and the ring of the ask being answered. Not `ask`, the violet of a question mark and
    /// COMMAND.
    static let askMode = Color.adaptive(0xF59BC4)
    /// RUN's lime: the pill of the Runs card holding the keys.
    static let run = Color.adaptive(0xD4E87A)
    /// ZOOM's periwinkle: the pill of a pane or a thread filling the window.
    static let zoom = Color.adaptive(0x9AA4FF)

    /// HINT's teal: jump labels and the keys it reveals.
    static let hint = Color.frosted(CalmPalette.hint, hue: { $0.hint })
    /// What the FILTER mode's field and pill draw in.
    static let filter = busy

    // The faces (`CalmFace`, the mono-forward stance): a view picks a role, never a face. `ui` is the chrome role:
    // the tuned mono face at 92% of the sans size the design names, weights 400 and 600, slashed zero. `prose` is the
    // sans role, for paragraphs only (Recall answers, the agent's text, summaries, help sentences). `mono` is the same
    // face as `ui` for the data a view already sized for mono. This is the one place a face is named.

    /// The tuned mono face at `size` as drawn, in `CalmFace`'s weights, with tabular figures and a slashed zero.
    private static func monoFont(_ size: CGFloat, _ weight: Font.Weight) -> Font {
        let weight: Font.Weight = CalmFace.weight(weight.css, role: .chrome) >= 600 ? .semibold : .regular
        let base = NSFont(name: "JetBrains Mono", size: size)
            ?? NSFont.monospacedSystemFont(ofSize: size, weight: weight.ns)
        let traits: [NSFontDescriptor.TraitKey: Any] = [.weight: weight.ns]
        let features: [[NSFontDescriptor.FeatureKey: Int]] = [
            [.typeIdentifier: 14, .selectorIdentifier: 4], // Typographic extras: slashed zero on.
            [.typeIdentifier: 6, .selectorIdentifier: 0], // Number spacing: monospaced numbers.
        ]
        let descriptor = base.fontDescriptor.addingAttributes([.traits: traits, .featureSettings: features])
        return Font(NSFont(descriptor: descriptor, size: size) ?? base)
    }

    /// One column of the mono face at `size`: what a view measures a line of mono text in.
    static func monoColumn(_ size: CGFloat) -> CGFloat {
        let font = NSFont(name: "JetBrains Mono", size: size) ?? .monospacedSystemFont(ofSize: size, weight: .regular)
        return max(("0" as NSString).size(withAttributes: [.font: font]).width, 6)
    }

    /// Chrome: mono, at the share of the sans size `CalmFace` sets.
    static func ui(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        monoFont(CGFloat(CalmFace.size(Double(size), role: .chrome)), weight)
    }

    /// Data a view already sized for mono: the same face, at the size given.
    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        monoFont(size, weight)
    }

    /// Prose: sans, at the size given, the weight asked for.
    static func prose(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    /// A step of the type scale (`CalmType`): the size and weight from the one table.
    static func ui(_ step: CalmType.Step) -> Font {
        ui(CGFloat(step.size), weight: step.weight >= 600 ? .semibold : .regular)
    }

    /// The deep green of the one primary button, top to bottom, its text and its inner rim.
    static let primaryTop = Color(CalmPalette.primaryTop)
    static let primaryBottom = Color(CalmPalette.primaryBottom)
    static let primaryText = Color(CalmPalette.primaryText)
    static let primaryRim = Color(CalmPalette.primaryRim).opacity(CalmPalette.primaryRimOpacity)
}

/// Org and repo colors: hues away from the state hues, so a chip is never mistaken for a status.
enum OrgPalette: String, CaseIterable, Sendable {
    case teal, pink, lime, orange, periwinkle, sky

    var foreground: Color {
        switch self {
        case .teal: Color.adaptive(0x73DFDF, lightness: CalmPalette.chipTextLightness)
        case .pink: Color.adaptive(0xFDB0D4, lightness: CalmPalette.chipTextLightness)
        case .lime: Color.adaptive(0xC2D58A, lightness: CalmPalette.chipTextLightness)
        case .orange: Color.adaptive(0xFFB88F, lightness: CalmPalette.chipTextLightness)
        case .periwinkle: Color.adaptive(0xC3C2FF, lightness: CalmPalette.chipTextLightness)
        case .sky: Color.adaptive(0x82D7FF, lightness: CalmPalette.chipTextLightness)
        }
    }

    var swatch: Color {
        switch self {
        case .teal: Color.adaptive(0x3BCFCF, lightness: 0.52)
        case .pink: Color.adaptive(0xF197C2, lightness: 0.52)
        case .lime: Color.adaptive(0xADC367, lightness: 0.52)
        case .orange: Color.adaptive(0xF5A06F, lightness: 0.52)
        case .periwinkle: Color.adaptive(0xAFACFF, lightness: 0.52)
        case .sky: Color.adaptive(0x59C5F5, lightness: 0.52)
        }
    }

    /// The chip background: 16% of the swatch over the chip base, as in the design.
    var background: Color { swatch.opacity(0.16) }

    /// A stable automatic color for an org that has none configured.
    static func automatic(for name: String) -> OrgPalette {
        let sum = name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return allCases[sum % allCases.count]
    }
}

/// Host colours: the palette minus lime and orange, which read as green and amber (done and needs-you).
enum HostPalette {
    static let colors: [OrgPalette] = [.teal, .periwinkle, .pink, .sky]

    /// `[hosts.x] color`, else one picked from the name.
    static func color(for host: String, configured: String?) -> OrgPalette {
        if let configured, let color = OrgPalette(rawValue: configured), colors.contains(color) { return color }
        let sum = host.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return colors[sum % colors.count]
    }
}

extension Color {
    /// A colour that is `dark` in a dark appearance and `light` in a light one.
    init(dark: UInt32, light: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        })
    }

    /// A hue designed for dark panels, kept as it is there and darkened (same hue and saturation) to `lightness` in a
    /// light appearance, so a state colour or a chip's text still reads on a pale background.
    static func adaptive(_ hex: UInt32, lightness: Double = 0.38) -> Color {
        Color(CalmPalette.adaptive(hex, lightness: lightness))
    }

    init(_ pair: HexPair) { self.init(dark: pair.dark, light: pair.light) }

    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension Repo {
    /// The repo's color from config (`[repos."org/name"] color`), else its org's (`[orgs.<name>] color`), else one
    /// picked from the org's name.
    @MainActor var color: OrgPalette { Palette.shared.color(for: self) }
}

/// Org and repo colors from config, observed so chips redraw when config.toml changes.
@MainActor
@Observable
final class Palette {
    static let shared = Palette()
    private(set) var orgs: [String: OrgPalette] = [:]
    private(set) var repos: [String: OrgPalette] = [:]

    func apply(_ config: HeedConfig) {
        orgs = config.orgColors.compactMapValues(OrgPalette.init(rawValue:))
        repos = config.repos.compactMapValues { $0.color.flatMap(OrgPalette.init(rawValue:)) }
    }

    func color(for repo: Repo) -> OrgPalette {
        repos[repo.slug] ?? orgs[repo.org] ?? orgs[repo.org.lowercased()] ?? OrgPalette
            .automatic(for: repo.org.lowercased())
    }
}

/// Org avatars as images, observed so tiles redraw when one arrives. Disk reads and downloads run off the main
/// actor (`AvatarCache`); this only holds decoded images.
@MainActor
@Observable
final class Avatars {
    static let shared = Avatars()
    private(set) var images: [String: NSImage] = [:]
    private var requested: Set<String> = []
    private let cache = AvatarCache.default()

    func image(for org: String) -> NSImage? { images[org.lowercased()] }

    /// Shows cached avatars at once, then refreshes missing or week-old ones in the background (from `urls`, by
    /// lowercased name, where the API gave one: a bot's or app's avatar is not at github.com/<name>.png).
    func load(_ orgs: [String], urls: [String: URL] = [:]) {
        let wanted = Set(orgs.map { $0.lowercased() }).subtracting(requested)
        guard !wanted.isEmpty else { return }
        requested.formUnion(wanted)
        let cache = cache
        Task.detached(priority: .utility) {
            var stale: [String] = []
            for org in wanted {
                if let data = cache.cached(org) { await self.store(org, data) }
                if cache.isStale(org) { stale.append(org) }
            }
            for org in stale {
                if let data = await cache.refresh(org, from: urls[org]) { await self.store(org, data) }
            }
        }
    }

    private func store(_ org: String, _ data: Data) {
        if let image = NSImage(data: data) { images[org] = image }
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1
        )
    }
}

/// Applies `[ui] appearance`: the app's appearance (which every dynamic token in `Theme` resolves against) and the
/// terminal panes' colours. The last choice is kept in UserDefaults so the next launch draws in it before config.toml
/// has been read.
@MainActor
enum AppearanceControl {
    private static let key = "appearance"
    private static var observation: NSKeyValueObservation?
    private static var darkTerminal = UserDefaults.standard.bool(forKey: "darkTerminal")
    /// What Zen forces while it is on (`[zen] appearance`); `.auto` while it is off, so nothing lingers after it.
    private static var zenForced = ZenAppearance.auto

    /// At launch, before any window: the last choice.
    static func applyStored() {
        let stored = UserDefaults.standard.string(forKey: key).flatMap(Appearance.init(rawValue:)) ?? .system
        set(stored)
        // Following macOS: the panes change when the system does.
        observation = NSApp.observe(\.effectiveAppearance) { _, _ in
            MainActor.assumeIsolated { syncTerminals() }
        }
    }

    static func apply(_ appearance: Appearance, darkTerminal: Bool = false, remember: Bool = true) {
        if remember {
            UserDefaults.standard.set(appearance.rawValue, forKey: key)
            UserDefaults.standard.set(darkTerminal, forKey: "darkTerminal")
        }
        self.darkTerminal = darkTerminal
        set(appearance)
    }

    private static func set(_ appearance: Appearance) {
        NSApp.appearance = switch appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
        syncTerminals()
    }

    /// Zen on with `[zen] appearance` forcing a scheme (or `.auto`: Zen off, or following the window): the terminals
    /// take that scheme's palette, and go back to the window's the moment it is `.auto` again.
    static func setZen(_ forced: ZenAppearance) {
        guard forced != zenForced else { return }
        zenForced = forced
        syncTerminals()
    }

    private static func syncTerminals() {
        let systemDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let forced = zenForced.forcedDark
        let windowDark = forced ?? systemDark
        let dark = zenForced.terminalDark(windowIsDark: systemDark, darkTerminal: darkTerminal)
        TerminalTheme.shared.darkTerminal = forced == nil ? darkTerminal : false
        TerminalTheme.shared.windowDark = windowDark
        #if HEED_GHOSTTY
            GhosttyRuntime.onColorsChanged = { TerminalTheme.shared.live = GhosttyRuntime.colors }
            GhosttyRuntime.setAppearance(dark: dark)
        #endif
    }
}

private extension Font.Weight {
    /// The CSS weight this rounds to: 600 from semibold up, else 400.
    var css: Int { self == .semibold || self == .bold || self == .heavy || self == .black ? 600 : 400 }

    var ns: NSFont.Weight { css >= 600 ? .semibold : .regular }
}

extension Text {
    /// Prose in a `Text`: sans at `size`, with no tracking.
    func prose(_ size: CGFloat = 13, weight: Font.Weight = .regular) -> Text {
        font(Theme.prose(size, weight: weight)).tracking(0)
    }
}

extension View {
    /// Chrome tracking (-0.015 em of a 12 pt face), set once near the root; the descendants' text inherits it.
    func calmTracking() -> some View { tracking(CGFloat(CalmFace.trackingPoints(size: 12, weight: 400, role: .chrome)))
    }

    /// A paragraph: sans at `size`, line height 1.5, no tracking, wrapping at the 68-character measure.
    func proseBlock(_ size: CGFloat = 13, weight: Font.Weight = .regular) -> some View {
        font(Theme.prose(size, weight: weight))
            .tracking(0)
            .lineSpacing(CGFloat(size) * CGFloat(CalmFace.proseLineHeight - 1.2))
            .frame(maxWidth: CGFloat(CalmFace.proseWidth(size: size)), alignment: .leading)
    }
}
