import HeedCore
import SwiftUI

/// The right rail as a strip of glyphs bare on the window's canvas (no island, no border: the 320 pt column keeps its
/// own) on the window's edge (design round 2, option 1a): where the 320 pt column does
/// not
/// fit (below 1180 pt of content, down to 720 pt of window), and where `zi` hid it at 1180 or more. What is hiding
/// stays
/// visible: a glyph per card with a dot on the ones with news, and the dock's actions at the foot. A glyph opens its
/// card as
/// a flyout over the terminal (`rail.flyout`), which never resizes; the collapse glyph brings the full rail back or
/// hides
/// the strip.
struct InspectorStrip: View {
    static let width: CGFloat = 44
    /// A glyph's row: the 28 pt button and the gap under it.
    static let pitch: CGFloat = 32
    /// From the strip's top to the first glyph's top: its padding and the collapse glyph with its gap.
    static let headerHeight: CGFloat = 10 + 28 + 12

    @Environment(AppModel.self) private var model

    var body: some View {
        let session = model.currentSession
        let facts = model.railFacts
        let items = RailStrip.items(facts, parked: session?.parked ?? false)
        // Where the full column would fit, the first glyph brings it back; where it would not, `zi` hides the strip.
        let fullFits = model.zen.size.width - 2 * CGFloat(Gutters.gap) >= CGFloat(NarrowRail.fullFrom)
        VStack(spacing: 4) {
            IconButton(
                "sidebar.right", fullFits ? "Show the right rail" : "Hide the right rail", command: "inspector.toggle",
                ax: "inspector-strip-toggle", glyphSize: CGFloat(RailStrip.drawnSize("sidebar.right"))
            ) {
                model.toggleInspector()
            }
            .padding(.bottom, 8)
            if session?.chat == nil {
                ForEach(items.filter(\.kind.opensFlyout)) { item in glyph(item, facts: facts) }
                Spacer(minLength: 0)
                Theme.hairline.frame(height: 1).padding(.horizontal, 8).padding(.bottom, 4)
                ForEach(items.filter { !$0.kind.opensFlyout }) { item in glyph(item, facts: facts) }
            } else {
                IconButton(
                    "bubble.left", "Chat", ax: "inspector-strip-chat",
                    glyphSize: CGFloat(RailStrip.drawnSize("bubble.left"))
                ) {}
                    .disabled(true)
                Spacer(minLength: 0)
            }
        }
        .padding(.vertical, 10).padding(.horizontal, 8)
        .frame(width: Self.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .axID("inspector-strip")
    }

    /// One glyph with its dot and count. A card's glyph is lit while its flyout is open or the keyboard is on it.
    private func glyph(_ item: RailStripItem, facts: RailFacts) -> some View {
        let on = model.narrowRail.flyout == item.kind || model.narrowRail.cursor == item.kind
        return IconButton(
            item.glyph, tooltip(item, facts: facts), command: item.command, arguments: item.arguments, active: on,
            ax: "inspector-strip-\(item.id)", quietTooltip: item.kind.opensFlyout && model.narrowRail.flyout != nil,
            glyphSize: CGFloat(RailStrip.drawnSize(item.glyph))
        )
        .overlay(alignment: .topTrailing) {
            if let dot = item.dot {
                Circle().fill(Self.dotColour(dot)).frame(width: 7, height: 7)
                    .overlay(Circle().strokeBorder(Theme.canvas, lineWidth: 1.5))
                    .offset(x: -2, y: 3).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let count = item.count {
                Text("\(count)").font(Theme.ui(9.5, weight: .semibold).monospacedDigit()).foregroundStyle(Theme.fg2)
                    .offset(x: -1, y: 1).allowsHitTesting(false)
            }
        }
        .disabled(item.locked != nil)
        .opacity(item.locked != nil ? 0.5 : 1)
        // The pointer resting here opens the card's flyout; a click pins it (`HoverFlyout`).
        .onHover { inside in
            guard item.kind.opensFlyout else { return }
            if inside { model.narrowRail.hover.enterGlyph(item.kind.rawValue) } else {
                model.narrowRail.hover.leaveGlyph(item.kind.rawValue)
            }
        }
    }

    /// What a glyph's tooltip says besides its name: the fact behind its dot.
    private func tooltip(_ item: RailStripItem, facts: RailFacts) -> String {
        switch item.kind {
        case .pulls: facts.pullWords.map { "Pull requests: \($0)" } ?? "Pull requests"
        case .issues: facts.issues == 1 ? "Issues: 1 open" : "Issues: \(facts.issues) open"
        case .ports: facts.ports == 1 ? "Ports: 1 listening" : "Ports: \(facts.ports) listening"
        case .looseEnds: facts.looseEnds == 1 ? "Loose ends: 1 left" : "Loose ends: \(facts.looseEnds) left"
        case .tackle: item.locked ?? item.title
        default: item.title
        }
    }

    /// Red when a check fails, amber when changes were requested or checks run, green when it is fine, purple when the
    /// session
    /// asks you.
    static func dotColour(_ tone: RailTone) -> Color {
        switch tone {
        case .fail: Theme.err
        case .attention: Theme.block
        case .ok: Theme.done
        case .ask: Theme.ask
        case .plain: Theme.fg3
        }
    }
}
