import SwiftUI

/// The one outline every popover and glance draws: a rounded card with its hairline border and, where it points at
/// something, a notch that is part of that outline. The notch has the card's fill and a border on its two outer edges,
/// drawn over the card's own border, so the line runs unbroken around the arrow (board `tree-v3`).
enum PopoverNotch: Equatable {
    /// On the card's left edge, `offset` from its top (or from its bottom): the card sits to the right of what it
    /// points at.
    case leading(offset: CGFloat, fromBottom: Bool = false)
    /// On its top edge, `offset` from its left: the card sits under what it points at.
    case top(offset: CGFloat)
    /// On its bottom edge: the card sits above it.
    case bottom(offset: CGFloat)

    static let length: CGFloat = 8
    static let span: CGFloat = 16
}

/// The arrow as a path in its own frame; `PopoverNotch.length` deep and `span` wide, pointing out of the card.
private struct NotchShape: Shape {
    let notch: PopoverNotch

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch notch {
        case .leading:
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        case .top:
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        case .bottom:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
        return path
    }
}

private struct PopoverFrame: ViewModifier {
    let radius: CGFloat
    let notch: PopoverNotch?

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline2))
            .overlay(alignment: alignment) { arrow }
    }

    private var alignment: Alignment {
        if case .leading(_, true)? = notch { .bottomLeading } else { .topLeading }
    }

    @ViewBuilder private var arrow: some View {
        if let notch {
            let long = PopoverNotch.length
            let span = PopoverNotch.span
            // One point of the base reaches into the card, over its border, so the fill hides that stretch of line.
            let frame = switch notch {
            case .leading: CGSize(width: long + 1, height: span)
            case .top, .bottom: CGSize(width: span, height: long + 1)
            }
            ZStack {
                NotchShape(notch: notch).fill(Theme.bg2)
                NotchShape(notch: notch).stroke(Theme.hairline2, lineWidth: 1)
            }
            .frame(width: frame.width, height: frame.height)
            .offset(position(notch))
            .allowsHitTesting(false)
        }
    }

    private func position(_ notch: PopoverNotch) -> CGSize {
        switch notch {
        case let .leading(offset, fromBottom):
            CGSize(width: -PopoverNotch.length, height: fromBottom ? -offset : offset)
        case let .top(offset): CGSize(width: offset, height: -PopoverNotch.length)
        // The card's height is not known here: the bottom notch hangs from a bottom-aligned overlay instead.
        case .bottom: .zero
        }
    }
}

private struct PopoverBottomNotch: ViewModifier {
    let radius: CGFloat
    let offset: CGFloat

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline2))
            .overlay(alignment: .bottomLeading) {
                ZStack {
                    NotchShape(notch: .bottom(offset: offset)).fill(Theme.bg2)
                    NotchShape(notch: .bottom(offset: offset)).stroke(Theme.hairline2, lineWidth: 1)
                }
                .frame(width: PopoverNotch.span, height: PopoverNotch.length + 1)
                .offset(x: offset, y: PopoverNotch.length)
                .allowsHitTesting(false)
            }
    }
}

extension View {
    /// The shared popover outline: fill, hairline border and an optional notch that is part of the border.
    @ViewBuilder
    func popoverFrame(radius: CGFloat = 12, notch: PopoverNotch? = nil) -> some View {
        if case let .bottom(offset)? = notch {
            modifier(PopoverBottomNotch(radius: radius, offset: offset))
        } else {
            modifier(PopoverFrame(radius: radius, notch: notch))
        }
    }
}
