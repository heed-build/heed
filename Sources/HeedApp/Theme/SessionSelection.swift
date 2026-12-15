import SwiftUI

/// The fill of the selected session row, calm: one flat quiet tint (the selection's own, `Theme.selFillTop`, the accent
/// at low strength in Frosted light), no gradient and no sheen. What makes it a surface is the edge: a hairline border
/// with the selection's ring on it, a one pixel highlight just inside, and a soft shadow that sets the row into the
/// list. The only filled row of the Sessions list.
struct SessionSelFill: View {
    var radius: CGFloat = 10
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark
        shape.fill(Theme.selFillTop)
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
