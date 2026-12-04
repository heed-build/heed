import SwiftUI

// The one affordance for anything that is clicked. A control that is not a `Button` in the button set (`.calm`,
// `HoverButtonStyle`, `DialogButtonStyle`) wears `heedHover`, usually through `tap`, `clickable` or
// `HoverButtonStyle`, which are built on it. It draws a raised wash over the control under the pointer and shows the
// pointing hand, and does neither while disabled. The cursor goes through `pointerStyle`, which the system pushes and
// pops with the view's hover region, so a cursor cannot stick when the view goes away under it. The module's
// `HoverAffordanceGuardTests` fails a clickable control here that does not use it.

struct HeedHover: ViewModifier {
    /// Where the lift is drawn. `behind` steps the surface under the content up one level, so text and glyphs keep
    /// their
    /// own colours (a wash over them greys them). `over` is for a control that paints its own fill: the lift sits on
    /// it.
    enum Placement { case behind, over }

    var radius: CGFloat
    var wash: Color?
    var outset: CGFloat
    var enabled: Bool
    var placement = Placement.behind
    @State private var hovering = false
    @Environment(\.isEnabled) private var environmentEnabled

    func body(content: Content) -> some View {
        let live = enabled && environmentEnabled
        let lift = Lift(radius: radius, wash: wash).padding(-outset).allowsHitTesting(false)
        content
            .contentShape(Rectangle())
            // Only this flag changes on a hover, so one small shape redraws, not the control.
            .background { if live, hovering, placement == .behind { lift } }
            .overlay { if live, hovering, placement == .over { lift } }
            .onHover { hovering = $0 }
            .pointerStyle(live ? .link : nil)
    }
}

extension View {
    /// Says a view is clicked: a raised wash over it under the pointer, the pointing hand, neither while disabled.
    /// `outset` grows the wash past a small glyph; `wash` is for a control on a fill the default would vanish into.
    func heedHover(
        radius: CGFloat = 6, wash: Color? = nil, outset: CGFloat = 0, enabled: Bool = true,
        placement: HeedHover.Placement = .behind
    ) -> some View {
        modifier(HeedHover(radius: radius, wash: wash, outset: outset, enabled: enabled, placement: placement))
    }

    /// The selected state: sunken into the surface with the blue edge kept (never a flat grey fill).
    func heedSelected(_ selected: Bool, radius: CGFloat = 10) -> some View {
        background { if selected { Sunken(radius: radius) } }
    }

    /// The keyboard focus state: the double ring, a canvas gap and a blue line, with a faint halo. The one blue ring.
    func heedFocusRing(_ focused: Bool, radius: CGFloat = 10) -> some View {
        overlay { if focused { FocusRing(radius: radius) } }
    }
}

/// One step up: a faint gradient and a brighter edge. `wash` replaces the gradient on a control whose own fill the
/// default would vanish into.
struct Lift: View {
    var radius: CGFloat
    var wash: Color?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(wash.map { AnyShapeStyle($0) } ?? AnyShapeStyle(LinearGradient(
            colors: [Theme.fg.opacity(0.08), Theme.fg.opacity(0.045)], startPoint: .top, endPoint: .bottom
        )))
        .overlay(shape.strokeBorder(Theme.fg.opacity(0.10), lineWidth: 1))
    }
}

/// A sunken surface: darker than its section, an inner shadow at the top, the blue edge at a third of its strength.
struct Sunken: View {
    var radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(Theme.canvas)
            .overlay(shape.strokeBorder(Theme.wellShade, lineWidth: 4).blur(radius: 3).clipShape(shape))
            .overlay(shape.strokeBorder(Theme.busy.opacity(0.32), lineWidth: 1))
    }
}

struct FocusRing: View {
    var radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.inset(by: -1).stroke(Theme.canvas, lineWidth: 2)
            shape.inset(by: -2.75).stroke(Theme.busy, lineWidth: 1.5)
            shape.inset(by: -5.25).stroke(Theme.busy.opacity(0.18), lineWidth: 3.5)
        }
        .allowsHitTesting(false)
    }
}
