import HeedCore
import SwiftUI

// The views system's five surfaces (`design/system`, "Surfaces"), one modifier each. Pick by what the thing is:
//
//   canvas       the page itself; all content sits on it and needs no modifier
//   island       chrome and panes: rails, detail panes, the status bar. Fades from a lighter top to the canvas
//   flatIsland   Sessions only: flat, tapering only over the last quarter
//   well         holds or shows data: figures, charts, board columns, form sections. Sunken
//   raisedCard   an object you act on: a PR, a board card, a decision. Clearly lighter than what it sits in
//
// Never nest an island in an island or a well in a well, and never put content in a grey container: a view uses these
// instead of filling its own rounded rectangles (`SurfaceGuardTests` counts the ones that still do).

extension Theme {
    static let islandTop = Color(CalmPalette.islandTop)
    static let islandMid = Color(CalmPalette.islandMid)
    static let flatTop = Color(CalmPalette.flatTop)
    static let flatMid = Color(CalmPalette.flatMid)
    static let wellFill = Color(CalmPalette.well)
    static let cardTop = Color(CalmPalette.cardTop)
    static let cardBottom = Color(CalmPalette.cardBottom)
    static let liftTop = Color(CalmPalette.liftTop)
    static let liftBottom = Color(CalmPalette.liftBottom)
    /// A text field's fill, and its edge: lighter than a raised control, the edge clear.
    static let fieldFill = Color(CalmPalette.field)
    static let fieldEdge = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.16) : NSColor(white: 0, alpha: 0.22)
    })
    /// A field's placeholder: the secondary colour, so an empty field still reads as one.
    static let fieldPlaceholder = fg2
    /// The one-pixel light along a lit surface's top edge.
    static let topLight = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.06) : NSColor(white: 1, alpha: 0.9)
    })
}

extension View {
    /// An island: a pane or chrome, lighter at the top and fading to the canvas, with a hairline edge and a lit top.
    func island(radius: CGFloat = Theme.Radius.section) -> some View {
        modifier(IslandSurface(radius: radius, flat: false))
    }

    /// A flat island, for Sessions only: its tone holds over the first three quarters and tapers over the last.
    func flatIsland(radius: CGFloat = Theme.Radius.section) -> some View {
        modifier(IslandSurface(radius: radius, flat: true))
    }

    /// A well: sunken, with an inner shade at the top, for data (figures, charts, columns, a form's rows). Its padding
    /// is the caller's.
    func well(radius: CGFloat = Theme.Radius.section) -> some View { modifier(WellSurface(radius: radius)) }

    /// A raised card: an object you act on, clearly lighter than what it sits in. `accent` rims it in a state colour
    /// (the next step's amber).
    func raisedCard(radius: CGFloat = 14, accent: Color? = nil) -> some View {
        modifier(RaisedCardSurface(radius: radius, accent: accent))
    }

    /// The chosen item of a switcher, a button group or a rail: lifted onto the short gradient with its lit top.
    func liftedSelection(_ selected: Bool, radius: CGFloat = 8) -> some View {
        background { if selected { LiftedFill(radius: radius) } }
    }

    /// A text field's frame: the brighter fill with a clear edge, and a blue ring while it takes input.
    func fieldSurface(radius: CGFloat = 10, ring: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(shape.fill(Theme.fieldFill))
            .overlay(shape.strokeBorder(ring ?? Theme.fieldEdge, lineWidth: ring == nil ? 1 : 1.5))
    }
}

private struct IslandSurface: ViewModifier {
    let radius: CGFloat
    let flat: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let gradient = flat
            ? LinearGradient(
                stops: [
                    .init(color: Theme.flatTop, location: 0), .init(color: Theme.flatMid, location: 0.72),
                    .init(color: Theme.canvas, location: 1),
                ], startPoint: .top, endPoint: .bottom
            )
            : LinearGradient(
                stops: [
                    .init(color: Theme.islandTop, location: 0), .init(color: Theme.islandMid, location: 0.52),
                    .init(color: Theme.canvas, location: 1),
                ], startPoint: .top, endPoint: .bottom
            )
        content
            .background(gradient)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
            .overlay(alignment: .top) {
                if !flat { LitTop(radius: radius) }
            }
            .shadow(color: Theme.sectionShadow, radius: 5, y: 1)
    }
}

/// A hairline of light along the top edge and the corners' first curve, gone a few points down.
private struct LitTop: View {
    let radius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(
                LinearGradient(colors: [Theme.topLight, .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1
            )
            .frame(height: radius * 2)
            .allowsHitTesting(false)
    }
}

private struct WellSurface: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(Theme.wellFill)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.wellShade, lineWidth: 4).blur(radius: 3).clipShape(shape))
            .overlay(shape.strokeBorder(Theme.hairline2, lineWidth: 1))
    }
}

private struct RaisedCardSurface: ViewModifier {
    let radius: CGFloat
    let accent: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(shape.fill(LinearGradient(
                colors: [Theme.cardTop, Theme.cardBottom], startPoint: .top, endPoint: .bottom
            )))
            .overlay(shape.strokeBorder(accent.map { $0.opacity(0.5) } ?? Theme.hairline2, lineWidth: 1))
            .overlay(alignment: .top) { LitTop(radius: radius) }
            .shadow(color: Theme.shadow(0.5), radius: 3, y: 2)
    }
}

private struct LiftedFill: View {
    let radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(LinearGradient(colors: [Theme.liftTop, Theme.liftBottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(Theme.hairline2, lineWidth: 1))
            .overlay(alignment: .top) { LitTop(radius: radius) }
            .shadow(color: Theme.shadow(0.45), radius: 1.5, y: 1)
    }
}
