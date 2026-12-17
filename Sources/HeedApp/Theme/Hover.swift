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

    /// The one selection language: a selected row, a keyboard cursor in a list, a current rail item, a chosen segment
    /// or option. Always the sunken well (`Sunken`), in both themes, whether or not the list has the keyboard: no
    /// solid accent fill, no border, no bar. The keyboard shows on the row's glyph and key cap (`listFocused`), and on
    /// a field with `heedFocusRing`. Every list, rail and card selection goes through this, and `SurfaceGuardTests`
    /// fails a view that draws its own.
    func heedSelected(_ selected: Bool, radius: CGFloat = 10) -> some View {
        modifier(SelectedRow(selected: selected, radius: radius))
    }

    /// A row picked in select mode: the amber tint in the row's own shape, with a check in the glyph column. No band,
    /// no outline.
    func heedPicked(_ picked: Bool, radius: CGFloat = 10) -> some View {
        background {
            if picked { RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.block.opacity(0.16)) }
        }
    }

    /// The cursor on a row that paints its own fill (a diff line): the SEL wash laid over it, no edge.
    func heedCursorWash(_ cursor: Bool) -> some View {
        overlay { if cursor { Theme.fg.opacity(0.08).allowsHitTesting(false) } }
    }

    /// The keyboard focus state: the double ring, a canvas gap and a blue line, with a faint halo. The one blue ring.
    /// Only for an interactive container that takes the keyboard (the terminal's INSERT, an input), never a list row:
    /// a row's cursor is its selected fill.
    func heedFocusRing(_ focused: Bool, radius: CGFloat = 10) -> some View {
        overlay { if focused { FocusRing(radius: radius) } }
    }
}

/// The hover: one faint wash, no edge, no bar. `wash` replaces the gradient on a control whose own fill the default
/// would vanish into.
struct Lift: View {
    var radius: CGFloat
    var wash: Color?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(wash.map { AnyShapeStyle($0) } ?? AnyShapeStyle(LinearGradient(
            colors: [Theme.fg.opacity(0.08), Theme.fg.opacity(0.045)], startPoint: .top, endPoint: .bottom
        )))
    }
}

/// The one sunken style (design round 2): a well pressed into its surface. A darker fill, an inner shadow falling from
/// the
/// top left, a hairline inside the edge and a 1 pt lighter rim along the lower edge, one light from the top left. It
/// is the selected row, the chosen segment, the tab that is current, the search well, and (one step `deeper`) a pressed
/// button. The same recipe in both themes, so the two differ in values only (`Theme.sunk*`).
struct Sunken: View {
    enum Depth { case subtle, pressed }

    var radius: CGFloat
    var depth = Depth.subtle

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let pressed = depth == .pressed
        shape.fill(pressed ? Theme.pressFill : Theme.sunkFill)
            .overlay {
                // The inner shadow: the shape's own edge, blurred and moved down and right, clipped to the shape, so
                // the top and the left edge of the well are shaded.
                shape.stroke(pressed ? Theme.pressShade : Theme.sunkShade, lineWidth: pressed ? 5 : 3.5)
                    .blur(radius: pressed ? 3 : 2)
                    .offset(x: pressed ? 1.5 : 1, y: pressed ? 2 : 1.5)
                    .clipShape(shape)
            }
            .overlay(shape.strokeBorder(pressed ? Theme.pressEdge : Theme.sunkEdge, lineWidth: 1))
            .background {
                // The lower rim: a light line just under the well, where the surface catches the light.
                shape.fill(Theme.sunkRim).offset(y: 1)
            }
    }
}

private struct ListFocusKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    /// Whether the keyboard is on the lists of the window right now (INSERT types into a terminal, so it is not).
    /// A selected row stays sunken either way; while this is true the accent marks its glyph and key cap or number.
    /// Set once at the window's root.
    var listFocused: Bool {
        get { self[ListFocusKey.self] }
        set { self[ListFocusKey.self] = newValue }
    }
}

/// A row's selection: the sunken well behind it, and its text half a point lower, as a pressed thing does.
struct SelectedRow: ViewModifier {
    var selected: Bool
    var radius: CGFloat

    func body(content: Content) -> some View {
        content
            .offset(y: selected ? 0.5 : 0)
            .background { if selected { Sunken(radius: radius) } }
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
