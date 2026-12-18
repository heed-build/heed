import SwiftUI

// Simulated Liquid Glass, for the landing screenshots only (`HEED_SHOTS_GLASS=1`).
//
// The real thing is drawn by the window server at composite time (`glassEffect`, the behind-window material), so no
// capture that stays inside this process can contain it, and capturing the screen needs a permission this tooling never
// asks for. These shots are therefore a SIMULATION, labelled as such wherever they are used: the app draws itself with
// the
// same layout, the same tints and the same edges, and this file stands in for the two things only the window server
// draws, the blur of what is behind a surface and the glass's specular rim, over a generated stand-in desktop.
// Never active outside the shot runner.

/// The stand-in desktop of a simulated-glass shot, as the views under it see it: its look and where the window sits on
/// it.
struct SimDesktop: Equatable {
    var dark: Bool
    /// The whole desktop, in points.
    var size: CGSize
    /// Where the window's top left sits on the desktop.
    var origin: CGPoint
}

private struct SimDesktopKey: EnvironmentKey { static let defaultValue: SimDesktop? = nil }

extension EnvironmentValues {
    var simDesktop: SimDesktop? {
        get { self[SimDesktopKey.self] }
        set { self[SimDesktopKey.self] = newValue }
    }
}

/// Soft colour fields over a gradient, generated here: no photograph, nobody's artwork. Light and dark.
struct StandInDesktop: View {
    let dark: Bool

    private struct Field: Identifiable {
        let id: Int
        let hex: UInt32
        let x: CGFloat, y: CGFloat, size: CGFloat, alpha: Double
    }

    private var fields: [Field] {
        dark
            ? [
                Field(id: 0, hex: 0x4A38B8, x: 0.10, y: 0.12, size: 0.80, alpha: 0.95),
                Field(id: 1, hex: 0x0E8F9A, x: 0.88, y: 0.18, size: 0.70, alpha: 0.85),
                Field(id: 2, hex: 0xC23C8A, x: 0.78, y: 0.92, size: 0.75, alpha: 0.85),
                Field(id: 3, hex: 0x2B62D8, x: 0.18, y: 0.95, size: 0.65, alpha: 0.85),
                Field(id: 4, hex: 0xE8843F, x: 0.52, y: 0.58, size: 0.30, alpha: 0.55),
            ]
            : [
                Field(id: 0, hex: 0xF7C9D4, x: 0.08, y: 0.15, size: 0.75, alpha: 0.95),
                Field(id: 1, hex: 0x8FBCFF, x: 0.90, y: 0.10, size: 0.75, alpha: 0.95),
                Field(id: 2, hex: 0xC4A0FF, x: 0.82, y: 0.95, size: 0.80, alpha: 0.90),
                Field(id: 3, hex: 0xFBE3B0, x: 0.12, y: 0.95, size: 0.65, alpha: 0.90),
                Field(id: 4, hex: 0x86E3CF, x: 0.52, y: 0.52, size: 0.35, alpha: 0.65),
            ]
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, height = proxy.size.height
            ZStack {
                LinearGradient(
                    colors: dark
                        ? [Color(hex: 0x16133A), Color(hex: 0x0A2C3C)]
                        : [Color(hex: 0xF6EAF4), Color(hex: 0xDCEAFB)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                ForEach(fields) { field in
                    Circle().fill(Color(hex: field.hex).opacity(field.alpha))
                        .frame(width: width * field.size, height: width * field.size)
                        .position(x: width * field.x, y: height * field.y)
                        .blur(radius: width * 0.06)
                }
            }
            .frame(width: width, height: height)
            .clipped()
        }
    }
}

/// The stand-in desktop as seen through this view's frame, blurred: what a behind-window material shows.
struct SimBackdrop: View {
    var blur: CGFloat = 22
    @Environment(\.simDesktop) private var desktop

    var body: some View {
        if let desktop {
            GeometryReader { proxy in
                let frame = proxy.frame(in: .global)
                StandInDesktop(dark: desktop.dark)
                    .frame(width: desktop.size.width, height: desktop.size.height)
                    .saturation(1.1)
                    .blur(radius: blur)
                    .offset(x: desktop.origin.x - frame.minX, y: desktop.origin.y - frame.minY)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                    .clipped()
            }
            .allowsHitTesting(false)
        }
    }
}

extension ShotMode {
    /// Glass shots draw the simulation (`HEED_SHOTS_GLASS=1`).
    static var simGlass: Bool { active && ProcessInfo.processInfo.environment["HEED_SHOTS_GLASS"] == "1" }
}

extension View {
    /// `glassEffect` for a simulated-glass shot: the blurred desktop, a light milk over it, the tint, and the specular
    /// rim (bright at the top left, fading, a little light again at the bottom right) with a soft shadow outside.
    func simGlass(in shape: some Shape, tint: Color? = nil) -> some View {
        modifier(SimGlassModifier(shape: shape, tint: tint))
    }
}

private struct SimGlassModifier<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        content
            .background {
                ZStack {
                    shape.fill(Color.black.opacity(0.001)).shadow(
                        color: .black.opacity(dark ? 0.35 : 0.14),
                        radius: 14,
                        y: 5
                    )
                    SimBackdrop(blur: 26).clipShape(shape)
                    shape.fill(dark ? Color(hex: 0x0B0D16).opacity(0.46) : Color.white.opacity(0.30))
                    if let tint { shape.fill(tint) }
                    shape.fill(LinearGradient(
                        colors: [Color.white.opacity(dark ? 0.07 : 0.22), .clear],
                        startPoint: .top, endPoint: .center
                    ))
                }
            }
            .overlay {
                shape.stroke(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(dark ? 0.55 : 0.95), location: 0),
                            .init(color: .white.opacity(dark ? 0.10 : 0.30), location: 0.35),
                            .init(color: .white.opacity(dark ? 0.08 : 0.22), location: 0.7),
                            .init(color: .white.opacity(dark ? 0.30 : 0.70), location: 1),
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
            }
    }
}
