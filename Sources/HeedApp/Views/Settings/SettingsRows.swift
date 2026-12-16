import HeedCore
import SwiftUI

// What every Settings page is made of: sections (a name over a card of rows), rows (label and description on the
// left, the control on the right, the catalog's modified and refused marks on every one), and the controls rows use.

/// Where each section of the page is in the scrolled pane, for the tree's "in view".
struct SectionOffsetsKey: PreferenceKey {
    static let defaultValue: [String: CGFloat] = [:]

    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue()) { $1 }
    }
}

/// The page's title and the line under it; under Only modified, how many of its settings are changed and Reset all,
/// which asks first and then removes their keys from config.toml.
struct SettingsPageHeader: View {
    @Environment(AppModel.self) private var model
    let page: SettingsPage
    var compact = false
    @State private var confirming = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            titles
            Spacer(minLength: 12)
            accessory
        }
    }

    /// What sits at the title's right: Autopilot's tabs, Keys' way into the file.
    @ViewBuilder private var accessory: some View {
        switch page {
        case .pilot: PilotTabs()
        case .keys:
            Button("Open config.toml") { NSWorkspace.shared.open(model.configFile) }
                .buttonStyle(.calm(.secondary, small: true))
        default: EmptyView()
        }
    }

    private var titles: some View {
        let stacked = compact || model.settingsFilter.onlyModified
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 14))
        return layout {
            Text(page.title).font(Theme.ui(CalmType.pageTitle)).fixedSize()
            if model.settingsFilter.onlyModified {
                let changes = SettingsCatalog.changes(on: page, in: model.config, problems: model.configProblems)
                HStack(spacing: 4) {
                    Text(Self.summary(changes) + " · showing only those ·").foregroundStyle(Theme.fg2)
                    Button("Reset all \(changes.count)") { confirming = true }
                        .buttonStyle(.link)
                        .disabled(changes.isEmpty)
                }
                .font(Theme.ui(12.5))
                .confirmationDialog(
                    "Reset \(changes.count) setting\(changes.count == 1 ? "" : "s") on \(page.title)?",
                    isPresented: $confirming
                ) {
                    Button("Reset all \(changes.count)", role: .destructive) {
                        model.unsetConfig(all: SettingsCatalog.resetPaths(changes))
                    }
                } message: {
                    Text(Self.removing(SettingsCatalog.resetPaths(changes)))
                }
            } else {
                Text(page.subtitle).font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 640, alignment: .leading)
            }
        }
    }

    /// `3 modified`, `2 modified · 1 refused`.
    static func summary(_ changes: [SettingState]) -> String {
        let modified = changes.count { $0.isModified }
        let refused = changes.count { !$0.isModified && !$0.problems.isEmpty }
        return refused == 0 ? "\(modified) modified" : "\(modified) modified · \(refused) refused"
    }

    /// What the confirmation says goes: the keys, as config.toml has them.
    static func removing(_ paths: [[String]]) -> String {
        let keys = paths.map(SettingsCatalog.keyText)
        let shown = keys.prefix(8).joined(separator: "\n")
        let more = keys.count > 8 ? "\nand \(keys.count - 8) more" : ""
        return "These keys are removed from config.toml, and heed's defaults apply:\n" + shown + more
    }
}

/// What a line of a card is, for the card: a setting drawn, an advanced one hidden (counted in the card's foot), or
/// anything else (a note, a status, a button row).
enum SettingsLine: Equatable {
    case other, setting, hiddenAdvanced
}

extension ContainerValues {
    @Entry var settingsLine: SettingsLine = .other
}

/// A section of a page: its name, a note under it, then its rows in one well (a hairline between rows), and when
/// Show advanced hides some of them, "2 advanced hidden · Show" at its foot. Under Only modified it keeps only its
/// setting rows, and draws nothing when none is left. `bare` sections hold something else than rows (a list, a
/// status card) and draw no card; under Only modified one shows only while its section holds a change. The tree
/// scrolls to it by name.
struct SettingsCard<Content: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.settingsPage) private var page
    @Environment(\.settingsSearch) private var search
    let title: String
    var note: String?
    var bare = false
    @ViewBuilder let content: Content

    var body: some View {
        // Searching keeps only the matching rows, as Only modified keeps the changed ones.
        let onlyModified = model.settingsFilter.onlyModified || search != nil
        if bare {
            if let search {
                if let page, search.contains(page: page, section: title) { section { content } }
            } else if !onlyModified || isChanged {
                section { content }
            }
        } else {
            Group(subviews: content) { lines in
                let hidden = lines.count(where: { $0.containerValues.settingsLine == .hiddenAdvanced })
                let rows = lines.filter { line in
                    onlyModified ? line.containerValues.settingsLine == .setting
                        : line.containerValues.settingsLine != .hiddenAdvanced
                }
                if !onlyModified || !rows.isEmpty {
                    section {
                        VStack(spacing: 0) {
                            ForEach(rows) { row in
                                if row.id != rows.first?.id { Theme.hairline.frame(height: 1) }
                                row
                            }
                            if hidden > 0 {
                                if !rows.isEmpty { Theme.hairline.frame(height: 1) }
                                AdvancedHiddenNote(count: hidden)
                            }
                        }
                        .settingsCard()
                    }
                }
            }
        }
    }

    /// A bare section holds a change: by its name on the page shown.
    private var isChanged: Bool {
        guard let page else { return false }
        return SettingsCatalog.counts(in: model.config, problems: model.configProblems)
            .isChanged(.section(page, title))
    }

    private func section(@ViewBuilder _ body: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if search != nil {
                SettingsCardTitle(title: title).padding(.leading, 4)
            } else {
                // The group's name, and its note beside it, quiet.
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(title).font(Theme.ui(15, weight: .bold)).foregroundStyle(Theme.fg)
                    if let note { Text(note).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).lineLimit(1) }
                }
                .padding(.bottom, 4)
                .help(note ?? "")
            }
            body().environment(\.settingsCardTitle, title)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .shotRegion(.settingsSection, item: title)
        .id(title)
        .background(GeometryReader { geometry in
            Color.clear.preference(
                key: SectionOffsetsKey.self, value: [title: geometry.frame(in: .named(SettingsView.scrollSpace)).minY]
            )
        })
    }
}

/// A card's foot while Show advanced is off: how many of its rows it hides, and Show (which turns the switch on).
struct AdvancedHiddenNote: View {
    @Environment(AppModel.self) private var model
    let count: Int

    var body: some View {
        HStack(spacing: 4) {
            Text("\(count) advanced hidden ·").foregroundStyle(Theme.fg3)
            Button("Show") { model.settingsFilter.showAdvanced = true }
                .buttonStyle(.link)
                .help("Show advanced settings, on every page (:settings.advanced)")
        }
        .font(Theme.ui(12))
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension EnvironmentValues {
    /// The page Settings shows, for what its cards look up by section.
    @Entry var settingsPage: SettingsPage?
}

extension View {
    /// A row of a card as the card counts it: drawn, or an advanced one Show advanced hides.
    @ViewBuilder func settingsLine(_ visibility: SettingVisibility) -> some View {
        switch visibility {
        case .shown: containerValue(\.settingsLine, .setting)
        case .hiddenAdvanced: Color.clear.frame(width: 0, height: 0).containerValue(\.settingsLine, .hiddenAdvanced)
        case .hidden: EmptyView()
        }
    }
}

/// One setting (or a few shown as one, like a model and its effort): label, description, the control right-aligned.
/// Driven by the catalog: modified is a blue dot beside the name and ↺ at the end (its tooltip says the default); a
/// repo or org that sets it itself has a violet chip; a value config.toml refuses has a red name, the reason and an
/// example. A setting that only means something while another is on is indented, hidden while that one is off, and,
/// when set anyway, dimmed with the reason. The row the keys are on has the one quiet ring.
struct SettingRow<Control: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.settingsSearch) private var search
    let ids: [String]
    var target: SettingTarget = .global
    var label: String?
    var detail: String?
    /// What "Default: …" says; nil: the catalog's default, with `unit` after a number.
    var defaultText: String?
    var unit: String?
    /// The control under the text, as wide as the row (instructions, lists, rules).
    var stacked = false
    /// Off for a row whose key cannot go (a custom agent's command).
    var resettable = true
    /// Indented under the row above although the catalog has no parent for it.
    var indented = false
    @ViewBuilder let control: Control

    init(
        _ id: String, _ more: String..., target: SettingTarget = .global, label: String? = nil, detail: String? = nil,
        defaultText: String? = nil, unit: String? = nil, stacked: Bool = false, resettable: Bool = true,
        indented: Bool = false, @ViewBuilder control: () -> Control
    ) {
        ids = [id] + more
        self.target = target
        self.label = label
        self.detail = detail
        self.defaultText = defaultText
        self.unit = unit
        self.stacked = stacked
        self.resettable = resettable
        self.indented = indented
        self.control = control()
    }

    var body: some View {
        let config = model.config
        let entries = ids.compactMap(SettingsCatalog.entry)
        let modified = entries.filter { SettingsCatalog.isModified($0, at: target, in: config) }
        let problems = entries.flatMap { SettingsCatalog.problems(for: $0, at: target, in: model.configProblems) }
        // Searching draws the rows that matched, advanced or not, and with their parent off (dimmed); the search
        // itself has already kept only the changed ones under Only modified.
        let visibility: SettingVisibility = if let search {
            search.contains(ids, at: target) ? .shown : .hidden
        } else {
            SettingsCatalog.visibility(
                ids, at: target, in: config, problems: model.configProblems, filter: model.settingsFilter
            )
        }
        if visibility == .shown {
            // Under Only modified the parent may not show: nothing is indented under what is not there.
            let indent = !model.settingsFilter.onlyModified && search == nil
                && (indented || SettingsCatalog.parents[ids[0]] != nil)
            let key = SettingsSearchSpot.key(ids[0], target)
            let title = label ?? entries.first?.label ?? ids[0]
            VStack(alignment: .leading, spacing: 8) {
                // Label left, control right; where that does not fit (a narrow window) the control goes under it.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 24) {
                        text(entries, label: title, modified: modified, problems: problems)
                            .frame(minWidth: 150, idealWidth: 150, maxWidth: .infinity, alignment: .leading)
                        if !stacked { control.environment(\.settingsRowID, key).fixedSize() }
                        reset(modified, refused: problems)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        text(entries, label: title, modified: modified, problems: problems)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 24) {
                            if !stacked { control.environment(\.settingsRowID, key).fixedSize() }
                            Spacer(minLength: 0)
                            reset(modified, refused: problems)
                        }
                    }
                }
                if stacked { control.environment(\.settingsRowID, key).padding(.trailing, 28) }
            }
            .padding(.leading, indent ? 22 : 0)
            .padding(.trailing, 0)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(isDimmed ? 0.5 : 1)
            .modifier(SettingsRowRing(key: key))
            .shotRegion(.settingsRow, item: ids[0])
            .settingsSearchRow(ids, target: target)
            .settingsRowMark(key: key, label: title)
            .settingsLine(.shown)
        } else {
            EmptyView().settingsLine(visibility)
        }
    }

    /// Set although its parent is off: shown, but quiet.
    private var isDimmed: Bool { parentOff != nil }

    /// The parent setting's name while it is off.
    private var parentOff: String? {
        guard let parent = SettingsCatalog.parents[ids[0]].flatMap(SettingsCatalog.entry),
              SettingsCatalog.value(parent, in: model.config) == .bool(false)
        else { return nil }
        return parent.label
    }

    /// The sentence under the label: only while a search matched words in it (what the match was).
    private func shownDetail(_ detail: String?) -> String? {
        guard let detail, !detail.isEmpty, let search, !search.ranges(in: detail).isEmpty else { return nil }
        return detail
    }

    private func text(
        _ entries: [SettingsEntry], label: String, modified: [SettingsEntry], problems: [SettingProblem]
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(searchHighlighted(label, search)).font(Theme.ui(14, weight: .semibold))
                    .help(detail ?? entries.first?.detail ?? "")
                    .foregroundStyle(problems.isEmpty ? Theme.fg : Theme.err)
                // Changed from heed's default: the blue dot, and ↺ at the row's end.
                if !modified.isEmpty, problems.isEmpty {
                    Circle().fill(Theme.busy).frame(width: 6, height: 6).help("Changed from heed's default")
                }
                // A repo or org that sets this itself rather than taking the default.
                if !modified.isEmpty, let word = overrideWord { CalmChip(text: word, tint: Theme.ask) }
                // Found by search although its page hides it with Show advanced off.
                if search != nil, entries.allSatisfy({ $0.level == .advanced }) { AdvancedTag() }
            }
            // Found by its key: the key, as config.toml writes it here.
            if let search, let entry = entries.first(where: search.matchesKey), let path = entry.path(at: target) {
                Text(searchHighlighted(SettingsCatalog.keyText(path), search)).font(Theme.mono(11))
                    .foregroundStyle(Theme.fg3)
            }
            // The label says what; the tooltip says why. The sentence shows only where a search found its words in it.
            if let detail = shownDetail(detail ?? entries.first?.detail) {
                Text(searchHighlighted(detail, search)).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            } else if search == nil, let detail = detail ?? entries.first?.detail, !detail.isEmpty {
                // The help under the label: its first sentence, one line; the tooltip has all of it.
                Text(Self.firstSentence(detail)).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).lineLimit(1)
            }
            if let parentOff {
                Text("Unavailable while \(parentOff) is off.").font(Theme.ui(12)).foregroundStyle(Theme.fg4)
            }
            ForEach(problems, id: \.self) { problem in
                Text("config.toml: \(problem.reason). Like \(problem.example)")
                    .font(Theme.ui(12)).foregroundStyle(Theme.err)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }

    /// The text up to its first full stop.
    static func firstSentence(_ text: String) -> String {
        if let end = text.range(of: ". ") { return String(text[..<end.lowerBound]) }
        return text.hasSuffix(".") ? String(text.dropLast()) : text
    }

    /// `override` on a repo's row, `org override` on an org's.
    private var overrideWord: String? {
        switch target {
        case .repo: "override"
        case .org: "org override"
        default: nil
        }
    }

    private func reset(_ modified: [SettingsEntry], refused: [SettingProblem]) -> some View {
        // A refused value is reset too: removing it is what heed already uses.
        let refusedEntries = refused.compactMap { SettingsCatalog.entry($0.entryID) }
        let entries = modified + refusedEntries.filter { entry in !modified.contains { $0.id == entry.id } }
        let canReset = resettable && !entries.isEmpty
        let defaultText = defaultText ?? Self.defaultText(
            ids.compactMap(SettingsCatalog.entry), at: target, in: model.config, unit: unit
        )
        return IconButton(
            "arrow.uturn.backward", canReset ? "Back to heed's default: \(defaultText)" : "At heed's default",
            size: .inline
        ) {
            for entry in entries {
                if let path = entry.path(at: target) { model.unsetConfig(path) }
            }
        }
        .opacity(canReset ? 1 : 0)
        .disabled(!canReset)
        .help(canReset ? "Back to heed's default: \(defaultText)" : "At heed's default")
        .frame(width: 22)
    }

    /// heed's default as the row says it: `30 s`, `on`, `none`, the agent's own (unset).
    static func defaultText(
        _ entries: [SettingsEntry], at target: SettingTarget, in config: HeedConfig, unit: String?
    ) -> String {
        let parts = entries.map { entry -> String in
            guard let value = SettingsCatalog.defaultValue(entry, at: target, in: config) else { return "unset" }
            switch value {
            case .integer, .number: return unit.map { "\(value) \($0)" } ?? value.description
            case let .text(text) where !text.isEmpty: return text
            default: return value.description
            }
        }
        return parts.count == 2 && parts[0] == parts[1] ? parts[0] : parts.joined(separator: " · ")
    }
}

/// A row with nothing to set: something heed found or keeps (a status, counts), label left, value right.
struct InfoRow<Value: View>: View {
    let label: String
    var detail: String?
    var stacked = false
    @ViewBuilder let value: Value

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(label).font(Theme.ui(14)).foregroundStyle(Theme.fg)
                    if let detail {
                        Text(detail).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !stacked { value }
                Color.clear.frame(width: 22, height: 1)
            }
            if stacked { value }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A line of a card that is not a setting: a note, a link, a button row.
struct CardNote<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 8) { content }
            .font(Theme.ui(12))
            .foregroundStyle(Theme.fg3)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Controls

/// Where a control's change goes: config.toml (the default), or Configure…'s draft, which writes nothing until Apply.
struct ConfigWrites: Sendable {
    var onSet: @MainActor @Sendable (AppModel, [String], TOMLValue, Bool) -> Void = { model, path, value, multiline in
        model.setConfig(path, value, multiline: multiline)
    }

    var onUnset: @MainActor @Sendable (AppModel, [String]) -> Void = { model, path in model.unsetConfig(path) }

    @MainActor func set(_ model: AppModel, _ path: [String], _ value: TOMLValue, multiline: Bool = false) {
        onSet(model, path, value, multiline)
    }

    @MainActor func unset(_ model: AppModel, _ path: [String]) { onUnset(model, path) }
}

extension EnvironmentValues {
    @Entry var configWrites = ConfigWrites()
}

/// On or off: always a switch.
struct ConfigSwitch: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    let path: [String]
    let isOn: Bool

    var body: some View {
        Toggle("", isOn: Binding(get: { isOn }, set: { writes.set(model, path, .bool($0)) }))
            .toggleStyle(CalmToggleStyle())
            .labelsHidden()
            .settingsControl(.toggle(path: path, isOn: isOn))
    }
}

/// The switch: a 38 by 22 track, blue while on, with a round knob.
struct CalmToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        return Button { configuration.isOn.toggle() } label: {
            ZStack(alignment: on ? .trailing : .leading) {
                // On: the accent track (green is for status, never for a switch). Off: a recessed track, the knob left.
                if on { Capsule().fill(Color(dark: 0x1F3B6E, light: 0x2457D6)) } else { Sunken(radius: 11) }
                Circle().fill(on ? Color(dark: 0xD8DBE0, light: 0xFFFFFF) : Theme.raised).frame(width: 16, height: 16)
                    .padding(3)
                    .shadow(color: Theme.shadow(0.4), radius: 1, y: 1)
                    .overlay(Circle().strokeBorder(Theme.hairline2, lineWidth: 0.5).padding(3))
            }
            .frame(width: 38, height: 22)
            .animation(.easeOut(duration: 0.12), value: on)
        }
        .buttonStyle(HoverButtonStyle(radius: 11))
        .accessibilityValue(on ? "on" : "off")
    }
}

extension View {
    /// A text control's frame: 30 high on the brighter field fill, mono by the caller.
    func calmInput(width: CGFloat? = nil) -> some View {
        textFieldStyle(.plain)
            .padding(.horizontal, 12)
            .frame(width: width, height: 30)
            .fieldSurface(radius: Theme.Radius.control)
    }
}

/// A choice from a menu, drawn as the select: its value, a chevron, 30 high. Shots (no AppKit menus) draw it closed.
struct SettingsSelect<Items: View>: View {
    let value: String
    var width: CGFloat = 200
    @ViewBuilder let items: () -> Items

    var body: some View {
        if ShotMode.active {
            label
        } else {
            Menu { items() } label: { label }
                .menuStyle(.button).buttonStyle(HoverButtonStyle()).menuIndicator(.hidden).fixedSize()
        }
    }

    private var label: some View {
        HStack(spacing: 8) {
            Text(value).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1)
            Spacer(minLength: 4)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.fg3)
        }
        .padding(.leading, 12).padding(.trailing, 10)
        .frame(width: width, height: 30)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
            .strokeBorder(Theme.hairline2, lineWidth: 1))
        .contentShape(Rectangle())
    }
}

/// A number with its unit, at a fixed width: typed (written on return or leaving the field) or stepped. Typed text
/// that is not a number in range goes back to the value.
struct NumberField: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    let path: [String]
    let value: Double
    var unit: String?
    var range: ClosedRange<Double> = 0 ... 1_000_000
    var step: Double = 1
    /// 0 writes an integer; more, a decimal with that many places.
    var places = 0
    var width: CGFloat = 62
    @State private var text = ""
    @FocusState private var focused: Bool

    init(
        path: [String], value: Int, unit: String? = nil, range: ClosedRange<Int> = 0 ... 1_000_000, step: Int = 1,
        width: CGFloat = 62
    ) {
        self.path = path
        self.value = Double(value)
        self.unit = unit
        self.range = Double(range.lowerBound) ... Double(range.upperBound)
        self.step = Double(step)
        self.width = width
    }

    init(
        path: [String], decimal: Double, unit: String? = nil, range: ClosedRange<Double>, step: Double, places: Int,
        width: CGFloat = 62
    ) {
        self.path = path
        value = decimal
        self.unit = unit
        self.range = range
        self.step = step
        self.places = places
        self.width = width
    }

    var body: some View {
        HStack(spacing: 8) {
            // − 3 +: the stepper's box, one 30 px control; the number can be typed.
            HStack(spacing: 0) {
                stepButton("minus", by: -1)
                TextField("", text: $text)
                    .textFieldStyle(.plain)
                    .font(Theme.mono(12.5, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .frame(width: width)
                    .focused($focused)
                    .onAppear { text = Self.text(value, places) }
                    .onChange(of: value) { if !focused { text = Self.text(value, places) } }
                    .onSubmit { save(text) }
                    .onChange(of: focused) { if !focused { save(text) } }
                stepButton("plus", by: 1)
            }
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                .strokeBorder(Theme.hairline2, lineWidth: 1))
            if let unit {
                Text(unit).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .settingsControl(.stepper(path: path, value: value, step: step, range: range, places: places))
    }

    private func stepButton(_ symbol: String, by direction: Double) -> some View {
        IconButton(symbol, direction > 0 ? "More" : "Less", size: .inline) {
            write(min(max(value + step * direction, range.lowerBound), range.upperBound))
        }
    }

    static func text(_ value: Double, _ places: Int) -> String {
        places == 0 ? String(Int(value.rounded())) : String(format: "%.\(places)f", value)
    }

    private func save(_ typed: String) {
        let trimmed = typed.trimmingCharacters(in: .whitespaces)
        guard let number = Double(trimmed), range.contains(number) else {
            text = Self.text(value, places)
            return
        }
        write(number)
    }

    private func write(_ number: Double) {
        let scale = pow(10, Double(places))
        let rounded = (number * scale).rounded() / scale
        guard rounded != value else { return }
        writes.set(model, path, places == 0 ? .integer(Int(rounded)) : .float(rounded))
    }
}

/// A short choice, as `SegmentedTabs`: the chosen one the sunken thumb. A segment may carry a glyph
/// (Autopilot's levels: a bolt where heed does it on its own, a pointer where you do).
struct SegmentedChoice<Value: Hashable>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    let path: [String]
    let value: Value
    let options: [(Value, String)]
    /// What config.toml takes for an option.
    let name: (Value) -> String
    var width: CGFloat?
    var glyph: ((Value) -> String?)?

    var body: some View {
        SegmentedTabs(
            items: options.indices.map { index in
                SegmentedItem(id: "\(index)", title: options[index].1, glyph: glyph?(options[index].0))
            },
            selection: options.firstIndex { $0.0 == value }.map(String.init), select: { id in
                if let index = Int(id), options[index].0 != value {
                    writes.set(model, path, .string(name(options[index].0)))
                }
            }, ax: nil
        )
        .fixedSize()
        .settingsControl(.choice(path: path, options: options.map { name($0.0) }, current: name(value)))
    }
}

/// Several of a list on or off, as chips (a list config.toml writes in this order).
struct ChipToggles: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    let path: [String]
    let options: [(String, String)]
    let chosen: Set<String>
    /// Off: at least one stays on.
    var allowNone = true

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { name, title in
                let on = chosen.contains(name)
                Button {
                    var next = chosen
                    if on { next.remove(name) } else { next.insert(name) }
                    guard allowNone || !next.isEmpty else { return }
                    writes.set(model, path, .array(options.map(\.0).filter(next.contains).map { .string($0) }))
                } label: {
                    Text(title)
                        .font(Theme.ui(11.5, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.fg : Theme.fg3)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .heedSelected(on, radius: 6, emphasis: false)
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(on ? Theme.hairline2 : Theme.hairline))
                }
                .buttonStyle(HoverButtonStyle())
            }
        }
    }
}

/// A text field that writes to config.toml when you press return or leave it.
struct ConfigTextField: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    let path: [String]
    let value: String
    var placeholder = ""
    var width: CGFloat = 240
    /// Emptied, the key is removed (heed's default) rather than set to "".
    var emptyUnsets = false
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .font(Theme.mono(12.5))
            .calmInput(width: width)
            .focused($focused)
            .onAppear { text = value }
            .onChange(of: value) { if !focused { text = value } }
            .onSubmit(save)
            .onChange(of: focused) { if !focused { save() } }
    }

    private func save() {
        guard text != value else { return }
        if emptyUnsets, text.trimmingCharacters(in: .whitespaces).isEmpty {
            writes.unset(model, path)
        } else {
            writes.set(model, path, .string(text))
        }
    }
}

/// A comma separated list written to config.toml as an array.
struct ListField: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    let path: [String]
    let values: [String]
    var width: CGFloat = 240
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("comma separated", text: $text)
            .font(Theme.mono(12.5))
            .calmInput(width: width)
            .focused($focused)
            .onAppear { text = values.joined(separator: ", ") }
            .onChange(of: values) { if !focused { text = values.joined(separator: ", ") } }
            .onSubmit(save)
            .onChange(of: focused) { if !focused { save() } }
    }

    private func save() {
        let list = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard list != values else { return }
        writes.set(model, path, .array(list.map { .string($0) }))
    }
}

/// A list of lines (questions), one item a line, written as an array when you leave the field.
struct LinesField: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    let path: [String]
    let values: [String]
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("one a line", text: $text, axis: .vertical)
            .lineLimit(2 ... 8)
            .font(Theme.ui(12.5))
            .padding(10)
            .fieldSurface(radius: Theme.Radius.control)
            .focused($focused)
            .onAppear { text = values.joined(separator: "\n") }
            .onChange(of: values) { if !focused { text = values.joined(separator: "\n") } }
            .onChange(of: focused) { if !focused { save() } }
    }

    private func save() {
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines != values else { return }
        writes.set(model, path, .array(lines.map { .string($0) }), multiline: true)
    }
}

/// Instructions added to a prompt: several lines, written when you leave the field (⌘↩ too).
struct InstructionsField: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    let path: [String]
    let value: String
    /// nil: as wide as the row allows.
    var width: CGFloat?
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("none", text: $text, axis: .vertical)
            .lineLimit(2 ... 6)
            .font(Theme.ui(12.5))
            .textFieldStyle(.plain)
            .padding(10)
            .fieldSurface(radius: Theme.Radius.control)
            .frame(maxWidth: width ?? .infinity)
            .focused($focused)
            .onAppear { text = value }
            .onChange(of: value) { if !focused { text = value } }
            .onSubmit(save)
            .onChange(of: focused) { if !focused { save() } }
    }

    private func save() {
        guard text != value else { return }
        writes.set(model, path, .string(text.trimmingCharacters(in: .whitespacesAndNewlines)))
    }
}

/// A duration from a short list, written as text (`"1h"`): a value set in config.toml outside the list shows too.
struct DurationPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    let path: [String]
    let options: [String]
    let current: String

    var body: some View {
        let all = options.contains(current) ? options : options + [current]
        SettingsSelect(value: current, width: 160) {
            ForEach(all, id: \.self) { option in
                Button(option) { writes.set(model, path, .string(option)) }
            }
        }
        .settingsControl(.choice(path: path, options: all, current: current))
    }
}

/// A choice from a menu; the empty tag is the key removed (heed's default).
struct MenuChoice: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    let path: [String]
    let value: String
    let options: [(String, String)]
    var width: CGFloat = 200

    var body: some View {
        let all = options.contains(where: { $0.0 == value }) ? options : options + [(value, value)]
        SettingsSelect(value: all.first { $0.0 == value }?.1 ?? value, width: width) {
            ForEach(all, id: \.0) { option in
                Button(option.1) {
                    option.0.isEmpty ? writes.unset(model, path) : writes.set(model, path, .string(option.0))
                }
            }
        }
        .settingsControl(.choice(path: path, options: all.map(\.0), current: value))
    }
}

/// A dollar amount, written as a TOML number when it is one (0 or more); anything else is said, not written.
struct DollarsField: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    let path: [String]
    let value: Double
    var unit = "a day"
    @State private var text = ""
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 6) {
                Text("$").font(Theme.mono(12.5)).foregroundStyle(Theme.fg3)
                TextField("", text: $text)
                    .font(Theme.mono(12.5))
                    .multilineTextAlignment(.trailing)
                    .calmInput(width: 78)
                    .focused($focused)
                    .onAppear { text = Self.text(value) }
                    .onChange(of: value) { if !focused { text = Self.text(value) } }
                    .onSubmit(save)
                    .onChange(of: focused) { if !focused { save() } }
                Text(unit).font(Theme.ui(12)).foregroundStyle(Theme.fg3).frame(width: 34 + 22, alignment: .leading)
            }
            FieldNoteView(note: problem.map { FieldNote("value", $0) })
        }
    }

    static func text(_ value: Double) -> String { String(format: "%.2f", value) }

    private func save() {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "$", with: "")
        guard let dollars = Double(trimmed), dollars >= 0 else {
            problem = "a number of dollars, 0 or more"
            return
        }
        problem = nil
        guard dollars != value else { return }
        writes.set(model, path, .float(dollars))
    }
}

/// "Edit in config.toml", for what Settings only shows.
struct EditInConfigButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    var title = "Edit in config.toml"

    var body: some View {
        Button(title) { NSWorkspace.shared.open(model.configFile) }
            .buttonStyle(.link)
            .font(Theme.ui(12))
    }
}

/// A link to another page of Settings (`General ›`).
struct PageLink: View {
    @Environment(AppModel.self) private var model
    @Environment(\.configWrites) private var writes
    let page: SettingsPage
    var title: String?
    var before: () -> Void = {}

    var body: some View {
        Button("\(title ?? page.title) ›") {
            before()
            model.settingsPage = page
        }
        .buttonStyle(.link)
        .font(Theme.ui(12))
    }
}

extension View {
    /// A card's look, for what a bare section draws itself: a sunken well of rows on the page.
    func settingsCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
    }
}
