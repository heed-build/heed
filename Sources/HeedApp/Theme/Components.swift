import HeedCore
import SwiftUI

/// The state glyph: a different shape per state, so it reads without color. Guessed states get a dotted ring.
struct StateGlyph: View {
    let state: AgentState
    var guessed = false
    var size: CGFloat = 12

    var body: some View {
        ZStack {
            shape
            if guessed {
                Circle()
                    .stroke(Theme.fg3, style: StrokeStyle(lineWidth: 1, dash: [1, 2]))
                    .frame(width: size + 6, height: size + 6)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(guessed ? "\(state.rawValue) (guessed)" : state.rawValue)
    }

    @ViewBuilder private var shape: some View {
        switch state {
        case .working:
            WorkingGlyphView(size: size)
        case .idle:
            Circle().strokeBorder(Theme.fg3, lineWidth: 1.5)
        case .blocked:
            // A raised hand: it waits for you (a permission is open in its prompt). The same hand everywhere.
            WaitingGlyph(symbol: "hand.raised.fill", tint: Theme.block, size: size)
        case .asking:
            // A question: it asks you something. A mark, where blocked has a hand.
            WaitingGlyph(symbol: nil, tint: Theme.ask, size: size)
        case .done:
            Circle().fill(Theme.done)
                .overlay(Image(systemName: "checkmark").font(.system(size: size * 0.55, weight: .heavy))
                    .foregroundStyle(Theme.ink))
        case .limited:
            Circle().strokeBorder(Theme.block, style: StrokeStyle(lineWidth: 1.5, dash: [2, 2]))
        case .exited:
            RoundedRectangle(cornerRadius: 2).strokeBorder(Theme.fg2, lineWidth: 1.5)
        }
    }
}

/// What waits on you, drawn in two tones: a soft disc that fades from a lit top to a deeper foot, a hairline ring in
/// the
/// tint, and the mark (a question mark, or a hand) in the tint itself, so it reads as one glyph at 12 pt and at 2x.
/// Asking is the question mark and blocked the hand; the shapes differ as well as the colours.
struct WaitingGlyph: View {
    /// The SF Symbol for the mark; nil draws the question mark as text.
    let symbol: String?
    let tint: Color
    var size: CGFloat = 12

    var body: some View {
        let disc = size + 6
        ZStack {
            Circle().fill(LinearGradient(
                colors: [tint.opacity(0.36), tint.opacity(0.14)], startPoint: .top, endPoint: .bottom
            ))
            Circle().strokeBorder(tint.opacity(0.7), lineWidth: 0.75)
            Circle().strokeBorder(
                LinearGradient(colors: [.white.opacity(0.28), .clear], startPoint: .top, endPoint: .center),
                lineWidth: 0.75
            ).padding(0.75)
            mark
        }
        .frame(width: disc, height: disc)
        .frame(width: size, height: size)
    }

    @ViewBuilder private var mark: some View {
        let ink = LinearGradient(colors: [tint, tint.opacity(0.78)], startPoint: .top, endPoint: .bottom)
        if let symbol {
            Image(systemName: symbol).font(.system(size: size * 0.7, weight: .semibold)).foregroundStyle(ink)
        } else {
            Text("?").font(Theme.ui(size * 0.82, weight: .heavy)).foregroundStyle(ink)
        }
    }
}

/// Whether key caps draw. Hidden in the ordinary chrome, revealed while HINT is on (every action's key beside it, in
/// HINT's teal), and always drawn where the keys are the point: dialogs, menus, the `?` overlay, the tutor. This one
/// value is the whole switch: `KeyCap` and `KeyHint` read it, so no view decides for itself. Outside the main window
/// (Settings and the like) it stays `.always`.
enum KeyVisibility: Equatable {
    case hidden, revealed, always

    /// What the main window's chrome shows in `mode`: keys only while HINT is on.
    static func chrome(in mode: Mode) -> KeyVisibility { mode == .hint ? .revealed : .hidden }
}

private struct KeyVisibilityKey: EnvironmentKey {
    static let defaultValue = KeyVisibility.always
}

extension EnvironmentValues {
    var keyVisibility: KeyVisibility {
        get { self[KeyVisibilityKey.self] }
        set { self[KeyVisibilityKey.self] = newValue }
    }
}

private struct HintTypedKey: EnvironmentKey {
    static let defaultValue = ""
}

extension EnvironmentValues {
    /// The keys typed so far in HINT: a revealed cap that starts with them shows the rest in full, the others dim.
    var hintTyped: String {
        get { self[HintTypedKey.self] }
        set { self[HintTypedKey.self] = newValue }
    }
}

/// A HINT label with the keys typed so far: the typed letters fade and what is left reads in full. The one place that
/// does it, for key caps, the badge on a row and a session's id.
struct HintTypedText: View {
    let label: String
    let typed: String
    /// The typed letters' colour: HINT's own, faded, unless the label sits on a HINT fill.
    var faded: Color = Theme.hint.opacity(0.45)

    var body: some View {
        if !typed.isEmpty, label.hasPrefix(typed), label.count > typed.count {
            Text(typed).foregroundColor(faded) + Text(String(label.dropFirst(typed.count))).bold()
        } else {
            Text(label)
        }
    }
}

/// A key cap: `gp`, `⌃w v`, `?`. Draws nothing while keys are hidden (`KeyVisibility`); `always` is for the few
/// places that must show it whatever the window is doing (a tooltip-like legend, the keymap itself).
struct KeyCap: View {
    let text: String
    var always = false
    @Environment(\.keyVisibility) private var visibility
    @Environment(\.hintTyped) private var typed

    private var revealed: some View { HintTypedText(label: text, typed: typed) }

    var body: some View {
        let shown = always ? KeyVisibility.always : visibility
        switch shown {
        case .hidden:
            EmptyView()
        case .revealed:
            revealed
                .font(Theme.mono(11))
                .foregroundStyle(Theme.hint)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.chip - 1).fill(Theme.hint.opacity(0.09)))
                .opacity(typed.isEmpty || text.hasPrefix(typed) ? 1 : 0.35)
                .fixedSize()
        case .always:
            Text(text)
                .font(Theme.mono(10.5))
                .foregroundStyle(Theme.fg2)
                .padding(.horizontal, 5)
                .background(RoundedRectangle(cornerRadius: 4).fill(Theme.keyCap))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.keyCapBorder))
                .fixedSize()
        }
    }
}

/// A key hint you can click: the key cap and what it does. A click runs what the key runs, by the key's path: the
/// command through `AppModel.perform`, or for a dialog that reads its keys itself (`⎋`), the keys pressed. The pointer
/// and a faint highlight say it is clickable; the tooltip names the command.
struct KeyHint<Label: View>: View {
    enum Action {
        case command(CommandInvocation)
        case keys([KeyStroke])
    }

    @Environment(AppModel.self) private var model
    private let action: Action
    private let key: String?
    private let scope: String?
    private let spacing: CGFloat
    private let alignment: VerticalAlignment
    private let capWidth: CGFloat?
    private let label: Label
    @Environment(\.keyVisibility) private var visibility

    /// `command` with `arguments`, acting on `target` (else on what the cursor is on, as the key does). The cap shows
    /// `key`, else the command's key as bound, in `scope`'s bindings first (`pr`, `ledger`).
    init(
        _ command: String, _ arguments: [String] = [], target: CommandTarget? = nil, count: Int? = nil,
        key: String? = nil, scope: String? = nil, spacing: CGFloat = 6, alignment: VerticalAlignment = .center,
        capWidth: CGFloat? = nil, @ViewBuilder label: () -> Label
    ) {
        action = .command(CommandInvocation(name: command, arguments: arguments, count: count, target: target))
        self.key = key
        self.scope = scope
        self.spacing = spacing
        self.alignment = alignment
        self.capWidth = capWidth
        self.label = label()
    }

    /// Keys pressed, in notation (`<Esc>`), for what is not a command.
    init(keys notation: String, spacing: CGFloat = 6, @ViewBuilder label: () -> Label) {
        let strokes = (try? KeyNotation.parse(notation)) ?? []
        action = .keys(strokes)
        key = KeyCapText.of(strokes)
        scope = nil
        self.spacing = spacing
        alignment = .center
        capWidth = nil
        self.label = label()
    }

    var body: some View {
        HStack(alignment: alignment, spacing: spacing) {
            if visibility != .hidden { KeyCap(text: cap).frame(minWidth: capWidth) }
            label
        }
        .clickable()
        // hover-exempt: wears `clickable` just above: the shared affordance
        .onTapGesture { run() }
        .help(help)
    }

    private var cap: String {
        if let key { return key }
        guard case let .command(invocation) = action else { return "" }
        return scope.map { model.keyText(for: invocation.name, in: $0) } ?? model.keyText(for: invocation.name)
    }

    private var help: String {
        switch action {
        case let .command(invocation): Clicks.help(invocation)
        case let .keys(strokes): "Press \(KeyCapText.of(strokes))"
        }
    }

    private func run() {
        switch action {
        case let .command(invocation): model.clickHint(invocation)
        case let .keys(strokes): model.press(strokes)
        }
    }
}

extension KeyHint where Label == HintText {
    /// The usual hint: a key cap and a few quiet words.
    init(
        _ command: String, _ arguments: [String] = [], target: CommandTarget? = nil, count: Int? = nil,
        key: String? = nil, scope: String? = nil, spacing: CGFloat = 6, capWidth: CGFloat? = nil, label: String,
        color: Color = Theme.fg3, font: Font = Theme.ui(12)
    ) {
        self.init(
            command, arguments, target: target, count: count, key: key, scope: scope, spacing: spacing,
            capWidth: capWidth
        ) { HintText(text: label, color: color, font: font) }
    }

    init(
        keys notation: String, spacing: CGFloat = 6, label: String, color: Color = Theme.fg3, font: Font = Theme.ui(12)
    ) {
        self.init(keys: notation, spacing: spacing) { HintText(text: label, color: color, font: font) }
    }
}

extension View {
    /// A click runs `invocation` as its key would (see `KeyHint`): the pointer says it is clickable, the tooltip names
    /// the command. Nil: an ordinary view, not clickable.
    @ViewBuilder func clickRuns(_ invocation: CommandInvocation?) -> some View {
        if let invocation { modifier(ClickRuns(invocation: invocation)) } else { self }
    }
}

private struct ClickRuns: ViewModifier {
    @Environment(AppModel.self) private var model
    let invocation: CommandInvocation

    func body(content: Content) -> some View {
        content
            .clickable()
            // hover-exempt: wears `clickable` just above: the shared affordance
            .onTapGesture { model.clickHint(invocation) }
            .help(Clicks.help(invocation))
    }
}

extension View {
    /// Says a view is clickable: the pointing hand, and a faint highlight under it while hovered.
    func clickable() -> some View { modifier(Clickable()) }
}

extension View {
    /// A click target: runs `action` on a tap, and says it can with the pointing hand and a faint wash under the
    /// pointer. Use it where `.onTapGesture` would stand for a button, a row or a chip; not on a backdrop or a field.
    /// `hover: false` keeps the hand and drops the wash, for a row that draws its own hover; `enabled: false` is
    /// inert (no hand, no wash, no action) and the caller dims it.
    func tap(radius: CGFloat = 4, hover: Bool = true, enabled: Bool = true, _ action: @escaping () -> Void)
        -> some View
    {
        modifier(Tappable(action: action, radius: radius, hover: hover, enabled: enabled))
    }

    /// A list row: a strong fill while it is the selected one, a lighter one under the pointer, and the pointing
    /// hand, so a row reads as something to click before it is clicked.
    func rowHover(selected: Bool) -> some View { modifier(RowHover(selected: selected)) }
}

/// A button with no chrome of its own that still reads as one: the shared hover wash, dimmed while pressed or
/// disabled, and the pointing hand. Every glyph button, close x and menu trigger uses it (`heedHover`).
struct HoverButtonStyle: ButtonStyle {
    var radius: CGFloat = 5

    func makeBody(configuration: Configuration) -> some View {
        Dimmed(configuration: configuration, radius: radius)
    }

    private struct Dimmed: View {
        let configuration: ButtonStyleConfiguration
        let radius: CGFloat
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .heedHover(radius: radius)
                .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.6 : 1)
        }
    }
}

private struct Tappable: ViewModifier {
    let action: () -> Void
    var radius: CGFloat
    var hover: Bool
    var enabled: Bool

    func body(content: Content) -> some View {
        if hover {
            // hover-exempt: inside `tap`, the shared affordance itself
            content.heedHover(radius: radius, enabled: enabled).onTapGesture { if enabled { action() } }
        } else {
            content.contentShape(Rectangle()).pointerStyle(enabled ? .link : nil)
                // hover-exempt: inside `tap`, the shared affordance itself
                .onTapGesture { if enabled { action() } }
        }
    }
}

private struct RowHover: ViewModifier {
    let selected: Bool
    func body(content: Content) -> some View {
        content
            .heedSelected(selected, radius: 6)
            .heedHover(radius: 6)
    }
}

private struct Clickable: ViewModifier {
    func body(content: Content) -> some View { content.heedHover(radius: 5, outset: 3) }
}

/// A form's note on one field, drawn under that field: what is wrong (red), what is being checked, or that it is fine.
/// Every form shows its validation this way, never in the status bar (`FieldNote`, `FormChecks`).
struct FieldNoteView: View {
    let note: FieldNote?

    var body: some View {
        if let note {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Image(systemName: icon(note.tone)).font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(color(note.tone))
                Text(note.text).font(Theme.ui(11.5))
                    .foregroundStyle(note.tone == .problem ? Theme.err : Theme.fg3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func icon(_ tone: FieldNote.Tone) -> String {
        switch tone {
        case .problem: "exclamationmark.circle.fill"
        case .checking: "ellipsis.circle"
        case .fine: "checkmark.circle"
        }
    }

    private func color(_ tone: FieldNote.Tone) -> Color {
        switch tone {
        case .problem: Theme.err
        case .checking: Theme.fg3
        case .fine: Theme.done
        }
    }
}

/// A form's confirm hint (`⌘↩ create`), greyed while a field note blocks it, with the reason on hover. A click still
/// presses the keys, so what is missing shows under its field.
struct ConfirmHint: View {
    @Environment(AppModel.self) private var model
    let keys: String
    let label: String
    let blocking: FieldNote?

    var body: some View {
        let strokes = (try? KeyNotation.parse(keys)) ?? []
        HStack(spacing: 6) {
            KeyCap(text: KeyCapText.of(strokes), always: true)
            HintText(text: label, color: blocking == nil ? Theme.fg : Theme.fg3)
        }
        .opacity(blocking == nil ? 1 : 0.5)
        .clickable()
        // hover-exempt: wears `clickable` just above: the shared affordance
        .onTapGesture { model.press(strokes) }
        .help(blocking.map { "Not yet: \($0.text)" } ?? "Press \(KeyCapText.of(strokes))")
        .accessibilityAddTraits(.isButton)
    }
}

/// A key hint's words.
struct HintText: View {
    let text: String
    var color: Color = Theme.fg3
    var font: Font = Theme.ui(12)

    var body: some View {
        // Whole, never wrapped or cut: a row of hints wraps between them instead.
        Text(text).font(font).foregroundStyle(color).fixedSize()
    }
}

/// A repo chip: org avatar tile plus repo name, in the org's color.
struct RepoChip: View {
    let repo: Repo
    /// A filter whose matches in the name are highlighted.
    var highlight = ""

    var body: some View {
        HStack(spacing: 5) {
            OrgTile(org: repo.org, color: repo.color, size: 12)
            Highlighted(text: repo.name, query: highlight, mark: Theme.fg).font(Theme.mono(10.5)).lineLimit(1)
                .truncationMode(.middle)
        }
        .foregroundStyle(repo.color.foreground)
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(RoundedRectangle(cornerRadius: 4).fill(repo.color.background))
    }
}

/// A chat's mark: a speech bubble, where a session in a repo would show its repo.
struct ChatGlyph: View {
    var size: CGFloat = 11

    var body: some View {
        Image(systemName: "bubble.left").font(.system(size: size)).foregroundStyle(Theme.fg2)
            .accessibilityLabel("chat")
    }
}

/// A chat's folder, in a neutral chip: `scratch`, or the folder you picked (`~/Downloads`).
struct ChatFolderChip: View {
    let chat: ChatFolder

    var body: some View {
        Text(chat.kind == .scratch ? "scratch" : Paths.tilde(chat.path))
            .font(Theme.mono(10.5)).lineLimit(1).truncationMode(.middle)
            .foregroundStyle(Theme.fg2)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line))
            .help(chat.path)
    }
}

/// "chat" where a history row or detail would show a repo: the glyph and the word.
struct ChatKindChip: View {
    var body: some View {
        HStack(spacing: 4) {
            ChatGlyph(size: 10)
            Text("chat").font(Theme.mono(10.5))
        }
        .foregroundStyle(Theme.fg2)
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(RoundedRectangle(cornerRadius: 4).fill(Theme.chip))
    }
}

/// Where something runs: `@devbox` in the host's colour, or a quiet "local" (local is the unmarked default).
struct HostChip: View {
    let location: Location
    /// `[hosts.x] color`.
    var color: String?

    var body: some View {
        if let host = location.hostName {
            let palette = HostPalette.color(for: host, configured: color)
            Text("@\(host)").font(Theme.mono(10.5)).lineLimit(1)
                .foregroundStyle(palette.foreground)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 4).fill(palette.background))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.swatch.opacity(0.45)))
        } else {
            Text("local").font(Theme.mono(10.5)).foregroundStyle(Theme.fg3)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line))
        }
    }
}

/// Whether heed manages a worktree on a host: registered, discovered (found, never touched), stale, missing.
struct RegistrationChip: View {
    let registration: WorktreeRegistration

    var body: some View {
        Text(registration.rawValue).font(Theme.mono(10.5))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(color.opacity(0.5)))
    }

    private var color: Color {
        switch registration {
        case .registered: Theme.done
        case .discovered: Theme.busy
        case .stale, .missing: Theme.fg3
        }
    }
}

/// Text with a filter's matches marked: bold and in `mark`, so the eye finds why a row is there.
struct Highlighted: View {
    let text: String
    let query: String
    var mark: Color = Theme.block

    var body: some View { Self.text(text, query: query, mark: mark) }

    /// As `Text`, so it joins other text. `base` colours what did not match; nil leaves it to the surrounding style.
    static func text(_ text: String, query: String, mark: Color = Theme.block, base: Color? = nil) -> Text {
        var attributed = AttributedString(text)
        if let base { attributed.foregroundColor = base }
        for range in FilterQuery.ranges(query, in: text) {
            guard let lower = AttributedString.Index(range.lowerBound, within: attributed),
                  let upper = AttributedString.Index(range.upperBound, within: attributed)
            else { continue }
            attributed[lower ..< upper].foregroundColor = mark
            attributed[lower ..< upper].inlinePresentationIntent = .stronglyEmphasized
        }
        return Text(attributed)
    }
}

/// A worktree's path, small: its root dimmed, the part below it (what filters match) brighter and highlighted.
struct WorktreePath: View {
    let path: String
    let roots: [String]
    var query = ""

    var body: some View {
        let split = Paths.split(path, roots: roots)
        let root = Text(split.root).foregroundColor(Theme.fg3)
        let relative = Highlighted.text(split.relative, query: query, base: Theme.fg2)
        return Text("\(root)\(relative)")
            .font(Theme.mono(11))
            .lineLimit(1)
            .truncationMode(.head)
    }
}

/// One tab of a strip, as the title bar's views draw theirs: its name (bold when it is the one shown), a count in the
/// block colour, and its key. Dimmed, the name is quiet: a tab with nothing to show under a filter.
struct TabLabel: View {
    let title: String
    let active: Bool
    var count: String?
    var key: String?
    var dimmed = false
    @Environment(\.keyVisibility) private var visibility

    var body: some View {
        HStack(spacing: 6) {
            Text(title).foregroundStyle(dimmed ? Theme.fg3 : active ? Theme.fg : Theme.fg2)
            if let count { Text(count).foregroundStyle(Theme.block) }
            if let key { KeyCap(text: key) }
        }
        .font(Theme.ui(12.5, weight: active ? .semibold : .regular))
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, key == nil || visibility == .hidden ? 7 : 10)
        .padding(.vertical, 4)
        .heedSelected(active, radius: 6)
        .contentShape(Rectangle())
    }
}

/// Section header: small caps, tracked.
struct SectionHeader: View {
    let title: String
    var tint = Theme.fg3

    var body: some View {
        Text(title.uppercased())
            .font(Theme.ui(10.5, weight: .semibold))
            .tracking(0.7)
            .foregroundStyle(tint)
    }
}

/// An org's avatar (cached from github.com), or its first letter on its color while there is none.
struct OrgTile: View {
    let org: String
    let color: OrgPalette
    var size: CGFloat = 12

    var body: some View {
        if let image = Avatars.shared.image(for: org) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size / 4))
        } else {
            Text(String(org.prefix(1)))
                .font(.system(size: size * 0.66, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size / 4).fill(color.foreground))
        }
    }
}

/// A goal's score, 0–10, as a ring filled that far with the number in it; "–" in a quiet ring until something scored
/// it. The colour says where it stands (under 5, under 7, 7 and up) and the number says it in words too.
struct ScoreRing: View {
    let score: Double?
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            Circle().stroke(Theme.line, lineWidth: 2.5)
            if let score {
                Circle().trim(from: 0, to: min(max(score / 10, 0), 1))
                    .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            } else {
                Circle().stroke(Theme.fg3, style: StrokeStyle(lineWidth: 1.5, dash: [2, 3]))
            }
            Text(score.map { String(format: "%.1f", $0) } ?? "–")
                .font(Theme.mono(size * 0.32, weight: .semibold))
                .foregroundStyle(score == nil ? Theme.fg3 : tint)
        }
        .frame(width: size, height: size)
        .accessibilityLabel(score.map { "score \(String(format: "%.1f", $0)) of 10" } ?? "no score yet")
        .help(score == nil ? "No score yet: reviewers score a goal once they have looked at it" : "Score out of 10")
    }

    private var tint: Color {
        guard let score else { return Theme.fg3 }
        return score >= 7 ? Theme.done : score >= 5 ? Theme.block : Theme.err
    }
}

// MARK: Graph

/// An edge of a `GraphCanvas`: from one card's right edge to another's left, as a smooth curve.
struct GraphEdge: Hashable {
    var from: CGPoint
    var to: CGPoint
    var color: Color
    var dashed = false
}

/// Cards placed at fixed frames with curved edges between them, drawn on a Canvas under the cards. The layout is the
/// caller's (a pure function in HeedCore), so the same graph always draws the same; the cards are ordinary views, so
/// clicks, hints and menus work on them as anywhere.
struct GraphCanvas<Node: Identifiable, Card: View>: View {
    let size: CGSize
    let edges: [GraphEdge]
    let nodes: [Node]
    let frame: (Node) -> CGRect
    @ViewBuilder let card: (Node) -> Card

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                for edge in edges {
                    var path = Path()
                    path.move(to: edge.from)
                    let bend = max((edge.to.x - edge.from.x) / 2, 12)
                    path.addCurve(
                        to: edge.to,
                        control1: CGPoint(x: edge.from.x + bend, y: edge.from.y),
                        control2: CGPoint(x: edge.to.x - bend, y: edge.to.y)
                    )
                    context.stroke(
                        path, with: .color(edge.color),
                        style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: edge.dashed ? [3, 3] : [])
                    )
                }
            }
            .frame(width: size.width, height: size.height)
            ForEach(nodes) { node in
                let rect = frame(node)
                card(node)
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// A chip that opens a list (a model, an effort, an agent): a raised fill, a border a step stronger than a choice
/// chip's, and a chevron after a hairline, so it reads as a dropdown. `large` is Start work's field chip, `small` the
/// inline chip of goal plans and swarms. The look only: `DropdownMenu` puts it on a menu.
struct DropdownChip: View {
    enum Size { case large, small }

    let text: String
    var detail: String?
    var size = Size.large
    var focused = false

    var body: some View {
        let large = size == .large
        HStack(spacing: large ? 8 : 5) {
            HStack(spacing: 6) {
                Text(text).font(Theme.mono(large ? 12.5 : 11.5)).lineLimit(1).fixedSize()
                if let detail { Text(detail).font(Theme.mono(10.5)).foregroundStyle(Theme.fg3) }
            }
            Theme.keyCapBorder.frame(width: 1, height: large ? 14 : 10)
            Image(systemName: "chevron.down").font(.system(size: large ? 9 : 7.5, weight: .semibold))
                .foregroundStyle(Theme.fg2)
        }
        .foregroundStyle(Theme.fg)
        .padding(.leading, large ? 12 : 7).padding(.trailing, large ? 9 : 6)
        .padding(.vertical, large ? 7 : 2)
        .background(RoundedRectangle(cornerRadius: large ? 6 : 4).fill(large ? Theme.bg3 : Theme.chip))
        .overlay(RoundedRectangle(cornerRadius: large ? 6 : 4).strokeBorder(
            focused ? Theme.fg : Theme.keyCapBorder, lineWidth: focused ? 1.5 : 1
        ))
        .contentShape(Rectangle())
    }
}

/// A `DropdownChip` that opens `items` on a click; in shots, which draw no AppKit views, the chip alone.
struct DropdownMenu<Items: View>: View {
    let chip: DropdownChip
    @ViewBuilder let items: () -> Items

    init(
        _ text: String, detail: String? = nil, size: DropdownChip.Size = .large, focused: Bool = false,
        @ViewBuilder items: @escaping () -> Items
    ) {
        chip = DropdownChip(text: text, detail: detail, size: size, focused: focused)
        self.items = items
    }

    var body: some View {
        if ShotMode.active {
            chip
        } else {
            Menu { items() } label: { chip }
                .menuStyle(.button).buttonStyle(HoverButtonStyle(radius: 7)).menuIndicator(.hidden).fixedSize()
        }
    }
}

/// Typed text with its cursor where it is (`EditableText`): a block over the character after the cursor (a space past
/// the end of a line), the selection tinted. Every text heed types through the key router draws with this, so the
/// cursor looks the same in Start work's prompt, the command line, a filter and a picker.
struct CaretText: View {
    let input: EditableText
    /// Draw the cursor (the field is being typed in).
    var active = true
    var color: Color = Theme.fg
    var caret: Color = Theme.fg

    var body: some View { Text(Self.attributed(input, active: active, color: color, caret: caret)) }

    static func attributed(_ input: EditableText, active: Bool, color: Color, caret: Color) -> AttributedString {
        var out = AttributedString()
        let characters = Array(input.text)
        let selection = active ? input.selection : nil
        func piece(_ text: String, background: Color? = nil, foreground: Color? = nil) {
            var run = AttributedString(text)
            run.foregroundColor = foreground ?? color
            if let background { run.backgroundColor = background }
            out += run
        }
        for (offset, character) in characters.enumerated() {
            if active, selection == nil, offset == input.cursor {
                if character == "\n" {
                    piece(" ", background: caret)
                    piece("\n")
                } else {
                    piece(String(character), background: caret, foreground: Theme.bg)
                }
            } else if let selection, selection.contains(offset) {
                piece(String(character), background: caret.opacity(0.35))
            } else {
                piece(String(character))
            }
        }
        if active, selection == nil, input.cursor >= characters.count { piece(" ", background: caret) }
        return out
    }
}

/// What a piece of work is (`WorkKind`), as a small tinted word: on session rows and Mindmap cards.
struct WorkKindBadge: View {
    let kind: WorkKind

    var body: some View {
        Text(kind.rawValue)
            .font(Theme.mono(9.5, weight: .semibold))
            .foregroundStyle(Theme.kind(kind))
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 3).fill(Theme.kind(kind).opacity(0.14)))
            .fixedSize()
            .help("\(kind.rawValue): K changes it")
    }
}

/// How big a piece of work is (`WorkSize`): three bars, one lit for small, all three for large.
struct SizeBars: View {
    let size: WorkSize

    var body: some View {
        HStack(alignment: .bottom, spacing: 1.5) {
            ForEach(0 ..< 3, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1)
                    .fill(index < size.bars ? Theme.fg2 : Theme.fg3.opacity(0.35))
                    .frame(width: 3, height: 5 + CGFloat(index) * 2.5)
            }
        }
        .fixedSize()
        .help("\(size.rawValue): lines and files changed against the base")
    }
}
