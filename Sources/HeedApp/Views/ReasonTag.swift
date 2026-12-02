import SwiftUI

/// Why a row is there, as a small tag; tinted and filled when it matters. Browse's rows use it until they have their
/// own
/// tag.
struct ReasonTag: View {
    let text: String
    var tint = Theme.fg2
    var filled = false

    var body: some View {
        Text(text).font(Theme.mono(10.5)).foregroundStyle(tint)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 4).fill(filled ? tint.opacity(0.14) : .clear))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(tint.opacity(0.45)))
            .fixedSize()
    }
}
