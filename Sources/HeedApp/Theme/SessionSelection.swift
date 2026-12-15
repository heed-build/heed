import SwiftUI

/// The fill of the selected session row: the selection's own colours (`Theme.selFillTop` and `selFillBottom`, the
/// accent
/// in Frosted light) laid as a vertical gradient with a faint sheen over the top half, a one pixel highlight just
/// inside
/// the edge, a hairline border with the selection's ring on it, and a soft edge that lifts the row off the list. The
/// only filled row of the Sessions list.
struct SessionSelFill: View {
    var radius: CGFloat = 10
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark
        shape.fill(LinearGradient(colors: [Theme.selFillTop, Theme.selFillBottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.fill(LinearGradient(
                colors: [.white.opacity(dark ? 0.05 : 0.6), .clear],
                startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6)
            )))
            .overlay(shape.inset(by: 1).strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(dark ? 0.10 : 0.9), .white.opacity(0)],
                    startPoint: .top, endPoint: .bottom
                ),
                lineWidth: 1
            ))
            .overlay(shape.strokeBorder(Theme.hairline2, lineWidth: 1))
            .overlay(shape.strokeBorder(Theme.selRing, lineWidth: Theme.selRingWidth))
            .shadow(color: Theme.shadow(0.5), radius: 3.5, y: 1.5)
            .shadow(color: Theme.shadow(0.25), radius: 0.5, y: 0.5)
    }
}
