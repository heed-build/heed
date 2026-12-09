import AppKit
import HeedCore
import os
import SwiftUI

// The Frosted light theme, app side (prototype; the numbers and the contrast proofs live in `HeedCore/Chrome/
// FrostedLight.swift`). Light appearance only: a dark appearance never reaches anything here, so dark draws exactly
// what it drew before.
//
// `[ui] light_style` (frosted | classic) and `[ui] frosted_tint` (auto | light | dark) choose the theme and its tint.
// Two env vars override them for a run, as `HEED_APPEARANCE` does (debug switches, never saved):
//   HEED_FROSTED=0|1       classic or frosted
//   HEED_FROSTED_DARK=0|1  the light tint or the higher one, as if the desktop behind the window were dark
//
// Three things draw it. `FrostedLive` is the one place the run-time facts live (is it on, which look the display
// options ask for, the system accent), readable from any thread because dynamic colours resolve wherever SwiftUI
// renders. `FrostedState` keeps it current: it reads the display options and the accent, listens for either to change,
// and keeps the window's opacity in step. `GlassFill` and `GlassEdges` are what a surface draws: a behind-window
// `NSVisualEffectView`, the heed tint over it, the inner edge, the top highlight, the hairline and the shadow stack; or
// the solid fallbacks when Reduce Transparency or Increase Contrast is on.

enum FrostedLive {
    struct State: Sendable {
        var enabled: Bool
        var mode: FrostedMode
        /// The system accent as sRGB hex.
        var accent: UInt32
        /// Use the higher tint (a dark or saturated desktop behind the window).
        var darkDesktop: Bool
    }

    /// What the environment overrides, if it does: `nil` leaves the setting in charge.
    static let envEnabled: Bool? = ProcessInfo.processInfo.environment["HEED_FROSTED"]
        .map { !["0", "off", "false", "no"].contains($0) }
    static let envDarkDesktop: Bool? = ProcessInfo.processInfo.environment["HEED_FROSTED_DARK"].map { $0 == "1" }

    private static let lock = OSAllocatedUnfairLock(initialState: State(
        enabled: envEnabled ?? (UserDefaults.standard.string(forKey: "lightStyle") != LightStyle.classic.rawValue),
        mode: .glass,
        accent: FrostedLight.fallbackAccent,
        darkDesktop: envDarkDesktop ??
            (UserDefaults.standard.string(forKey: "frostedTint") == FrostedTint.dark.rawValue)
    ))

    static var state: State { lock.withLock { $0 } }

    @discardableResult
    static func update(_ change: (inout State) -> Void) -> Bool {
        lock.withLockUnchecked { state in
            let before = state
            change(&state)
            return before.mode != state.mode || before.accent != state.accent
        }
    }

    /// Whether a surface drawn in `scheme` is Frosted: light, and switched on.
    static func isActive(_ scheme: ColorScheme) -> Bool {
        FrostedLight.isActive(enabled: state.enabled, dark: scheme == .dark)
    }
}

/// Keeps `FrostedLive` current and tells the views when it changed.
@MainActor
@Observable
final class FrostedState {
    static let shared = FrostedState()

    /// Counts changes, so a surface that reads it draws again when the look or the accent changes.
    private(set) var tick = 0
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var appearance: NSKeyValueObservation?
    /// The screenshot renderer has no desktop for a material to sample: it draws the Reduce Transparency fallback.
    @ObservationIgnored private var forced: FrostedMode?

    /// At launch: read the display options and the accent, then follow them.
    func start() {
        refresh()
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { FrostedState.shared.refresh() } })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSColor.systemColorsDidChangeNotification, object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { FrostedState.shared.refresh() } })
        appearance = NSApp.observe(\.effectiveAppearance) { _, _ in
            MainActor.assumeIsolated { FrostedState.shared.syncWindows() }
        }
    }

    /// The settings: the light style and the tint. The last choice is kept so the next launch draws in it before
    /// config.toml has been read, as `[ui] appearance` is.
    func apply(style: LightStyle, tint: FrostedTint, remember: Bool = true) {
        if remember {
            UserDefaults.standard.set(style.rawValue, forKey: "lightStyle")
            UserDefaults.standard.set(tint.rawValue, forKey: "frostedTint")
        }
        // Auto cannot see the desktop behind the window, so it takes the light tint.
        let enabled = FrostedLive.envEnabled ?? (style == .frosted)
        let darkDesktop = FrostedLive.envDarkDesktop ?? (tint == .dark)
        FrostedLive.update { $0.enabled = enabled; $0.darkDesktop = darkDesktop }
        tick += 1
        syncWindows()
    }

    /// The screenshot runner's: light shots are drawn with the Reduce Transparency solids.
    func force(_ mode: FrostedMode) {
        forced = mode
        refresh()
    }

    func refresh() {
        let workspace = NSWorkspace.shared
        let mode = forced ?? FrostedLight.mode(AccessibilityDisplay(
            reduceTransparency: workspace.accessibilityDisplayShouldReduceTransparency,
            increaseContrast: workspace.accessibilityDisplayShouldIncreaseContrast
        ))
        let accent = Self.systemAccent()
        if FrostedLive.update({ $0.mode = mode; $0.accent = accent }) { tick += 1 }
        syncWindows()
    }

    /// `NSColor.controlAccentColor` as sRGB hex; heed's blue when the system gives none to read.
    private static func systemAccent() -> UInt32 {
        guard let color = NSColor.controlAccentColor.usingColorSpace(.sRGB) else { return FrostedLight.fallbackAccent }
        func byte(_ value: CGFloat) -> UInt32 { UInt32((max(0, min(1, value)) * 255).rounded()) }
        return byte(color.redComponent) << 16 | byte(color.greenComponent) << 8 | byte(color.blueComponent)
    }

    /// The main window shows the desktop through its glass only when Frosted draws glass in a light appearance;
    /// otherwise it is the opaque window it always was.
    func syncWindows() {
        for window in NSApp.windows where window.identifier == AppModel.mainWindowID {
            let dark = window.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let state = FrostedLive.state
            let clear = FrostedLight.isActive(enabled: state.enabled, dark: dark) && state.mode == .glass
            window.isOpaque = !clear
            window.backgroundColor = clear ? .clear : NSColor(Theme.bg)
        }
    }
}

private struct FrostedTickKey: EnvironmentKey { static let defaultValue = 0 }

extension EnvironmentValues {
    /// Changes when the display options or the accent do: read by a surface so it draws again.
    var frostedTick: Int {
        get { self[FrostedTickKey.self] }
        set { self[FrostedTickKey.self] = newValue }
    }
}

// MARK: Colours

extension Color {
    /// A colour that is `pair.dark` in dark (exactly), and in light the Frosted value while Frosted is on, else
    /// `pair.light`. `frosted` picks the value from the ramp of the look in force.
    static func frosted(_ pair: HexPair, ink pick: @escaping @Sendable (FrostedRamp) -> FrostedInk) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            guard appearance.bestMatch(from: [.darkAqua, .aqua]) != .darkAqua else { return NSColor(hex: pair.dark) }
            let live = FrostedLive.state
            guard live.enabled else { return NSColor(hex: pair.light) }
            let ink = pick(FrostedLight.ramp(live.mode))
            return NSColor(hex: ink.hex).withAlphaComponent(ink.alpha)
        })
    }

    static func frosted(_ pair: HexPair, hue pick: @escaping @Sendable (FrostedRamp) -> UInt32) -> Color {
        frosted(pair) { FrostedInk(hex: pick($0), alpha: 1) }
    }

    /// A colour with a Frosted light value that depends on the look and the accent: dark and the old light as given.
    static func frosted(
        dark: NSColor, light: NSColor, frosted value: @escaping @Sendable (FrostedLive.State) -> NSColor
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            guard appearance.bestMatch(from: [.darkAqua, .aqua]) != .darkAqua else { return dark }
            let live = FrostedLive.state
            return live.enabled ? value(live) : light
        })
    }
}

private extension NSColor {
    static func accent(_ live: FrostedLive.State, alpha: Double) -> NSColor {
        NSColor(hex: live.accent).withAlphaComponent(alpha)
    }

    /// A selected row's fill for the accent in force.
    static func selection(_ live: FrostedLive.State) -> NSColor {
        let fill = FrostedLight.selectionFill(accent: live.accent, mode: live.mode)
        return NSColor(hex: fill.hex).withAlphaComponent(fill.alpha)
    }
}

extension Theme {
    /// A selected row's fill: dark and the old light as they were; Frosted light is the accent at 15% (20% under
    /// Increase Contrast).
    static let selFillTop = Color.frosted(
        dark: NSColor(hex: CalmPalette.liftTop.dark), light: NSColor(hex: CalmPalette.liftTop.light)
    ) { NSColor.selection($0) }
    static let selFillBottom = Color.frosted(
        dark: NSColor(hex: CalmPalette.liftBottom.dark), light: NSColor(hex: CalmPalette.liftBottom.light)
    ) { NSColor.selection($0) }
    /// The 1 pt ring round a selection: nothing in dark and the old light; the accent at 48% in Frosted (full, 2 pt,
    /// under Increase Contrast).
    static let selRing = Color.frosted(dark: .clear, light: .clear) {
        NSColor.accent($0, alpha: $0.mode == .increaseContrast ? 1 : FrostedLight.selectionRingAlpha)
    }

    static var selRingWidth: CGFloat {
        FrostedLive.state.enabled && FrostedLive.state.mode == .increaseContrast
            ? CGFloat(FrostedLight.selectionRingWidthIncreaseContrast) : 1
    }
}

// MARK: Glass

private extension CalmMaterial {
    /// The system material under the tint: thin takes the sidebar's, regular the window background's, thick the menu's.
    var nsMaterial: NSVisualEffectView.Material {
        switch self {
        case .thin: .sidebar
        case .regular: .underWindowBackground
        case .thick: .menu
        }
    }
}

/// A behind-window `NSVisualEffectView`: it samples the desktop behind the window, which only a window that is not
/// opaque shows. Its corners are a mask, so the blur is round where the island is.
struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    /// Corner radii: top leading, top trailing, bottom leading, bottom trailing. All zero draws a plain rectangle.
    var radii: (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)

    final class View: NSVisualEffectView {
        /// A material swallows no click: the SwiftUI view above it answers.
        override func hitTest(_: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context _: Context) -> View {
        let view = View()
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ view: View, context _: Context) {
        view.material = material
        view.maskImage = Self.mask(radii)
    }

    /// A stretchable rounded rectangle: the corners are fixed, the middle stretches.
    static func mask(_ radii: (CGFloat, CGFloat, CGFloat, CGFloat)) -> NSImage? {
        let corner = max(radii.0, radii.1, radii.2, radii.3)
        guard corner > 0 else { return nil }
        let side = corner * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let (tl, tr, bl, br) = radii
            let path = NSBezierPath()
            // AppKit's y grows upward here: the top edge is maxY.
            path.move(to: NSPoint(x: rect.minX + bl, y: rect.minY))
            path.line(to: NSPoint(x: rect.maxX - br, y: rect.minY))
            path.appendArc(
                withCenter: NSPoint(x: rect.maxX - br, y: rect.minY + br), radius: br, startAngle: 270, endAngle: 360
            )
            path.line(to: NSPoint(x: rect.maxX, y: rect.maxY - tr))
            path.appendArc(
                withCenter: NSPoint(x: rect.maxX - tr, y: rect.maxY - tr), radius: tr, startAngle: 0, endAngle: 90
            )
            path.line(to: NSPoint(x: rect.minX + tl, y: rect.maxY))
            path.appendArc(
                withCenter: NSPoint(x: rect.minX + tl, y: rect.maxY - tl), radius: tl, startAngle: 90, endAngle: 180
            )
            path.line(to: NSPoint(x: rect.minX, y: rect.minY + bl))
            path.appendArc(
                withCenter: NSPoint(x: rect.minX + bl, y: rect.minY + bl), radius: bl, startAngle: 180, endAngle: 270
            )
            path.close()
            NSColor.black.setFill()
            path.fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: corner, left: corner, bottom: corner, right: corner)
        image.resizingMode = .stretch
        return image
    }
}

/// What a Frosted surface is filled with, under its content: the material and the tint in glass, the solid when a
/// display option asks for one. `tint` is laid over the fill for the dock's plum.
struct GlassFill<S: InsettableShape>: View {
    let spec: GlassSpec
    let mode: FrostedMode
    let shape: S
    var radii: (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)

    var body: some View {
        if mode == .glass {
            ZStack {
                VisualEffect(material: spec.material.nsMaterial, radii: radii)
                shape.fill(Color.white.opacity(spec.fillAlpha(.glass, darkBackdrop: FrostedLive.state.darkDesktop)))
            }
            .allowsHitTesting(false)
        } else {
            shape.fill(Color(hex: spec.solidFill(mode)))
        }
    }
}

/// The edge stack over a Frosted surface: the white inner edge, the top highlight, the hairline. Under Increase
/// Contrast one strong outline instead.
struct GlassEdges<S: InsettableShape>: View {
    let spec: GlassSpec
    let mode: FrostedMode
    let shape: S
    var radius: CGFloat
    /// The outline's ink: the cool one for glass, the dock's plum for the dock.
    var hairline: Color = .init(hex: FrostedLight.hairlineInk)
    var hairlineAlpha: Double?
    @Environment(\.displayScale) private var scale

    var body: some View {
        ZStack {
            switch mode {
            case .increaseContrast:
                shape.strokeBorder(
                    hairline.opacity(spec.outerLineAlphaIncreaseContrast),
                    lineWidth: spec.outerLineWidthIncreaseContrast
                )
            case .glass, .reduceTransparency:
                // The 1 pt inner edge, brighter along the top, and the cool hairline (a device pixel at any scale).
                if mode == .glass { shape.strokeBorder(Color.white.opacity(spec.innerEdgeAlpha), lineWidth: 1) }
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(spec.topHighlightAlpha), .clear], startPoint: .top,
                        endPoint: .bottom
                    ), lineWidth: 1
                )
                .frame(height: radius * 2).frame(maxHeight: .infinity, alignment: .top)
                shape.strokeBorder(
                    hairline
                        .opacity(hairlineAlpha ??
                            (mode == .glass ? spec.outerHairlineAlpha : spec.outerHairlineAlphaSolid)),
                    lineWidth: 1 / scale
                )
            }
        }
        .allowsHitTesting(false)
    }
}

/// The shadow stack, under the surface. A material hides what is under it, so the shadow shows only outside the shape.
struct GlassShadows<S: Shape>: View {
    let shadows: [GlassShadow]
    let shape: S
    var ink: UInt32 = FrostedLight.shadowInk
    var scale: Double = 1

    var body: some View {
        ZStack {
            ForEach(shadows.indices, id: \.self) { index in
                let shadow = shadows[index]
                shape.fill(Color(hex: ink))
                    .shadow(color: Color(hex: ink).opacity(shadow.alpha * scale), radius: shadow.blur / 2, y: shadow.y)
            }
        }
        .allowsHitTesting(false)
    }
}

extension View {
    /// `content` as a Frosted surface of `material`, in `shape`: the content clipped to it, the glass or the solid
    /// under it, the edges over it and the shadows outside it.
    func glassSurface(material: CalmMaterial, radius: CGFloat, mode: FrostedMode) -> some View {
        let spec = FrostedLight.spec(material)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return clipShape(shape)
            .background { GlassFill(spec: spec, mode: mode, shape: shape, radii: (radius, radius, radius, radius)) }
            .background {
                GlassShadows(
                    shadows: mode == .glass ? spec.shadows : (mode == .reduceTransparency ? spec.shadowsSolid : []),
                    shape: shape
                )
            }
            .overlay { GlassEdges(spec: spec, mode: mode, shape: shape, radius: radius) }
    }
}

/// What the window draws under its islands: the canvas, as it always was, in dark and in the old light; in Frosted
/// light the system's own behind-window material with a faint cool wash, or the solid canvas of the fallbacks.
struct WindowBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.frostedTick) private var tick

    var body: some View {
        if FrostedLive.isActive(scheme) {
            let mode = FrostedLive.state.mode
            if mode == .glass {
                ZStack {
                    VisualEffect(material: .underWindowBackground)
                    Color(hex: FrostedLight.windowWash.hex).opacity(FrostedLight.windowWash.alpha)
                }
            } else {
                Color(hex: FrostedLight.canvas(mode))
            }
        } else {
            Theme.canvas
        }
    }
}
