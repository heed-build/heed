import HeedCore
import SwiftUI

// The calm design's shared pieces (design/calm): a section on the canvas, a sunken well inside it, rows, group
// headers, chips, a segmented control, a field and the button set. Views compose these instead of drawing their own
// rounded rectangles, so a screen is made of the same fourteen things.

extension View {
    /// A rounded section on the canvas: the section fill, a hairline edge and nothing else (no divider, no shadow).
    /// `focused` draws the one quiet focus ring; `ring` colours it (INSERT's green).
    func section(focused: Bool = false, ring: Color = Theme.fg4) -> some View {
        modifier(SectionSurface(focused: focused, ring: ring))
    }

    /// A well sunk into a section: darker than it, with an inner shadow, for what is a list of cards (a session's PRs).
    func sunkenWell() -> some View { modifier(SunkenWell()) }

    /// A list row: selected rows take the selected fill, rows under the pointer a lighter one, all rounded 10.
    func calmRow(selected: Bool = false) -> some View { modifier(CalmRow(selected: selected)) }
}

private struct SectionSurface: ViewModifier {
    let focused: Bool
    let ring: Color

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous)
        content
            .background(Theme.section)
            .clipShape(shape)
            .overlay(shape.strokeBorder(focused ? ring : Theme.hairline, lineWidth: focused ? 1.5 : 1))
            .allowsHitTesting(true)
    }
}

private struct SunkenWell: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        content
            .padding(8)
            .background(Theme.canvas.opacity(0.7))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
            .overlay(shape.strokeBorder(Color.black.opacity(0.35), lineWidth: 3).blur(radius: 3).clipShape(shape))
    }
}

private struct CalmRow: ViewModifier {
    let selected: Bool
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Theme.selected : hovering ? Theme.raised : .clear)
            )
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .pointerStyle(.link)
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
struct CalmGroupHeader: View {
    enum Tone { case plain, warn, bad }

    let title: String
    var count: Int?
    var tone = Tone.plain

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(Theme.ui(12, weight: .medium)).foregroundStyle(color)
            if let count { Text("\(count)").font(Theme.ui(12)).foregroundStyle(Theme.fg4) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private var color: Color {
        switch tone {
        case .plain: Theme.fg3
        case .warn: Theme.block
        case .bad: Theme.err
        }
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

/// A filter or search field's frame: a glyph and its content on a raised fill, with a ring while it takes input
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
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(ring ?? Theme.hairline, lineWidth: ring == nil ? 1 : 1.5)
        )
    }
}

/// The button set. One primary per section; `blue` and `green` are the two PR actions (make it green, get it merged).
struct CalmButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, quiet, blue, green }

    var kind = Kind.secondary
    var small = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(small ? 12 : 12.5, weight: kind == .secondary || kind == .quiet ? .medium : .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, small ? 11 : 13)
            .frame(height: small ? 26 : 30)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).fill(fill))
            .overlay {
                if kind == .secondary {
                    RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                        .strokeBorder(Theme.hairline2, lineWidth: 1)
                }
            }
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.75 : 1)
            .contentShape(Rectangle())
            .pointerStyle(enabled ? .link : nil)
    }

    private var foreground: Color {
        switch kind {
        case .primary: Theme.ink
        case .secondary: Theme.fg
        case .quiet: Theme.fg2
        case .blue, .green: Color(dark: 0x08150E, light: 0x08150E)
        }
    }

    private var fill: Color {
        switch kind {
        case .primary: Theme.inverse
        case .secondary: Theme.raised
        case .quiet: .clear
        case .blue: Theme.busy
        case .green: Theme.done
        }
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

/// The top bar's single signal: what is waiting for you. Amber capsule, a blocked diamond, counts in words.
struct NeedsYouPillView: View {
    let pill: NeedsYouPill
    var compact = false
    let run: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            StateGlyph(state: .blocked, size: 11)
            ForEach(Array(pill.parts.enumerated()), id: \.offset) { index, part in
                if index > 0 { Text("·").foregroundStyle(Theme.block.opacity(0.6)) }
                Text(compact ? "\(part.count)" : part.text)
            }
        }
        .font(Theme.ui(12.5, weight: .semibold))
        .foregroundStyle(Theme.block)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 13)
        .padding(.vertical, 5)
        .background(Capsule().fill(Theme.block.opacity(0.09)))
        .contentShape(Capsule())
        .tap(run)
        .accessibilityLabel(pill.text())
        .accessibilityAddTraits(.isButton)
    }
}

extension AppView {
    /// The views that lay their own sections on the canvas, rather than being one section holding the view.
    var drawsItsOwnSections: Bool {
        switch self {
        case .goals, .autopilot, .autopilotWhere, .autopilotDone, .watch, .dashboard: true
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
