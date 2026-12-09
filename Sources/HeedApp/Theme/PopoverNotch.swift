import HeedCore
import SwiftUI

// A popover's notch is part of its outline: a rotated square with the card's own fill and the same 1 px border on its
// two outer edges, drawn over the card's border, so the outline runs unbroken round the arrow. `popoverBox` draws the
// card (fill, border, shadow) and the notch; a popover calls it instead of drawing its own box.

/// The two outer edges of a square whose top-left corner points out.
private struct NotchEdges: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

struct PopoverNotch: View {
    /// The edge of the card the notch sits on; it points away from the card.
    var edge: Edge
    /// The notch's fill: the card's, which is `Theme.bg2` unless the card is glass.
    var fill: Color = Theme.bg2
    static let size: CGFloat = 12

    /// What turns a square's top-left corner toward `edge`.
    static func degrees(_ edge: Edge) -> Double {
        switch edge {
        case .top: 45
        case .leading: -45
        case .trailing: 135
        case .bottom: 225
        }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(fill)
            NotchEdges().stroke(Theme.hairline2, lineWidth: 1)
        }
        .frame(width: Self.size, height: Self.size)
        .rotationEffect(.degrees(Self.degrees(edge)))
        .allowsHitTesting(false)
    }
}

extension View {
    /// A popover's card with its notch. `along` is the notch's distance from the card's leading or top end, or from
    /// the trailing or bottom end when `fromFarEnd`.
    func popoverBox(
        radius: CGFloat = 14, notch: Edge? = nil, along: CGFloat = 24, fromFarEnd: Bool = false
    ) -> some View {
        modifier(PopoverBox(radius: radius, notch: notch, along: along, fromFarEnd: fromFarEnd))
    }
}

extension PopoverNotch {
    static func alignment(_ edge: Edge?, _ far: Bool) -> Alignment {
        switch edge {
        case .top?: far ? .topTrailing : .topLeading
        case .bottom?: far ? .bottomTrailing : .bottomLeading
        case .leading?: far ? .bottomLeading : .topLeading
        case .trailing?: far ? .bottomTrailing : .topTrailing
        case nil: .center
        }
    }

    /// The notch's centre sits on the card's edge, `along` in from the chosen end.
    static func offset(_ edge: Edge, _ along: CGFloat, _ far: Bool) -> CGSize {
        let half = PopoverNotch.size / 2
        let sign: CGFloat = far ? -1 : 1
        switch edge {
        case .top: return CGSize(width: sign * (along - half), height: -half)
        case .bottom: return CGSize(width: sign * (along - half), height: half)
        case .leading: return CGSize(width: -half, height: sign * (along - half))
        case .trailing: return CGSize(width: half, height: sign * (along - half))
        }
    }
}

private struct PopoverBox: ViewModifier {
    let radius: CGFloat
    let notch: Edge?
    let along: CGFloat
    let fromFarEnd: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.frostedTick) private var tick

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if FrostedLive.isActive(scheme) {
            // Thick glass; the notch is the thick solid (its tint is nearly opaque), with the same outline.
            content.glassSurface(material: .thick, radius: radius, mode: FrostedLive.state.mode)
                .overlay(alignment: PopoverNotch.alignment(notch, fromFarEnd)) {
                    if let notch {
                        PopoverNotch(edge: notch, fill: Color(hex: FrostedLight.spec(.thick).solid))
                            .offset(PopoverNotch.offset(notch, along, fromFarEnd))
                    }
                }
        } else {
            content.background(shape.fill(Theme.bg2))
                .overlay(shape.strokeBorder(Theme.hairline2))
                .overlay(alignment: PopoverNotch.alignment(notch, fromFarEnd)) {
                    if let notch {
                        PopoverNotch(edge: notch).offset(PopoverNotch.offset(notch, along, fromFarEnd))
                    }
                }
                .shadow(color: Theme.shadow(0.45), radius: 18)
        }
    }
}
