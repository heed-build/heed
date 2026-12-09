import HeedCore
import SwiftUI

// The calm design's shared pieces (design/calm): a section on the canvas, a sunken well inside it, rows, group
// headers, chips, a segmented control, a field and the button set. Views compose these instead of drawing their own
// rounded rectangles, so a screen is made of the same fourteen things.

extension View {
    /// A rounded section on the canvas: the section fill, a hairline edge and nothing else (no divider, no shadow).
    /// `focused` draws the one quiet focus ring; `ring` colours it (INSERT's green).
    func section(focused: Bool = false, ring: Color = Theme.fg4, material: CalmMaterial = .regular) -> some View {
        modifier(SectionSurface(focused: focused, ring: ring, material: material))
    }

    /// A well sunk into a section: darker than it, with an inner shadow, for what is a list of cards (a session's PRs).
    func sunkenWell(inset: CGFloat = 8) -> some View { modifier(SunkenWell(inset: inset)) }

    /// A list row: selected rows take the selected fill, rows under the pointer a lighter one, all rounded 10.
    func calmRow(selected: Bool = false) -> some View { modifier(CalmRow(selected: selected)) }

    /// A session's row, lit when its agent waits on you: a blocked one tints amber, one that asks violet, as a fill
    /// and a glyph tint, never an outline. Nothing moves; the tint is the whole signal.
    func litRow(_ light: SessionRowText.Light, selected: Bool) -> some View {
        modifier(LitRow(light: light, selected: selected))
    }
}

private struct LitRow: ViewModifier {
    let light: SessionRowText.Light
    let selected: Bool
    @State private var hovering = false

    private var tint: Color? {
        switch light {
        case .none: nil
        case .blocked: Theme.block
        case .asking: Theme.ask
        }
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let wash: Double = hovering ? 0.05 : 0
        content
            .background {
                if let tint {
                    shape.fill(LinearGradient(
                        colors: [
                            tint.opacity((selected ? 0.22 : 0.13) + wash),
                            tint.opacity((selected ? 0.09 : 0.04) + wash),
                        ],
                        startPoint: .leading, endPoint: .trailing
                    ))
                } else {
                    if selected { SelFill(radius: 10) } else if hovering { shape.fill(Theme.raised) }
                }
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .pointerStyle(.link)
    }
}

/// The shape of a pane inside a section: the section's corner radius at the corners that are the section's own, square
/// where the pane meets a divider. The pane's clip and its focus ring both use it, so the ring follows the corner it
/// rings and the terminal's square corners never show past it.
struct PaneShape: InsettableShape {
    var edges: PaneEdges = .all
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let radius = max(0, Theme.Radius.section - inset)
        return UnevenRoundedRectangle(
            topLeadingRadius: edges.roundsTopLeading ? radius : 0,
            bottomLeadingRadius: edges.roundsBottomLeading ? radius : 0,
            bottomTrailingRadius: edges.roundsBottomTrailing ? radius : 0,
            topTrailingRadius: edges.roundsTopTrailing ? radius : 0,
            style: .continuous
        ).path(in: rect)
    }

    func inset(by amount: CGFloat) -> PaneShape { PaneShape(edges: edges, inset: inset + amount) }
}

private struct SectionSurface: ViewModifier {
    let focused: Bool
    let ring: Color
    /// The glass this section is in Frosted light; dark and the old light ignore it.
    var material: CalmMaterial = .regular
    @Environment(\.colorScheme) private var scheme
    @Environment(\.frostedTick) private var tick

    @ViewBuilder
    func body(content: Content) -> some View {
        if FrostedLive.isActive(scheme) {
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous)
            content.glassSurface(material: material, radius: Theme.Radius.section, mode: FrostedLive.state.mode)
                .overlay { if focused { shape.strokeBorder(ring, lineWidth: 1.5) } }
                .allowsHitTesting(true)
        } else {
            legacy(content)
        }
    }

    private func legacy(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous)
        return content
            .background(Theme.section)
            .clipShape(shape)
            .overlay(shape.strokeBorder(focused ? ring : Theme.hairline, lineWidth: focused ? 1.5 : 1))
            .shadow(color: Theme.sectionShadow, radius: 5, y: 1)
            .allowsHitTesting(true)
    }
}

private struct SunkenWell: ViewModifier {
    let inset: CGFloat
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        content
            .padding(inset)
            .background(Theme.canvas.opacity(0.7))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
            .overlay(shape.strokeBorder(Theme.wellShade, lineWidth: 3).blur(radius: 3).clipShape(shape))
    }
}

private struct CalmRow: ViewModifier {
    let selected: Bool

    func body(content: Content) -> some View {
        content
            .heedSelected(selected)
            .heedHover(radius: 10)
    }
}

/// A section's title: sentence case, a quiet count and an optional quiet action on the right.
struct SectionTitle: View {
    let title: String
    var count: String?
    var action: (label: String, run: () -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
            if let count { Text(count).font(Theme.ui(12)).foregroundStyle(Theme.fg3) }
            Spacer(minLength: 0)
            if let action {
                Text(action.label).font(Theme.ui(12)).foregroundStyle(Theme.fg3).tap(action.run)
            }
        }
        .padding(.horizontal, Theme.inset)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }
}

/// A group's header inside a list: the name and a count, tinted when the group is about you (amber) or broken (red).
struct CalmGroupHeader<Lead: View, Trail: View>: View {
    enum Tone { case plain, warn, bad }

    let title: String
    var count: String?
    var tone = Tone.plain
    /// Foldable: a chevron before the title, pointing down while open. Nil: no chevron.
    var folded: Bool?
    @ViewBuilder var lead: () -> Lead
    /// The quiet note on the right, then anything after it.
    var note: String?
    @ViewBuilder var trail: () -> Trail
    /// Without a chevron, leave its room, so the titles of a list's headers start at one edge.
    var reservesChevron = false

    var body: some View {
        HStack(spacing: 8) {
            if let folded {
                Image(systemName: folded ? "chevron.right" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.fg4).frame(width: 10)
            } else if reservesChevron {
                Color.clear.frame(width: 10, height: 1)
            }
            lead()
            Text(title).font(Theme.ui(12, weight: .medium)).foregroundStyle(color).lineLimit(1)
            if let count { Text(count).font(Theme.ui(12)).foregroundStyle(Theme.fg4).lineLimit(1) }
            Spacer(minLength: 4)
            // The same size as the title and count, so the three share one baseline.
            if let note { Text(note).font(Theme.ui(12)).foregroundStyle(Theme.fg4).lineLimit(1) }
            trail()
        }
        .padding(.horizontal, 10)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .contentShape(Rectangle())
    }

    private var color: Color {
        switch tone {
        case .plain: Theme.fg3
        case .warn: Theme.block
        case .bad: Theme.err
        }
    }
}

extension CalmGroupHeader where Lead == EmptyView, Trail == EmptyView {
    init(title: String, count: Int? = nil, tone: Tone = .plain) {
        self.init(
            title: title, count: count.map(String.init), tone: tone, folded: nil, lead: { EmptyView() }, note: nil,
            trail: { EmptyView() }
        )
    }
}

/// A chip: for a real attribute (a host, a label, readiness), never decoration. `tint` colours it; none is neutral.
struct CalmChip: View {
    let text: String
    var tint: Color?
    var mono = false

    var body: some View {
        Text(text)
            .font(mono ? Theme.mono(11) : Theme.ui(12))
            .foregroundStyle(tint ?? Theme.fg2)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.chip)
                .fill(tint.map { $0.opacity(0.14) } ?? Theme.raised))
            .fixedSize()
    }
}

/// Views and sub-views as a segmented control: a raised track, the chosen segment lifted and bold.
struct SegmentedControl<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    let selection: Value
    let choose: (Value) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let on = option.value == selection
                Text(option.title)
                    .font(Theme.ui(12.5, weight: on ? .semibold : .regular))
                    .foregroundStyle(on ? Theme.fg : Theme.fg3)
                    .padding(.horizontal, 13).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? Theme.raised2 : .clear))
                    .tap { choose(option.value) }
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
        .fixedSize()
    }
}

/// A filter or search field's frame: a glyph and its content on the brighter field fill, with a ring while it takes
/// input
/// (blue in FILTER, violet in COMMAND, as the mode pills are).
struct CalmField<Content: View>: View {
    var glyph = "magnifyingglass"
    var ring: Color?
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: glyph).font(.system(size: 12)).foregroundStyle(Theme.fg3)
            content().font(Theme.ui(13))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .fieldSurface(ring: ring)
    }
}

/// The fill of the one primary button of a dialog or form: deep green, a bright inner rim, a 1 pt shadow.
struct PrimaryFill: View {
    var radius: CGFloat = Theme.Radius.control

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(LinearGradient(colors: [Theme.primaryTop, Theme.primaryBottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(Theme.primaryRim, lineWidth: 1))
            .shadow(color: Theme.shadow(0.4), radius: 0, y: 1)
    }
}

/// The button set. One primary per section; `blue` and `green` are the two PR actions (make it green, get it merged).
struct CalmButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, quiet, blue, green }

    var kind = Kind.secondary
    var small = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(small ? 12 : 12.5, weight: kind == .secondary || kind == .quiet ? .medium : .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, small ? 11 : 13)
            .frame(height: small ? 26 : 30)
            .background {
                if kind == .primary { PrimaryFill() } else {
                    RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).fill(fill)
                }
            }
            .overlay {
                if kind == .secondary {
                    RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                        .strokeBorder(Theme.hairline2, lineWidth: 1)
                }
            }
            .heedHover(radius: Theme.Radius.control, wash: wash, enabled: enabled, placement: .over)
            .overlay {
                if configuration.isPressed, enabled {
                    RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                        .fill(Theme.wellShade.opacity(0.5))
                }
            }
            .heedFocusRing(focused, radius: Theme.Radius.control)
            .opacity(enabled ? 1 : 0.45)
    }

    /// The wash over the button's own fill: dark on the light primary, light on the others.
    private var wash: Color {
        switch kind {
        case .primary: Theme.primaryText.opacity(0.14)
        case .blue, .green: Theme.onAccent.opacity(0.14)
        case .secondary, .quiet: Theme.fg.opacity(0.09)
        }
    }

    private var foreground: Color {
        switch kind {
        case .primary: Theme.primaryText
        case .secondary: Theme.fg
        case .quiet: Theme.fg2
        case .blue, .green: Theme.onAccent
        }
    }

    private var fill: Color {
        switch kind {
        case .primary: Theme.primaryBottom
        case .secondary: Theme.raised
        case .quiet: .clear
        case .blue: Theme.busy
        case .green: Theme.done
        }
    }
}

extension View {
    /// A label drawn as one of the button set's buttons, for the places a click is wired by `tap` or `clickRuns` rather
    /// than a `Button` (the inspector's cards sit inside a clickable card).
    func calmButtonLabel(
        _ kind: CalmButtonStyle.Kind = .secondary, small: Bool = false, height: CGFloat? = nil
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
        return font(Theme.ui(small ? 12 : 12.5, weight: .medium))
            .foregroundStyle(kind == .primary ? Theme.primaryText : Theme.fg)
            .padding(.horizontal, small ? 11 : 13)
            .frame(height: height ?? (small ? 26 : 30))
            .background { if kind == .primary { PrimaryFill() } else { shape.fill(Theme.raised2) } }
            .overlay { if kind != .primary { shape.strokeBorder(Theme.hairline2, lineWidth: 1) } }
            .contentShape(Rectangle())
            .fixedSize()
            .heedHover(radius: Theme.Radius.control, placement: .over)
    }
}

extension ButtonStyle where Self == CalmButtonStyle {
    static func calm(_ kind: CalmButtonStyle.Kind = .secondary, small: Bool = false) -> CalmButtonStyle {
        CalmButtonStyle(kind: kind, small: small)
    }
}

/// The mode pill on the status card: the mode's name on its own colour.
struct ModePill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(Theme.mono(11, weight: .bold))
            .tracking(0.5)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 11)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(color))
    }
}

/// The top bar's single signal, "Needs you", as two joined segments: violet for asking, amber for blocked, each a glyph
/// and a count. The whole pill is one button; it opens the list it counts.
struct NeedsYouPillView: View {
    let pill: NeedsYouPill
    var compact = false
    let run: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(pill.parts.enumerated()), id: \.offset) { _, part in
                let tint = part.kind == .asking ? Theme.ask : Theme.block
                HStack(spacing: 6) {
                    StateGlyph(state: part.kind == .asking ? .asking : .blocked, size: 11)
                    Text(compact ? "\(part.count)" : part.text)
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(tint.opacity(0.13))
            }
        }
        .font(Theme.ui(12.5, weight: .semibold))
        .lineLimit(1)
        .fixedSize()
        .clipShape(Capsule())
        .contentShape(Capsule())
        .tap(run)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pill.label)
        .accessibilityAddTraits(.isButton)
    }
}

extension AppView {
    /// The views that lay their own sections on the canvas, rather than being one section holding the view.
    var drawsItsOwnSections: Bool {
        switch self {
        case .goals, .recall: true
        case .history, .ledger, .mindmap, .standup, .telemetry, .audit, .log, .dashboard: true
        default: false
        }
    }
}

/// A view's own tabs as a segmented control: each with a quiet count and its key (which F shows).
struct CalmTabs: View {
    struct Tab: Identifiable {
        let id: String
        let title: String
        var count = 0
        var key: String?
        var help: String?
    }

    let tabs: [Tab]
    let active: String
    let select: (String) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs) { tab in
                let on = tab.id == active
                HStack(spacing: 6) {
                    Text(tab.title)
                    if tab.count > 0 { Text("\(tab.count)").font(Theme.ui(12.5)).foregroundStyle(Theme.fg4) }
                    if let key = tab.key { KeyCap(text: key) }
                }
                .font(Theme.ui(12.5, weight: on ? .semibold : .regular))
                .foregroundStyle(on ? Theme.fg : Theme.fg3)
                .padding(.horizontal, 13).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? Theme.raised2 : .clear))
                .contentShape(Rectangle())
                .axID("pane-tab-\(tab.id)")
                .tap { select(tab.id) }
                .help(tab.help ?? tab.title)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
        .fixedSize()
    }
}

/// A choice under a list's title, `Group status ⌄`: its label quiet, its value bold, opening a menu of the choices. In
/// shots, which draw no AppKit views, the pill alone.
struct CalmMenuPill<Items: View>: View {
    let label: String
    let value: String
    @ViewBuilder let items: () -> Items

    var body: some View {
        if ShotMode.active {
            pill
        } else {
            // The button style keeps the whole label ("Group status" and the chevron after it); the borderless menu
            // style flattens it to its first text and image.
            Menu { items() } label: { pill }
                .menuStyle(.button).buttonStyle(HoverButtonStyle(radius: 8)).menuIndicator(.hidden).fixedSize()
        }
    }

    private var pill: some View {
        HStack(spacing: 5) {
            Text(label).foregroundStyle(Theme.fg3)
            Text(value).foregroundStyle(Theme.fg).fontWeight(.semibold)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).foregroundStyle(Theme.fg3)
        }
        .font(Theme.ui(12.5))
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
        .contentShape(Rectangle())
        .fixedSize()
    }
}
