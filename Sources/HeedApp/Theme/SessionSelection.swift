import SwiftUI

/// The fill of the selected session row: a vertical gradient with a faint sheen over the top half, a one pixel
/// highlight just inside the edge, a hairline border with the selection's ring on it, and a soft edge that lifts the
/// row
/// off the list. Dark takes the selection's own tint (`Theme.selFillTop` to `selFillBottom`). Light has its own stops,
/// a
/// clean cool near-white to a touch deeper blue, so the gradient reads fresh and never grey. The only filled row of the
/// Sessions list.
struct SessionSelFill: View {
    var radius: CGFloat = 10
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark
        let top = dark ? Theme.selFillTop : Color(red: 0.965, green: 0.978, blue: 1.0)
        let bottom = dark ? Theme.selFillBottom : Color(red: 0.855, green: 0.915, blue: 0.99)
        shape.fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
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
