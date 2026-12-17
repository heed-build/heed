import Foundation

// Where real Liquid Glass is drawn (design round 3, `r3-glass-*`; the owner's picks of 2026-12-16), as pure logic so
// the
// fallbacks are tested without a window. The app layer (`Theme/LiquidGlass.swift`) reads these and draws.
//
// The rules the plan encodes:
//   - Glass is chrome only: a rail island, the title bar's capsules, a selection thumb, the Recall composer. Never a
//     row, never a content island, never inside other glass.
//   - A content island stays solid, in both appearances.
//   - Reduce Transparency and Increase Contrast (the `FrostedMode`s that are not `.glass`) fall back to the solid
//     ladder: what an island drew before glass, so the headless shots (which force Reduce Transparency, an offscreen
//     render has no desktop to sample) show exactly that.
//   - The `Frosted tint over the desktop` setting governs both appearances: the window shows the desktop through its
//     canvas in light and in dark.

/// What a surface is in the layout, which decides whether it may be glass.
public enum IslandRole: String, CaseIterable, Sendable {
    /// A navigation rail (Sessions, Browse, Goals, Recall): real glass floating over the canvas.
    case rail
    /// Where the work is read and done: always solid.
    case content
    /// A dialog or popover that floats over everything: the material it has always had in light, solid elsewhere.
    case floating
}

/// How an island is filled.
public enum IslandFill: String, CaseIterable, Sendable {
    /// `glassEffect`: the system's Liquid Glass.
    case liquidGlass
    /// The behind-window material with the tint over it (the light Frosted glass of before).
    case materialGlass
    /// The light solids: the Reduce Transparency ladder, with its shadows and edges.
    case frostedSolid
    /// The flat fill of dark: one section fill, a hairline edge.
    case flat
}

public enum GlassPlan {
    /// Whether the system's glass is drawn at all: Frosted is on and no display option asks for solids. Both
    /// appearances.
    public static func liquidGlassAvailable(enabled: Bool, mode: FrostedMode) -> Bool {
        enabled && mode == .glass
    }

    /// Whether the window is clear, so the desktop shows through the canvas (and the rails have something to refract).
    public static func windowShowsDesktop(enabled: Bool, mode: FrostedMode) -> Bool {
        liquidGlassAvailable(enabled: enabled, mode: mode)
    }

    /// How an island of `role` is filled.
    public static func fill(role: IslandRole, enabled: Bool, dark: Bool, mode: FrostedMode) -> IslandFill {
        switch role {
        case .rail:
            if liquidGlassAvailable(enabled: enabled, mode: mode) { return .liquidGlass }
            return solid(enabled: enabled, dark: dark)
        case .content:
            return solid(enabled: enabled, dark: dark)
        case .floating:
            guard enabled, !dark else { return .flat }
            return mode == .glass ? .materialGlass : .frostedSolid
        }
    }

    private static func solid(enabled: Bool, dark: Bool) -> IslandFill {
        enabled && !dark ? .frostedSolid : .flat
    }

    /// Whether a piece of chrome (a title capsule, a selection thumb, the composer) is glass or its solid face.
    public static func chromeIsGlass(enabled: Bool, mode: FrostedMode, insideGlass: Bool) -> Bool {
        !insideGlass && liquidGlassAvailable(enabled: enabled, mode: mode)
    }

    /// Whether a selection or the composer morphs: needs glass, and Reduce Motion crossfades instead.
    public static func morphs(glass: Bool, reduceMotion: Bool) -> Bool { glass && !reduceMotion }

    /// How pronounced the glass is, 0 (the old, nearly opaque wash) to 1 (the desktop shows through most): the one
    /// knob.
    /// It sets how strong the window's wash is, how visible the rails' tint is and the canvas's tonal gradient.
    public static let strength = 0.7

    /// The window's wash over the behind-window material, so it reads as one over a plain desktop: the cool light wash
    /// in light, a deep ink in dark. The stronger the glass, the lighter the wash, so more of the desktop is blurred
    /// through.
    public static func windowWash(dark: Bool, strength: Double = GlassPlan.strength) -> (hex: UInt32, alpha: Double) {
        let s = min(max(strength, 0), 1)
        return dark ? (0x0B0D16, 0.56 - 0.30 * s) : (FrostedLight.windowWash.hex, 0.34 - 0.22 * s)
    }

    /// A vertical tonal gradient over the wash (lighter at the top, deeper at the bottom), so the canvas has depth
    /// even over a flat desktop. `top` and `bottom` are ink hex with an alpha each.
    public static func canvasGradient(dark: Bool, strength: Double = GlassPlan.strength) -> CanvasGradient {
        let s = min(max(strength, 0), 1)
        if dark {
            return CanvasGradient(topHex: 0x7C88B8, topAlpha: 0.10 * s, bottomHex: 0x000000, bottomAlpha: 0.22 * s)
        }
        return CanvasGradient(topHex: 0xFFFFFF, topAlpha: 0.30 * s, bottomHex: 0x5B6A8C, bottomAlpha: 0.14 * s)
    }

    public struct CanvasGradient: Equatable, Sendable {
        public var topHex: UInt32
        public var topAlpha: Double
        public var bottomHex: UInt32
        public var bottomAlpha: Double
    }

    /// The tint a rail's glass takes (the accent in light, a cool neutral in dark): a light one, so the rail reads as
    /// glass and not as a pale panel.
    public static func railTint(dark: Bool, strength: Double = GlassPlan.strength) -> (accent: Bool, alpha: Double) {
        let s = min(max(strength, 0), 1)
        return dark ? (false, 0.06 + 0.10 * s) : (true, 0.04 + 0.08 * s)
    }

    /// The selection thumb's tint: low, so the label above it keeps its contrast on both themes.
    public static let thumbTintAlpha = 0.05

    /// Small text on glass must be this strong: measured (`r3-glass-a11y`) light `fg3` on glass fails 4.5:1, `fg2`
    /// holds. Returns the lowest ink step a label may use on glass.
    public enum Ink: Int, Comparable, Sendable {
        case fg = 1, fg2, fg3, fg4
        public static func < (lhs: Ink, rhs: Ink) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public static let faintestInkOnGlass = Ink.fg2

    /// `ink` as it is drawn on glass: a fainter step is raised to the floor.
    public static func inkOnGlass(_ ink: Ink) -> Ink { ink > faintestInkOnGlass ? faintestInkOnGlass : ink }
}
