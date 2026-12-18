import HeedCore
import SwiftUI

// Real Liquid Glass (design round 3, `r3-glass-*`), on chrome only. `GlassPlan` (HeedCore, tested) decides where it may
// be drawn; this file draws it.
//
//   - a rail island is `glassEffect` over the clear window (`railIsland`), in light and in dark
//   - the title bar's capsules and a selection thumb are glass (`chromeGlass`), morphing through one
//     `GlassEffectContainer` (`GlassGroup`) and `glassEffectID`
//   - a scrolling island's header is a `safeAreaBar` with the system's soft scroll-edge effect (`headerStrip`)
//
// Never glass: a row, a content island, anything inside other glass (`insideGlass`). Reduce Transparency and Increase
// Contrast (`FrostedMode` other than `.glass`) draw the solid ladder instead, and so do the headless shots, which force
// Reduce Transparency: an offscreen render has no desktop for glass to sample.

private struct InsideGlassKey: EnvironmentKey { static let defaultValue = false }
private struct InsideGlassContainerKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Set under a glass surface: chrome below it never draws glass of its own (no glass on glass).
    var insideGlass: Bool {
        get { self[InsideGlassKey.self] }
        set { self[InsideGlassKey.self] = newValue }
    }

    /// Set under a `GlassGroup`: the glass below it already shares its container.
    var insideGlassContainer: Bool {
        get { self[InsideGlassContainerKey.self] }
        set { self[InsideGlassContainerKey.self] = newValue }
    }
}

extension FrostedLive {
    /// Whether real glass is drawn now: Frosted is on and no display option asks for solids.
    static var liquidGlass: Bool {
        GlassPlan.liquidGlassAvailable(enabled: state.enabled, mode: state.mode)
    }
}

/// One `GlassEffectContainer` for the glass under it, so neighbouring glass blends and morphs and the system renders it
/// together. A plain pass-through when glass is off or an outer group already holds it.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat?
    @ViewBuilder var content: Content
    @Environment(\.insideGlassContainer) private var inside
    @Environment(\.frostedTick) private var tick

    var body: some View {
        if FrostedLive.liquidGlass, !inside {
            GlassEffectContainer(spacing: spacing) { content.environment(\.insideGlassContainer, true) }
        } else {
            content
        }
    }
}

extension View {
    /// A rail: real glass floating over the clear window in Frosted, the island of before when a display option asks
    /// for
    /// solids. Only a rail calls this; everything below it is `insideGlass`.
    func railIsland(radius: CGFloat = Theme.Radius.section, material: CalmMaterial = .thin) -> some View {
        modifier(IslandSurface(radius: radius, role: .rail, material: material))
    }

    /// A control of the chrome as glass in `shape` while glass is on and nothing glass is above it; `solid` is its face
    /// otherwise. `id` and `namespace` let it morph into another glass of the same id in the same container.
    func chromeGlass(
        in shape: some Shape, id: String? = nil, namespace: Namespace.ID? = nil, @ViewBuilder solid: () -> some View
    ) -> some View {
        modifier(ChromeGlass(shape: shape, id: id, namespace: namespace, solid: solid()))
    }

    /// The Recall composer's frame: glass that morphs between the centre and the dock (`glassSpace` set), or the field
    /// surface.
    @ViewBuilder func composerSurface(radius: CGFloat, ring: Color?, glassSpace: Namespace.ID?) -> some View {
        if let glassSpace {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            glassOrSim(in: shape) { $0.glassEffect(.regular, in: shape).glassEffectID("composer", in: glassSpace) }
                .overlay { if let ring { shape.strokeBorder(ring, lineWidth: 1.5) } }
        } else {
            fieldSurface(radius: radius, ring: ring)
        }
    }

    /// `header` pinned at the top of this, which scrolls under it with the system's soft scroll-edge fade. The shots
    /// are
    /// not scrolled (and draw no system effect), so they keep the header above a hairline.
    @ViewBuilder func headerStrip(
        shown: Bool = true,
        hairline: Bool = true,
        @ViewBuilder header: () -> some View
    ) -> some View {
        if !shown {
            self
        } else if ShotMode.active {
            VStack(spacing: 0) {
                header()
                if hairline { Theme.hairline.frame(height: 1) }
                self
            }
        } else {
            safeAreaBar(edge: .top, spacing: 0) { header() }
                .scrollEdgeEffectStyle(.soft, for: .top)
        }
    }
}

private extension View {
    /// `real` in the app; the simulation in a simulated-glass shot.
    @ViewBuilder func glassOrSim(in shape: some Shape, real: (Self) -> some View) -> some View {
        if ShotMode.simGlass { simGlass(in: shape) } else { real(self) }
    }
}

/// The concentric shape of a glass island: the corners follow the container's, never smaller than `radius`.
func islandGlassShape(radius: CGFloat) -> ConcentricRectangle {
    ConcentricRectangle(corners: .concentric(minimum: .fixed(radius)), isUniform: true)
}

private struct ChromeGlass<S: Shape, Solid: View>: ViewModifier {
    let shape: S
    let id: String?
    let namespace: Namespace.ID?
    let solid: Solid
    @Environment(\.insideGlass) private var insideGlass
    @Environment(\.frostedTick) private var tick

    @ViewBuilder
    func body(content: Content) -> some View {
        if GlassPlan.chromeIsGlass(
            enabled: FrostedLive.state.enabled,
            mode: FrostedLive.state.mode,
            insideGlass: insideGlass
        ) {
            if ShotMode.simGlass {
                content.simGlass(in: shape)
            } else if let id, let namespace {
                content.glassEffect(.regular, in: shape).glassEffectID(id, in: namespace)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            content.background { solid }
        }
    }
}
