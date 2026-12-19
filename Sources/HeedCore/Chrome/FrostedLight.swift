import Foundation

// The Frosted light theme (direction C, designed in heed-plans/light/frosted2): layered glass in a light appearance.
//
// Everything here is light only and sits beside `CalmPalette`; it replaces none of it. There is no dark member on
// purpose: a dark appearance never asks this file for anything, so dark cannot move (`FrostedLightTests` also pins
// every dark value of `CalmPalette`). The app layer (`Theme/Frosted.swift`) turns these values into materials; the
// contrast checks below run on plain hex, on the opaque worst-case floor each material is held to, so no test needs
// a window.

/// How thick a layer of glass is: thin (a sidebar), regular (an island, the status bar) or thick (the terminal, a
/// modal, a popover). A thicker layer carries more white tint, and so holds more contrast over a busy desktop.
public enum CalmMaterial: String, CaseIterable, Sendable {
    case thin, regular, thick
}

/// Which of the three looks a Frosted surface wears. Reduce Transparency draws solid tinted islands (the look the
/// docs' screenshots use, since an offscreen render has no desktop to sample); Increase Contrast adds strong edges,
/// darker text and hues, and drops the translucency too.
public enum FrostedMode: String, CaseIterable, Sendable {
    case glass, reduceTransparency, increaseContrast
}

/// The two macOS display options that change how glass is drawn (`NSWorkspace.shared.accessibilityDisplayShould...`).
public struct AccessibilityDisplay: Equatable, Sendable {
    public var reduceTransparency: Bool
    public var increaseContrast: Bool

    public init(reduceTransparency: Bool = false, increaseContrast: Bool = false) {
        self.reduceTransparency = reduceTransparency
        self.increaseContrast = increaseContrast
    }
}

/// One shadow of a surface's stack, in the mockup's CSS terms: offset down by `y`, blurred by `blur` (a SwiftUI
/// radius is half of that), in the cool ink at `alpha`.
public struct GlassShadow: Equatable, Sendable {
    public var y: Double
    public var blur: Double
    public var alpha: Double

    public init(y: Double, blur: Double, alpha: Double) {
        self.y = y
        self.blur = blur
        self.alpha = alpha
    }
}

/// What one thickness of glass is made of: the tint laid over the system material, what Reduce Transparency draws in
/// its place, and the edge stack (inner edge, top highlight, outer hairline, shadows).
public struct GlassSpec: Equatable, Sendable {
    public var material: CalmMaterial
    /// White at this opacity over the system material, over an ordinary desktop.
    public var tintAlpha: Double
    /// The same when the desktop behind is dark or saturated: the status hues fall under 4.5:1 first below this.
    public var darkBackdropAlpha: Double
    /// What Reduce Transparency draws, and what Increase Contrast draws.
    public var solid: UInt32
    public var solidIncreaseContrast: UInt32
    /// The 1 pt white edge just inside the shape, the 1 pt top highlight, and the 0.5 pt cool hairline outside it.
    public var innerEdgeAlpha: Double
    public var topHighlightAlpha: Double
    public var outerHairlineAlpha: Double
    /// The same hairline under Reduce Transparency (firmer) and Increase Contrast (1 pt, near black; thick 1.5 pt).
    public var outerHairlineAlphaSolid: Double
    public var outerLineAlphaIncreaseContrast: Double
    public var outerLineWidthIncreaseContrast: Double
    public var shadows: [GlassShadow]
    public var shadowsSolid: [GlassShadow]

    /// The opacity of the tint for `mode`: glass uses the tint, the two fallbacks a solid fill.
    public func fillAlpha(_ mode: FrostedMode, darkBackdrop: Bool = false) -> Double {
        mode == .glass ? (darkBackdrop ? darkBackdropAlpha : tintAlpha) : 1
    }

    /// The solid colour a fallback draws.
    public func solidFill(_ mode: FrostedMode) -> UInt32 { mode == .increaseContrast ? solidIncreaseContrast : solid }

    /// The opaque worst-case surface the contrast checks run on: the glass tint over the darkest desktop it is held
    /// for (flat graphite at the tint, or near black at the dark-backdrop tint, whichever is darker), as plain hex.
    public var floor: UInt32 {
        let flat = Contrast.blend(0xFFFFFF, over: FrostedLight.graphite, alpha: tintAlpha)
        let dark = Contrast.blend(0xFFFFFF, over: FrostedLight.nearBlack, alpha: darkBackdropAlpha)
        return Contrast.luminance(flat) <= Contrast.luminance(dark) ? flat : dark
    }
}

/// A text colour as the design draws it: an ink and an opacity, like `labelColor`, blended over what is under it.
public struct FrostedInk: Equatable, Sendable {
    public var hex: UInt32
    public var alpha: Double

    public init(hex: UInt32, alpha: Double) {
        self.hex = hex
        self.alpha = alpha
    }

    public func over(_ background: UInt32) -> UInt32 { Contrast.blend(hex, over: background, alpha: alpha) }
}

/// The ink ramps and state hues of one mode.
public struct FrostedRamp: Equatable, Sendable {
    public var fg: FrostedInk
    public var fg2: FrostedInk
    public var fg3: FrostedInk
    public var fg4: FrostedInk
    public var idInk: UInt32
    public var busy: UInt32
    public var block: UInt32
    public var ask: UInt32
    public var done: UInt32
    public var err: UInt32
    public var hint: UInt32

    /// The five state hues that are text, with their names.
    public var hues: [(name: String, hex: UInt32)] {
        [("busy", busy), ("block", block), ("ask", ask), ("done", done), ("err", err), ("hint", hint)]
    }
}

/// An accent colour of the system, as the fill a button or ring takes, the label on it and the text-safe ink derived
/// from it. The app asks the system (`NSColor.controlAccentColor`) and derives these at run time.
public struct FrostedAccent: Equatable, Sendable {
    public var fill: UInt32
    public var label: UInt32
    public var ink: UInt32
}

public enum FrostedLight {
    /// The darkest flat desktop the default tint is held for (the mockup's "Graphite flat grey") and the darkest one
    /// the dark-backdrop tint is held for.
    public static let graphite: UInt32 = 0x8C8F96
    public static let nearBlack: UInt32 = 0x0B0D16

    /// Which look the display options ask for. Increase Contrast wins: it drops the translucency as well. `solid` (the
    /// `solid` tint) asks for the Reduce Transparency look whatever the display options say.
    public static func mode(_ display: AccessibilityDisplay, solid: Bool = false) -> FrostedMode {
        if display.increaseContrast { return .increaseContrast }
        if display.reduceTransparency || solid { return .reduceTransparency }
        return .glass
    }

    /// Whether Frosted draws at all: only in a light appearance, and only while it is switched on. Dark never does.
    public static func isActive(enabled: Bool, dark: Bool) -> Bool { enabled && !dark }

    // MARK: Materials

    private static func shadows(_ steps: [(Double, Double, Double)]) -> [GlassShadow] {
        steps.map { GlassShadow(y: $0.0, blur: $0.1, alpha: $0.2) }
    }

    public static func spec(_ material: CalmMaterial) -> GlassSpec {
        switch material {
        case .thin: GlassSpec(
                material: .thin, tintAlpha: 0.64, darkBackdropAlpha: 0.88, solid: 0xF5F6F8,
                solidIncreaseContrast: 0xF7F9FD,
                innerEdgeAlpha: 0.45, topHighlightAlpha: 0.85, outerHairlineAlpha: 0.16, outerHairlineAlphaSolid: 0.26,
                outerLineAlphaIncreaseContrast: 0.70, outerLineWidthIncreaseContrast: 1,
                shadows: shadows([(8, 24, 0.09)]), shadowsSolid: shadows([(6, 16, 0.08)])
            )
        case .regular: GlassSpec(
                material: .regular, tintAlpha: 0.78, darkBackdropAlpha: 0.90, solid: 0xFAFAFB,
                solidIncreaseContrast: 0xF7F9FD,
                innerEdgeAlpha: 0.55, topHighlightAlpha: 0.95, outerHairlineAlpha: 0.20, outerHairlineAlphaSolid: 0.28,
                outerLineAlphaIncreaseContrast: 0.70, outerLineWidthIncreaseContrast: 1,
                shadows: shadows([(1, 2, 0.08), (10, 28, 0.12), (28, 56, 0.07)]),
                shadowsSolid: shadows([(1, 2, 0.10), (8, 20, 0.10)])
            )
        case .thick: GlassSpec(
                material: .thick, tintAlpha: 0.92, darkBackdropAlpha: 0.96, solid: 0xFFFFFF,
                solidIncreaseContrast: 0xFFFFFF,
                innerEdgeAlpha: 0.70, topHighlightAlpha: 1, outerHairlineAlpha: 0.24, outerHairlineAlphaSolid: 0.32,
                outerLineAlphaIncreaseContrast: 0.80, outerLineWidthIncreaseContrast: 1.5,
                shadows: shadows([(2, 4, 0.08), (14, 36, 0.16), (34, 70, 0.10)]),
                shadowsSolid: shadows([(14, 36, 0.16)])
            )
        }
    }

    /// The cool ink the shadows and hairlines are drawn in.
    public static let shadowInk: UInt32 = 0x1A1814
    public static let hairlineInk: UInt32 = 0x14161A

    // MARK: Canvas and window

    /// What the window draws under the islands when it cannot show the desktop: Reduce Transparency and Increase
    /// Contrast. In glass the window is the system's own behind-window material, washed by `windowWash`.
    public static func canvas(_ mode: FrostedMode) -> UInt32 { mode == .increaseContrast ? 0xD9DADD : 0xE8E9EC }

    /// A faint cool wash over the behind-window material, so the window reads as one even over a plain desktop.
    public static let windowWash: (hex: UInt32, alpha: Double) = (0xD4DCEC, 0.30)

    // MARK: Ink

    private static func ink(_ hex: UInt32, _ alpha: Double) -> FrostedInk { FrostedInk(hex: hex, alpha: alpha) }

    /// Ink ramps and hues. Glass and Reduce Transparency share the ramp (the fallback's solids are as light as the
    /// floor); Increase Contrast is darker everywhere and solid, so its faintest step is readable text too.
    public static func ramp(_ mode: FrostedMode) -> FrostedRamp {
        switch mode {
        case .glass, .reduceTransparency: FrostedRamp(
                fg: ink(0x0E1013, 0.96), fg2: ink(0x121417, 0.84), fg3: ink(0x121417, 0.72), fg4: ink(0x121417, 0.56),
                idInk: 0x23272C, busy: 0x1452C0, block: 0x855000, ask: 0x6330B8, done: 0x126A38, err: 0xAF2119,
                hint: 0x096363
            )
        case .increaseContrast: FrostedRamp(
                fg: ink(0x05070F, 1), fg2: ink(0x161C30, 1), fg3: ink(0x2B3350, 1), fg4: ink(0x434C6A, 1),
                idInk: 0x161C30, busy: 0x0B3F9E, block: 0x6B3C00, ask: 0x4F1E96, done: 0x0B5528, err: 0x8F1610,
                hint: 0x075252
            )
        }
    }

    // MARK: Accent

    /// The accent when the system gives none to read: heed's blue.
    public static let fallbackAccent: UInt32 = 0x0A64E0

    /// The selection's fill and ring, as the accent's opacity: a row, a segmented control, a chip.
    public static let selectionFillAlpha = 0.15
    public static let selectionRingAlpha = 0.48
    /// Increase Contrast: a stronger fill and a 2 pt ring at full strength.
    public static let selectionFillAlphaIncreaseContrast = 0.20
    public static let selectionRingWidthIncreaseContrast = 2.0

    /// The text on an accent fill: white where it holds 4.5:1, else a near-black (yellow).
    public static func label(on fill: UInt32) -> UInt32 {
        Contrast.ratio(0xFFFFFF, fill) >= 4.5 ? 0xFFFFFF : 0x1A1400
    }

    /// The accent as text on glass: the same hue and saturation, as light as it can be while it holds `target`
    /// against `surface` (4.8 leaves room for the blend's rounding).
    public static func ink(of fill: UInt32, on surface: UInt32, target: Double = 4.8) -> UInt32 {
        var lightness = min(HexColor.hsl(fill).lightness, 0.38)
        var candidate = HexColor.hex(
            hue: HexColor.hsl(fill).hue, saturation: HexColor.hsl(fill).saturation, lightness: lightness
        )
        while Contrast.ratio(candidate, surface) < target, lightness > 0.04 {
            lightness -= 0.01
            candidate = HexColor.hex(
                hue: HexColor.hsl(fill).hue, saturation: HexColor.hsl(fill).saturation, lightness: lightness
            )
        }
        return candidate
    }

    /// The accent's fill, label and text-safe ink, checked against the thinnest material's floor.
    public static func accent(fill: UInt32) -> FrostedAccent {
        let floor = spec(.thin).floor
        let tinted = selection(accent: fill, over: floor)
        let darker = Contrast.luminance(tinted) < Contrast.luminance(floor) ? tinted : floor
        return FrostedAccent(fill: fill, label: label(on: fill), ink: ink(of: fill, on: darker))
    }

    /// The eight system accents as the mockup approximates them. The app reads the real one at run time.
    public static let systemAccents: [(name: String, fill: UInt32)] = [
        ("blue", 0x0A64E0), ("purple", 0x9A4BA6), ("pink", 0xD42A6C), ("red", 0xD12F36), ("orange", 0xBC5600),
        ("yellow", 0xE3B100), ("green", 0x298021), ("graphite", 0x6C6E76),
    ]

    /// A selected row lifts the glass under it first (white at this opacity), then takes the accent's tint: so the
    /// status
    /// hues in the row hold 4.5:1 even over the thinnest glass on the worst desktop, whatever the accent. Increase
    /// Contrast is solid and needs no lift.
    public static let selectionLiftAlpha = 0.60

    /// The colour of a selected row over `surface`: the lift, then the accent at its fill opacity.
    public static func selection(accent: UInt32, over surface: UInt32, mode: FrostedMode = .glass) -> UInt32 {
        let base = mode == .increaseContrast ? surface : Contrast.blend(
            0xFFFFFF,
            over: surface,
            alpha: selectionLiftAlpha
        )
        return Contrast.blend(
            accent, over: base,
            alpha: mode == .increaseContrast ? selectionFillAlphaIncreaseContrast : selectionFillAlpha
        )
    }

    /// The same as one colour with an opacity, to lay over whatever is behind: what the app draws a selected row with.
    public static func selectionFill(accent: UInt32, mode: FrostedMode = .glass) -> FrostedInk {
        if mode == .increaseContrast { return FrostedInk(hex: accent, alpha: selectionFillAlphaIncreaseContrast) }
        let tint = selectionFillAlpha, lift = selectionLiftAlpha
        let white = lift * (1 - tint), total = tint + white
        func channel(_ shift: UInt32) -> UInt32 {
            let value = (Double((accent >> shift) & 0xFF) * tint + 255 * white) / total
            return UInt32(value.rounded()) & 0xFF
        }
        return FrostedInk(hex: channel(16) << 16 | channel(8) << 8 | channel(0), alpha: total)
    }

    // MARK: Dock

    /// The actions dock's plum glass: a gradient over a regular glass, top to bottom, as the colour and its opacity.
    /// The dock's glass is the thick one: the mockup's plum over regular glass leaves the hues in its buttons under
    /// 4.5:1 on the worst desktop, so the plum is a little paler and the glass underneath thicker.
    public static let dockMaterial = CalmMaterial.thick
    public static let dockTop: (hex: UInt32, alpha: Double) = (0x7A4EBE, 0.14)
    public static let dockBottom: (hex: UInt32, alpha: Double) = (0x583296, 0.18)
    /// What Reduce Transparency draws, top and bottom, and what Increase Contrast draws.
    public static let dockSolidTop: UInt32 = 0xE5DDF3
    public static let dockSolidBottom: UInt32 = 0xDFD7EE
    public static let dockSolidIncreaseContrast: UInt32 = 0xE4DAF4

    // MARK: Contrast checks

    /// One text colour on one surface, at least `floor`.
    public struct Check: Sendable {
        public var name: String
        public var text: FrostedInk
        public var surface: UInt32
        public var floor: Double

        public var ratio: Double { Contrast.ratio(text.over(surface), surface) }
    }

    /// Every reading text colour on every surface Frosted draws, on the opaque worst-case floor of each. `fg4` is for
    /// ages and counts and is held to 3:1, as in the calm palette; everything else to 4.5:1 (the WCAG number).
    public static func checks() -> [Check] {
        var all: [Check] = []
        func add(_ name: String, _ text: FrostedInk, _ surface: UInt32, _ floor: Double) {
            all.append(Check(name: name, text: text, surface: surface, floor: floor))
        }
        func addRamp(_ prefix: String, _ ramp: FrostedRamp, _ surface: UInt32) {
            add("\(prefix): fg", ramp.fg, surface, 4.5)
            add("\(prefix): fg2", ramp.fg2, surface, 4.5)
            add("\(prefix): fg3", ramp.fg3, surface, 4.5)
            add("\(prefix): idInk", ink(ramp.idInk, 1), surface, 4.5)
            add("\(prefix): fg4", ramp.fg4, surface, 3.0)
            for hue in ramp.hues {
                add("\(prefix): \(hue.name)", ink(hue.hex, 1), surface, 4.5)
            }
        }
        let glass = Self.ramp(.glass)
        for material in CalmMaterial.allCases {
            let spec = spec(material)
            addRamp("\(material) glass floor", glass, spec.floor)
            addRamp(
                "\(material) glass, dark desktop",
                glass,
                Contrast.blend(0xFFFFFF, over: nearBlack, alpha: spec.darkBackdropAlpha)
            )
            addRamp("\(material) reduce transparency", glass, spec.solid)
            addRamp("\(material) increase contrast", Self.ramp(.increaseContrast), spec.solidIncreaseContrast)
        }
        // The window's own canvas under the islands, where text sits only in the gutter (a count, a hint).
        addRamp("reduce transparency canvas", glass, canvas(.reduceTransparency))
        addRamp("increase contrast canvas", Self.ramp(.increaseContrast), canvas(.increaseContrast))
        // The plum dock: its body over a thick floor, bottom (darker) stop, and its solid fallbacks.
        let dockFloor = Contrast.blend(dockBottom.hex, over: spec(dockMaterial).floor, alpha: dockBottom.alpha)
        addRamp("dock glass floor", glass, dockFloor)
        addRamp("dock reduce transparency", glass, dockSolidBottom)
        addRamp("dock increase contrast", Self.ramp(.increaseContrast), dockSolidIncreaseContrast)
        // A selected row: the accent's tint over the thinnest floor, for each system accent (the sidebar's row).
        for accent in systemAccents {
            let tinted = selection(accent: accent.fill, over: spec(.thin).floor)
            addRamp("selection on \(accent.name)", glass, tinted)
            let strong = selection(
                accent: accent.fill,
                over: spec(.thin).solidIncreaseContrast,
                mode: .increaseContrast
            )
            addRamp("selection increase contrast on \(accent.name)", Self.ramp(.increaseContrast), strong)
            let derived = Self.accent(fill: accent.fill)
            add("accent ink on \(accent.name) floor", ink(derived.ink, 1), spec(.thin).floor, 4.5)
            add("accent ink on \(accent.name) tint", ink(derived.ink, 1), tinted, 4.5)
            add("label on \(accent.name) fill", ink(derived.label, 1), derived.fill, 4.5)
        }
        return all
    }
}
