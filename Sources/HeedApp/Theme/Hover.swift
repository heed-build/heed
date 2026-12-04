import SwiftUI

// The one affordance for anything that is clicked. A control that is not a `Button` in the button set (`.calm`,
// `HoverButtonStyle`, `DialogButtonStyle`) wears `heedHover`, usually through `tap`, `clickable` or
// `HoverButtonStyle`, which are built on it. It draws a raised wash over the control under the pointer and shows the
// pointing hand, and does neither while disabled. The cursor goes through `pointerStyle`, which the system pushes and
// pops with the view's hover region, so a cursor cannot stick when the view goes away under it. The module's
// `HoverAffordanceGuardTests` fails a clickable control here that does not use it.

struct HeedHover: ViewModifier {
    var radius: CGFloat
    var wash: Color
    var outset: CGFloat
    var enabled: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var environmentEnabled

    func body(content: Content) -> some View {
        let live = enabled && environmentEnabled
        content
            .contentShape(Rectangle())
            .overlay {
                // Only this flag changes on a hover, so one small shape redraws, not the control.
                if live, hovering {
                    RoundedRectangle(cornerRadius: radius, style: .continuous).fill(wash).padding(-outset)
                        .allowsHitTesting(false)
                }
            }
            .onHover { hovering = $0 }
            .pointerStyle(live ? .link : nil)
    }
}

extension View {
    /// Says a view is clicked: a raised wash over it under the pointer, the pointing hand, neither while disabled.
    /// `outset` grows the wash past a small glyph; `wash` is for a control on a fill the default would vanish into.
    func heedHover(
        radius: CGFloat = 6, wash: Color = Theme.fg.opacity(0.09), outset: CGFloat = 0, enabled: Bool = true
    ) -> some View {
        modifier(HeedHover(radius: radius, wash: wash, outset: outset, enabled: enabled))
    }
}
