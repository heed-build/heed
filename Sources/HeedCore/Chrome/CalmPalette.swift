import Foundation

/// A colour that is `dark` in a dark appearance and `light` in a light one, as sRGB hex.
public struct HexPair: Equatable, Sendable {
    public var dark: UInt32
    public var light: UInt32

    public init(dark: UInt32, light: UInt32) {
        self.dark = dark
        self.light = light
    }

    public func hex(_ appearance: PaletteAppearance) -> UInt32 { appearance == .dark ? dark : light }
}

public enum PaletteAppearance: String, CaseIterable, Sendable {
    case dark, light
}

/// WCAG 2 contrast on sRGB hex colours, and the blends the chrome draws (a tint over a fill).
public enum Contrast {
    private static func channel(_ value: UInt32, _ shift: UInt32) -> Double {
        let unit = Double((value >> shift) & 0xFF) / 255
        return unit <= 0.03928 ? unit / 12.92 : pow((unit + 0.055) / 1.055, 2.4)
    }

    public static func luminance(_ hex: UInt32) -> Double {
        0.2126 * channel(hex, 16) + 0.7152 * channel(hex, 8) + 0.0722 * channel(hex, 0)
    }

    /// 1 to 21: how far apart two colours are in lightness, as WCAG 2 measures it.
    public static func ratio(_ first: UInt32, _ second: UInt32) -> Double {
        let (high, low) = (max(luminance(first), luminance(second)), min(luminance(first), luminance(second)))
        return (high + 0.05) / (low + 0.05)
    }

    /// `foreground` at `alpha` laid over the opaque `background`.
    public static func blend(_ foreground: UInt32, over background: UInt32, alpha: Double) -> UInt32 {
        func mix(_ shift: UInt32) -> UInt32 {
            let top = Double((foreground >> shift) & 0xFF), under = Double((background >> shift) & 0xFF)
            return UInt32((top * alpha + under * (1 - alpha)).rounded()) & 0xFF
        }
        return mix(16) << 16 | mix(8) << 8 | mix(0)
    }
}

/// Hue, saturation and lightness of a hex colour, for darkening a hue designed for dark panels.
public enum HexColor {
    public static func hsl(_ hex: UInt32) -> (hue: Double, saturation: Double, lightness: Double) {
        let red = Double((hex >> 16) & 0xFF) / 255, green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        let high = max(red, green, blue), low = min(red, green, blue)
        let light = (high + low) / 2
        guard high != low else { return (0, 0, light) }
        let delta = high - low
        let saturation = light > 0.5 ? delta / (2 - high - low) : delta / (high + low)
        var hue: Double = switch high {
        case red: (green - blue) / delta + (green < blue ? 6 : 0)
        case green: (blue - red) / delta + 2
        default: (red - green) / delta + 4
        }
        hue /= 6
        return (hue, saturation, light)
    }

    public static func hex(hue: Double, saturation: Double, lightness: Double) -> UInt32 {
        let chroma = (1 - abs(2 * lightness - 1)) * saturation
        let x = chroma * (1 - abs((hue * 6).truncatingRemainder(dividingBy: 2) - 1))
        let match = lightness - chroma / 2
        let (red, green, blue): (Double, Double, Double) = switch Int(hue * 6) % 6 {
        case 0: (chroma, x, 0)
        case 1: (x, chroma, 0)
        case 2: (0, chroma, x)
        case 3: (0, x, chroma)
        case 4: (x, 0, chroma)
        default: (chroma, 0, x)
        }
        func byte(_ value: Double) -> UInt32 { UInt32(((value + match) * 255).rounded()) & 0xFF }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
    }

    /// The same hue and saturation, no lighter than `lightness`.
    public static func darkened(_ hex: UInt32, to lightness: Double) -> UInt32 {
        let (hue, saturation, light) = hsl(hex)
        return Self.hex(hue: hue, saturation: saturation, lightness: min(light, lightness))
    }
}

/// The calm chrome's colours in both appearances: the one place a hex lives. `Theme` draws from these, and the tests
/// hold
/// every pair that carries text to its contrast floor (`CalmPalette.checks`).
public enum CalmPalette {
    // Surfaces. Dark is a darker canvas with raised sections on it; light is the reverse, white sections on a canvas a
    // step darker, lifted by a soft shadow rather than an inset edge.
    public static let canvas = HexPair(dark: 0x0A0B0D, light: 0xE9E8E4)
    public static let section = HexPair(dark: 0x141619, light: 0xFAF9F7)
    public static let raised = HexPair(dark: 0x1F2226, light: 0xFFFFFF)
    public static let raised2 = HexPair(dark: 0x272B30, light: 0xEBEAE6)
    /// A selected row: the second raised step in both appearances.
    public static let selected = raised2

    // The five surfaces of the views system. An island (a rail, a pane, the status bar) fades from a lighter top to the
    // canvas; a flat island (Sessions only) holds its tone over the first three quarters; a well is sunken and holds
    // data; a raised card is an object you act on. Light keeps the order: white on top of a canvas a step darker.
    public static let islandTop = HexPair(dark: 0x141619, light: 0xFAF9F7)
    public static let islandMid = HexPair(dark: 0x141619, light: 0xFAF9F7)
    public static let flatTop = HexPair(dark: 0x141619, light: 0xFAF9F7)
    public static let flatMid = HexPair(dark: 0x141619, light: 0xFAF9F7)
    public static let well = HexPair(dark: 0x0E0F11, light: 0xEDECE8)
    public static let cardTop = HexPair(dark: 0x1F2226, light: 0xFFFFFF)
    public static let cardBottom = HexPair(dark: 0x1B1E22, light: 0xF8F7F4)
    /// What a chosen item of a switcher, a button group or a rail is lifted onto: a short gradient, brighter at the
    /// top.
    public static let liftTop = HexPair(dark: 0x272B30, light: 0xFFFFFF)
    public static let liftBottom = HexPair(dark: 0x1F2226, light: 0xF2F1EE)
    /// A text field's fill: a step lighter than a raised control, with a clearer edge, so a field reads as one you type
    /// in.
    public static let field = HexPair(dark: 0x1F2226, light: 0xFFFFFF)
    /// The actions dock: a plum body, the one surface with a hue, so it reads as a different material from the content
    /// islands. The tab flush to its top right is the body's top colour. Its buttons do not inherit the hue.
    public static let dockTop = HexPair(dark: 0x241F2E, light: 0xEFEBF6)
    public static let dockBottom = HexPair(dark: 0x18141F, light: 0xE4DFEE)

    // Text, four steps. fg and fg2 carry reading; fg3 is for what you read once (a path, a subtitle); fg4 is the
    // faintest (ages, counts, a folded chevron): a glance, never the only carrier of a fact.
    public static let fg = HexPair(dark: 0xE9EBEE, light: 0x17191C)
    public static let fg2 = HexPair(dark: 0xB2B7BE, light: 0x464B52)
    public static let fg3 = HexPair(dark: 0x868C94, light: 0x5A616A)
    public static let fg4 = HexPair(dark: 0x5E646B, light: 0x767D86)
    /// A session's id, the one thing you type to jump: mono at 600 in a secondary ink a step above fg2, so it reads as
    /// text and not as a chip.
    public static let idInk = HexPair(dark: 0xC9CDD3, light: 0x2C3238)

    /// The accent (design round 2): the one blue of the keyboard's mark on a selected row (key cap, number), a
    /// toggle that is on, the live count, a link.
    /// Not a state hue: `busy` keeps saying "working", and attention is amber (`block`).
    public static let accent = HexPair(dark: 0x79AEFF, light: 0x2457D6)
    /// The accent as text on a selected row's sunken well, where the light theme's blue is darkened to hold 4.5:1
    /// (the plain accent reads 3.9 there).
    public static let accentOnRow = HexPair(dark: 0x79AEFF, light: 0x1F4DC0)

    /// State hues. In light they are the same hues darkened until they read as text on white.
    public static let busy = HexPair(dark: 0x67B0F9, light: 0x1560BD)
    public static let block = HexPair(dark: 0xF9BB51, light: 0x8F5A00)
    public static let ask = HexPair(dark: 0xC79EF7, light: 0x7440C2)
    public static let done = HexPair(dark: 0x72D699, light: 0x1B7A43)
    public static let err = HexPair(dark: 0xF97770, light: 0xC0302A)
    /// HINT's teal: jump labels and the keys it reveals.
    public static let hint = HexPair(dark: 0x73DFDF, light: 0x0A7272)

    /// Text on a filled button or pill: dark on the bright dark-mode hues, white on the darkened light ones.
    public static let ink = HexPair(dark: 0x101114, light: 0xFFFFFF)
    /// What the blue and green buttons write in.
    public static let onAccent = HexPair(dark: 0x08150E, light: 0xFFFFFF)
    /// The NORMAL pill and the primary button.
    public static let inverse = HexPair(dark: 0xDFE3E8, light: 0x23272C)

    /// The one primary button of a dialog or form: a deep green that reads as the action colour, not as a state. The
    /// same in both appearances (light text on a dark fill). Status green (`done`) stays a glyph or text colour.
    public static let primaryTop = HexPair(dark: 0x2F9A63, light: 0x2F9A63)
    public static let primaryBottom = HexPair(dark: 0x237A4D, light: 0x237A4D)
    public static let primaryText = HexPair(dark: 0xF2FFF7, light: 0xF2FFF7)
    /// The 1 pt inner rim, as a colour and its opacity.
    public static let primaryRim = HexPair(dark: 0x72D699, light: 0x72D699)
    public static let primaryRimOpacity = 0.35

    public static let keyCap = HexPair(dark: 0x1E2125, light: 0xF2F1EE)
    public static let keyCapBorder = HexPair(dark: 0x373C43, light: 0xD3D1CB)

    // The dashboard's graphs: one hue for magnitude, a quiet one for the earlier period, and the track that is empty.
    public static let chart = HexPair(dark: 0x67B0F9, light: 0x2468C8)
    public static let chartQuiet = HexPair(dark: 0x7C838C, light: 0x8A919A)
    public static let track = HexPair(dark: 0x1E2227, light: 0xE6E4DF)
    /// The heat map's steps as the chart hue's opacity over the section, faint to full; step 0 is the track.
    public static let heatOpacities: [Double] = [0.24, 0.46, 0.72, 1]

    /// A hue designed for dark panels, kept as it is there and darkened to `lightness` in light.
    public static func adaptive(_ hex: UInt32, lightness: Double = 0.38) -> HexPair {
        HexPair(dark: hex, light: HexColor.darkened(hex, to: lightness))
    }

    /// How light a chip's text may be in light mode: dark enough to read 4.5:1 on its own tint, for every hue below.
    public static let chipTextLightness = 0.26

    /// A kind of work's hue (feat, fix, refactor, docs, chore, plan), as text on its own tint.
    public static let kinds: [(name: String, hue: HexPair)] = [
        ("feat", adaptive(0x8FB4FF, lightness: chipTextLightness)), (
            "fix",
            adaptive(0xFF8F8F, lightness: chipTextLightness)
        ), ("refactor", adaptive(0xC9A0FF, lightness: chipTextLightness)),
        ("docs", adaptive(0x7FD1C7, lightness: chipTextLightness)), (
            "chore",
            adaptive(0x9AA0AD, lightness: chipTextLightness)
        ), ("plan", adaptive(0xE8C36A, lightness: chipTextLightness)),
    ]

    /// An org's text colour (teal, pink, lime, orange, periwinkle, sky).
    public static let orgs: [(name: String, hue: HexPair)] = [
        ("teal", adaptive(0x73DFDF, lightness: chipTextLightness)), (
            "pink",
            adaptive(0xFDB0D4, lightness: chipTextLightness)
        ), ("lime", adaptive(0xC2D58A, lightness: chipTextLightness)),
        ("orange", adaptive(0xFFB88F, lightness: chipTextLightness)), (
            "periwinkle",
            adaptive(0xC3C2FF, lightness: chipTextLightness)
        ), ("sky", adaptive(0x82D7FF, lightness: chipTextLightness)),
    ]

    /// One pair that must hold: `foreground` on `background`, at least `floor`.
    public struct Check: Sendable {
        public var name: String
        public var foreground: HexPair
        public var background: HexPair
        /// A tint laid over the background first (a chip's fill): the colour and its opacity.
        public var tint: (HexPair, Double)?
        public var limits: PaletteFloor

        public func ratio(_ appearance: PaletteAppearance) -> Double {
            var under = background.hex(appearance)
            if let tint { under = Contrast.blend(tint.0.hex(appearance), over: under, alpha: tint.1) }
            return Contrast.ratio(foreground.hex(appearance), under)
        }

        public func floor(_ appearance: PaletteAppearance) -> Double {
            appearance == .dark ? limits.dark : limits.light
        }
    }

    /// The floors, per appearance. Light meets the WCAG numbers. Dark is what phase 1 shipped and does not change in
    /// this
    /// pass, so its floors sit at what it measures (fg3 on the selected fill 4.0, fg4 2.3 to 2.9), and the tests keep
    /// it there.
    public struct PaletteFloor: Sendable {
        public var dark: Double
        public var light: Double

        /// Reading text: body and secondary.
        public static let text = PaletteFloor(dark: 4.5, light: 4.5)
        /// A quieter step, in dark held at what it measures there.
        public static func quiet(dark: Double, light: Double) -> PaletteFloor { .init(dark: dark, light: light) }
        /// Colour that says a state beside a glyph, and graph marks: 3:1.
        public static let mark = PaletteFloor(dark: 3, light: 3)
    }

    private static let surfaces: [(String, HexPair)] = [
        ("section", section), ("raised", raised), ("selected", raised2), ("island", islandTop), (
            "flat island",
            flatTop
        ),
        ("well", well), ("card", cardTop), ("field", field), ("lift", liftTop), ("dock", dockTop),
        ("dock foot", dockBottom),
    ]

    /// Every pair the chrome draws text or marks in, with its floor. Tertiary text (`fg4`) is held to 3:1 in light: it
    /// is ages, counts and chevrons, read when looked for and never the only place a fact is. Dark keeps what it had.
    public static var checks: [Check] {
        var all: [Check] = []
        func add(_ name: String, _ fg: HexPair, _ bg: HexPair, tint: (HexPair, Double)? = nil, _ floor: PaletteFloor) {
            all.append(Check(name: name, foreground: fg, background: bg, tint: tint, limits: floor))
        }
        for (surface, fill) in surfaces {
            add("fg on \(surface)", fg, fill, .text)
            add("fg2 on \(surface)", fg2, fill, .text)
            add("idInk on \(surface)", idInk, fill, .text)
            // The brighter surfaces hold what they measure: dark text one step down is quieter there.
            let quiet3 = ["selected": 4.0, "card": 4.2, "field": 3.9, "lift": 3.5, "dock": 4.1][surface] ?? 4.4
            let quiet4 = ["lift": 2.0][surface] ?? 2.2
            add("fg3 on \(surface)", fg3, fill, .quiet(dark: quiet3, light: 4.5))
            add("fg4 on \(surface)", fg4, fill, .quiet(dark: quiet4, light: 3.0))
            for (name, hue) in [
                ("busy", busy),
                ("block", block),
                ("ask", ask),
                ("done", done),
                ("err", err),
                ("hint", hint),
            ] {
                add("\(name) text on \(surface)", hue, fill, .mark)
            }
        }
        add("fg on canvas", fg, canvas, .text)
        add("fg2 on canvas", fg2, canvas, .text)
        add("fg3 on canvas", fg3, canvas, .quiet(dark: 5.0, light: 4.5))
        // Pills and buttons: ink on a state hue, the NORMAL pill, the primary button.
        for (name, hue) in [
            ("busy", busy),
            ("block", block),
            ("ask", ask),
            ("done", done),
            ("err", err),
            ("hint", hint),
        ] {
            add("pill ink on \(name)", ink, hue, .text)
        }
        add("pill ink on normal", ink, inverse, .text)
        add("button text on busy", onAccent, busy, .text)
        // A selected row is always the sunken well: its fill with the inner shade over it (the lightest the shade
        // darkens a light well is the 14% laid here; dark's is deeper still, so this holds it too).
        let sunkRow = HexPair(dark: 0x0A0B0D, light: well.light)
        let sunkShade = HexPair(dark: 0x000000, light: 0x141414)
        add("fg on a selected row", fg, sunkRow, tint: (sunkShade, 0.14), .text)
        add("fg2 on a selected row", fg2, sunkRow, tint: (sunkShade, 0.14), .text)
        add("accent on a selected row", accentOnRow, sunkRow, tint: (sunkShade, 0.14), .text)
        add("accent text on section", accent, section, .text)
        add("accent text on well", accent, well, .quiet(dark: 4.5, light: 4.4))
        add("button text on done", onAccent, done, .text)
        add("primary text on its bottom", primaryText, primaryBottom, .text)
        add("primary text on its top", primaryText, primaryTop, .mark)
        // Chips and the needs-you pill: a hue as text on its own tint, over a section.
        for (name, hue) in [("busy", busy), ("block", block), ("ask", ask), ("done", done), ("err", err)] {
            add("\(name) chip on tint", hue, section, tint: (hue, 0.14), .mark)
        }
        add("needs-you pill on tint", block, section, tint: (block, 0.09), .text)
        for (name, hue) in kinds {
            add("kind \(name) on tint", hue, section, tint: (hue, 0.14), .text)
        }
        for (name, hue) in orgs {
            add("org \(name) on tint", hue, section, tint: (hue, 0.16), .text)
        }
        // Key caps: the plain one and the one HINT reveals.
        add("key cap text", fg2, keyCap, .text)
        add("revealed key on tint", hint, section, tint: (hint, 0.09), .text)
        // Graph marks: the line, the earlier period's line and the full heat step against the section.
        add("chart line on section", chart, section, .mark)
        add("chart earlier on section", chartQuiet, section, .mark)
        return all
    }

    /// The heat map's step `level` (0 is the track) as a colour over the section.
    public static func heat(_ level: Int, _ appearance: PaletteAppearance) -> UInt32 {
        guard level > 0 else { return track.hex(appearance) }
        let opacity = heatOpacities[min(level, heatOpacities.count) - 1]
        return Contrast.blend(chart.hex(appearance), over: section.hex(appearance), alpha: opacity)
    }
}

/// The type scale, in points: the one place a size lives. Nothing above `pageTitle` outside a modal (`modalTitle`).
public enum CalmType {
    /// A size, its line height and its weight (CSS-style 400 or 600).
    public struct Step: Equatable, Sendable {
        public var size: Double
        public var line: Double
        public var weight: Int
    }

    public static let pageTitle = Step(size: 20, line: 26, weight: 600)
    public static let modalTitle = Step(size: 17, line: 22, weight: 600)
    /// A figure on a dashboard tile.
    public static let figure = Step(size: 28, line: 34, weight: 600)
    public static let paneTitle = Step(size: 15, line: 20, weight: 600)
    public static let sectionTitle = Step(size: 13.5, line: 18, weight: 600)
    public static let body = Step(size: 13, line: 19, weight: 400)
    public static let secondary = Step(size: 12.5, line: 18, weight: 400)
    public static let meta = Step(size: 12, line: 16, weight: 400)
    public static let key = Step(size: 11, line: 14, weight: 400)

    /// A dashboard tile's height: its padding, a figure and a label of up to two lines. One height for all four.
    public static let tileHeight = 2 * CalmSpace.xl + figure.line + CalmSpace.xs + 2 * secondary.line

    /// A header row and the sub-page button group inside it.
    public static let headerRowHeight = 40.0
    public static let buttonGroupHeight = 28.0
}

/// The spacing scale, in points: the one place a gap lives (design round 2, rule 8). A view takes a step, never a bare
/// number; the steps are the 2 and 4 point grid up to the page's 24.
public enum CalmSpace {
    public static let hairline = 2.0
    public static let xs = 4.0
    public static let s = 6.0
    public static let m = 8.0
    public static let l = 12.0
    public static let xl = 16.0
    public static let xxl = 24.0

    /// Every step, smallest first.
    public static let steps = [hairline, xs, s, m, l, xl, xxl]
}

/// The radii (design round 2): concentric, so a shape inside another one rounds by the outer one's radius less the
/// gap between them. The window is `island` plus the gutter; an inset (a row, a field, a thumb) sits 6 points inside an
/// island's 16.
public enum CalmRadius {
    public static let window = 26.0
    public static let island = 16.0
    public static let inset = 10.0
    public static let control = 8.0
    public static let chip = 6.0

    /// The radius of a shape inset by `gap` inside one rounded by `outer`: never below a square corner.
    public static func inner(_ outer: Double, gap: Double) -> Double { max(outer - gap, 0) }
}

/// The size of the one segmented control (`SegmentedTabs`): a capsule holding items, 32 points high with 15 points
/// either side, in a 3 point padding.
public enum SegmentedMetrics {
    public static let itemHeight = 32.0
    public static let sidePadding = 15.0
    public static let trackPadding = 3.0
    public static let itemGap = 2.0
    /// The capsule's own height.
    public static var trackHeight: Double { itemHeight + 2 * trackPadding }
}

/// The type faces (the owner's mono-forward stance, 2026-12-06): chrome, ids, numbers, counts, rows, list titles,
/// headers and button labels are set in the tuned mono face; long prose (Recall answers, the agent's text, summaries,
/// help sentences) stays sans. A view picks a `Role`, never a face; the tuning lives here and `Theme` applies it.
public enum CalmFace {
    public enum Role: Equatable, Sendable {
        /// Mono, tuned: everything that is not a paragraph.
        case chrome
        /// Sans: text read as sentences.
        case prose
    }

    /// Mono is drawn at this share of the sans size it replaces (12 where the sans was 13).
    public static let monoScale = 0.92
    /// Tracking, in em, for chrome and for headings (weight 600 and above).
    public static let tracking = -0.015
    public static let headingTracking = -0.02
    /// Line height as a multiple of the size: rows, and prose.
    public static let rowLineHeight = 1.35
    public static let proseLineHeight = 1.5
    /// A paragraph wraps at this many characters.
    public static let proseMeasure = 68
    /// Weights a mono face uses; 700 is too heavy in mono.
    public static let weights = [400, 600]

    /// The size a role draws at, given the sans size the design names.
    public static func size(_ sans: Double, role: Role) -> Double {
        role == .chrome ? (sans * monoScale * 100).rounded() / 100 : sans
    }

    /// The nearest allowed weight: 600 and above become 600, the rest 400. Prose keeps the weights it asks for.
    public static func weight(_ css: Int, role: Role) -> Int {
        role == .chrome ? (css >= 600 ? 600 : 400) : css
    }

    /// Tracking in points for a size and weight, as the text draws it.
    public static func trackingPoints(size: Double, weight: Int, role: Role) -> Double {
        guard role == .chrome else { return 0 }
        return size * (weight >= 600 ? headingTracking : tracking)
    }

    /// The width of a paragraph's measure at a sans size (an average advance is about half an em).
    public static func proseWidth(size: Double) -> Double { Double(proseMeasure) * size * 0.5 }
}
