import HeedCore
import SwiftUI

// The views system's five surfaces (`design/system`, "Surfaces"), one modifier each. Pick by what the thing is:
//
//   canvas       the page itself; all content sits on it and needs no modifier
//   island       chrome and panes: rails, detail panes, the status bar. Fades from a lighter top to the canvas
//   flatIsland   Sessions only: flat, tapering only over the last quarter
//   well         holds or shows data: figures, charts, board columns, form sections. Sunken
//   dockSurface  the actions island: a plum body docked at the foot of a pane, its own material. Buttons on it keep
//                the normal style (see `ActionsDock`)
//   raisedCard   an object you act on: a PR, a board card, a decision. Clearly lighter than what it sits in
//
// Never nest an island in an island or a well in a well, and never put content in a grey container: a view uses these
// instead of filling its own rounded rectangles (`SurfaceGuardTests` counts the ones that still do).

extension Theme {
    static let islandTop = Color(CalmPalette.islandTop)
    static let islandMid = Color(CalmPalette.islandMid)
    static let flatTop = Color(CalmPalette.flatTop)
    static let flatMid = Color(CalmPalette.flatMid)
    static let wellFill = Color(CalmPalette.well)
    static let cardTop = Color(CalmPalette.cardTop)
    static let cardBottom = Color(CalmPalette.cardBottom)
    /// The dock's top colour: also the tab's fill. Frosted light has no opaque body to match, so the tab takes the plum
    /// over the regular solid.
    static let dockTop = Color.frosted(
        dark: NSColor(hex: CalmPalette.dockTop.dark), light: NSColor(hex: CalmPalette.dockTop.light)
    ) { _ in
        NSColor(hex: Contrast.blend(
            FrostedLight.dockTop.hex, over: FrostedLight.spec(FrostedLight.dockMaterial).solid,
            alpha: FrostedLight.dockTop.alpha
        ))
    }

    static let dockBottom = Color(CalmPalette.dockBottom)
    /// The dock's inset top highlight, and the shadow it throws upward.
    static let dockLight = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.12) : NSColor(white: 1, alpha: 0.9)
    })
    static let dockShadow = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0, alpha: 0.45) : NSColor(white: 0.1, alpha: 0.14)
    })
    /// A dock button: the normal bordered secondary, so a hue on the body never tints it.
    static let dockButtonFill = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.04) : NSColor(white: 0, alpha: 0.04)
    })
    static let dockButtonEdge = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.14) : NSColor(white: 0, alpha: 0.16)
    })
    static let liftTop = Color(CalmPalette.liftTop)
    static let liftBottom = Color(CalmPalette.liftBottom)
    /// A text field's fill, and its edge: lighter than a raised control, the edge clear.
    static let fieldFill = Color(CalmPalette.field)
    static let fieldEdge = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.16) : NSColor(white: 0, alpha: 0.22)
    })
    /// A field's placeholder: the secondary colour, so an empty field still reads as one.
    static let fieldPlaceholder = fg2
    /// The one-pixel light along a lit surface's top edge.
    static let topLight = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.06) : NSColor(white: 1, alpha: 0.9)
    })
}

extension View {
    /// An island: a pane or chrome, one flat section fill on the canvas with a hairline edge.
    /// `floating` is a dialog or popover that floats over everything: it keeps the material it had in light.
    func island(
        radius: CGFloat = Theme.Radius.section, material: CalmMaterial = .regular, floating: Bool = false
    ) -> some View {
        modifier(IslandSurface(radius: radius, role: floating ? .floating : .content, material: material))
    }

    /// A flat island (Sessions' rail): the same flat fill as an island, kept as its own name for the rail.
    func flatIsland(radius: CGFloat = Theme.Radius.section, material: CalmMaterial = .regular) -> some View {
        modifier(IslandSurface(radius: radius, role: .content, material: material))
    }

    /// The actions island: a plum body with an inset highlight and a shadow thrown upward, radius 16. `tabbed` squares
    /// the top right corner, where the tab (`ActionsDock`) joins it. The caller's padding is its own.
    func dockSurface(tabbed: Bool = false) -> some View { modifier(DockSurface(tabbed: tabbed)) }

    /// A well: sunken, with an inner shade at the top, for data (figures, charts, columns, a form's rows). Its padding
    /// is the caller's.
    func well(radius: CGFloat = Theme.Radius.section) -> some View { modifier(WellSurface(radius: radius)) }

    /// A raised card: an object you act on, clearly lighter than what it sits in. `accent` rims it in a state colour
    /// (the next step's amber).
    func raisedCard(radius: CGFloat = 14, accent: Color? = nil) -> some View {
        modifier(RaisedCardSurface(radius: radius, accent: accent))
    }

    /// A text field's frame: the brighter fill with a clear edge, and a blue ring while it takes input.
    func fieldSurface(radius: CGFloat = 10, ring: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(shape.fill(Theme.fieldFill))
            .overlay(shape.strokeBorder(ring ?? Theme.fieldEdge, lineWidth: ring == nil ? 1 : 1.5))
    }
}

/// Set by a view that is itself one island: an `island()` below it draws nothing of its own (never an island in an
/// island), so a view written to be an island can sit inside one.
private struct InsideIslandKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var insideIsland: Bool {
        get { self[InsideIslandKey.self] }
        set { self[InsideIslandKey.self] = newValue }
    }
}

struct IslandSurface: ViewModifier {
    let radius: CGFloat
    let role: IslandRole
    @Environment(\.insideIsland) private var inside
    @Environment(\.zenFlat) private var zenFlat
    /// The glass this island is in Frosted light (`FrostedLight`); dark and the old light ignore it.
    var material: CalmMaterial = .regular
    @Environment(\.colorScheme) private var scheme
    @Environment(\.frostedTick) private var tick

    @ViewBuilder
    func body(content: Content) -> some View {
        if inside || zenFlat {
            content
        } else {
            let live = FrostedLive.state
            switch GlassPlan.fill(role: role, enabled: live.enabled, dark: scheme == .dark, mode: live.mode) {
            case .liquidGlass:
                // A rail: the system's glass in a concentric shape, over the clear window. Nothing under it is glass.
                let shape = islandGlassShape(radius: radius)
                let tint = GlassPlan.railTint(dark: scheme == .dark)
                let tintColor = tint.accent ? Theme.accent.opacity(tint.alpha) : Color(
                    hex: 0x8C9AC8,
                    opacity: tint.alpha
                )
                if ShotMode.simGlass {
                    content.environment(\.insideGlass, true).clipShape(shape).simGlass(in: shape, tint: tintColor)
                } else {
                    content
                        .environment(\.insideGlass, true)
                        .clipShape(shape)
                        .glassEffect(.regular.tint(tintColor), in: shape)
                }
            case .materialGlass:
                content.glassSurface(material: material, radius: radius, mode: .glass)
            case .frostedSolid:
                // Solid in light: the Reduce Transparency ladder, which is also what a content island is under glass.
                content.glassSurface(
                    material: material, radius: radius, mode: live.mode == .glass ? .reduceTransparency : live.mode
                )
            case .flat:
                legacy(content)
            }
        }
    }

    /// Dark: one flat section fill, a hairline edge, no gradient (design round 2: the ladder is canvas, section,
    /// raised).
    private func legacy(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content
            .background(Theme.section)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
            .shadow(color: Theme.sectionShadow, radius: 5, y: 1)
    }
}

/// A hairline of light along the top edge and the corners' first curve, gone a few points down.
private struct LitTop: View {
    let radius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(
                LinearGradient(colors: [Theme.topLight, .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1
            )
            .frame(height: radius * 2)
            .allowsHitTesting(false)
    }
}

private struct DockSurface: ViewModifier {
    let tabbed: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.frostedTick) private var tick

    @ViewBuilder
    func body(content: Content) -> some View {
        if FrostedLive.isActive(scheme) {
            frosted(content)
        } else {
            legacy(content)
        }
    }

    /// The plum glass: regular glass, a plum gradient over it, the plum hairline, the shadow thrown down. Reduce
    /// Transparency draws the plum solid; Increase Contrast a flat plum with one strong outline.
    private func frosted(_ content: Content) -> some View {
        let radius = ActionsDockLayout.radius
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: radius, bottomLeadingRadius: radius, bottomTrailingRadius: radius,
            topTrailingRadius: tabbed ? 0 : radius, style: .continuous
        )
        let mode = FrostedLive.state.mode
        let spec = FrostedLight.spec(FrostedLight.dockMaterial)
        let plum = LinearGradient(
            colors: mode == .glass
                ? [
                    Color(hex: FrostedLight.dockTop.hex, opacity: FrostedLight.dockTop.alpha),
                    Color(hex: FrostedLight.dockBottom.hex, opacity: FrostedLight.dockBottom.alpha),
                ]
                : [
                    Color(hex: mode == .increaseContrast ? FrostedLight.dockSolidIncreaseContrast : FrostedLight
                        .dockSolidTop),
                    Color(hex: mode == .increaseContrast ? FrostedLight.dockSolidIncreaseContrast : FrostedLight
                        .dockSolidBottom),
                ],
            startPoint: .top, endPoint: .bottom
        )
        let radii = (CGFloat(radius), tabbed ? 0 : CGFloat(radius), CGFloat(radius), CGFloat(radius))
        return content
            .clipShape(shape)
            .background {
                ZStack {
                    if mode == .glass {
                        GlassFill(spec: spec, mode: mode, shape: shape, radii: radii)
                    }
                    shape.fill(plum)
                }
            }
            .background {
                GlassShadows(
                    shadows: mode == .increaseContrast ? [] : [GlassShadow(y: 10, blur: 26, alpha: 0.16)],
                    shape: shape, ink: 0x462882
                )
            }
            .overlay {
                GlassEdges(
                    spec: spec, mode: mode, shape: shape, radius: radius, hairline: Color(hex: 0x462882),
                    hairlineAlpha: mode == .increaseContrast ? 0.75 : (mode == .glass ? 0.30 : 0.34)
                )
            }
    }

    private func legacy(_ content: Content) -> some View {
        let radius = ActionsDockLayout.radius
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: radius, bottomLeadingRadius: radius, bottomTrailingRadius: radius,
            topTrailingRadius: tabbed ? 0 : radius, style: .continuous
        )
        return content
            .background(shape.fill(LinearGradient(
                colors: [Theme.dockTop, Theme.dockBottom], startPoint: .top, endPoint: .bottom
            )))
            .clipShape(shape)
            .overlay(alignment: .top) {
                shape.strokeBorder(
                    LinearGradient(colors: [Theme.dockLight, .clear], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
                .frame(height: radius * 2)
                .allowsHitTesting(false)
            }
            .shadow(color: Theme.dockShadow, radius: 14, y: -8)
    }
}

private struct WellSurface: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background { Sunken(radius: radius) }
            .clipShape(shape)
    }
}

private struct RaisedCardSurface: ViewModifier {
    let radius: CGFloat
    let accent: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(shape.fill(LinearGradient(
                colors: [Theme.cardTop, Theme.cardBottom], startPoint: .top, endPoint: .bottom
            )))
            .overlay(shape.strokeBorder(accent.map { $0.opacity(0.5) } ?? Theme.hairline2, lineWidth: 1))
            .overlay(alignment: .top) { LitTop(radius: radius) }
            .shadow(color: Theme.shadow(0.5), radius: 3, y: 2)
    }
}
