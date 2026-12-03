import HeedCore
import SwiftUI

/// `?` / `⌘/`: the keyboard, as a rounded dialog (design/calm board `help`). A tab per mode in its colour, a search
/// field, the keys of the view you are in first with a chip saying so, then Move, Views, Panes and tabs and Modes,
/// and what the glyphs mean. Drawn from the live keymaps, so it always shows what the keys do now, config included;
/// keys are always shown here, a keymap is about its keys. The content is `HelpSheet`; this only draws it.
struct HelpOverlay: View {
    @Environment(AppModel.self) private var model

    private var tab: HelpSheet.Tab {
        model.helpTab ?? HelpSheet.Tab(mode: model.mode, filtering: model.filtering)
    }

    private var query: HelpSheet.Query {
        let keymaps = model.engine
        let scoped = keymaps.scope.flatMap { keymaps.scopedKeymaps[$0] }
        return HelpSheet.Query(
            tab: tab, viewTitle: model.view.tabTitle, isSessions: model.view == .sessions,
            viewCommands: scoped?.bindings.map(\.command) ?? [],
            insertEscape: KeyCapText.of(model.config.insertEscape), text: model.helpSearch.text,
            keyText: { name in model.keyLabel(for: name) }
        )
    }

    var body: some View {
        ZStack {
            Theme.scrim.opacity(0.55)
            card.shotRegion(.help)
        }
    }

    private var card: some View {
        let sections = HelpSheet.sections(query)
        return VStack(alignment: .leading, spacing: 16) {
            header
            Text(blurb).font(Theme.ui(13)).foregroundStyle(Theme.fg3)
            ListScroll {
                columns(sections)
            }
            .scrollIndicators(.never)
            .frame(maxHeight: .infinity, alignment: .top)
            footer
        }
        .padding(.horizontal, 28)
        .padding(.top, 24)
        .padding(.bottom, 18)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous).fill(Theme.section))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.section, style: .continuous)
            .strokeBorder(Theme.hairline))
        .padding(.top, 52)
        .padding(.bottom, 60)
        .padding(.horizontal, 80)
        .axID("help")
    }

    private var blurb: AttributedString {
        var lead = AttributedString("\(tab.pill): \(tab.blurb) ")
        lead.foregroundColor = Theme.fg
        var tail = AttributedString("Drawn from your live keymap, config included.")
        tail.foregroundColor = Theme.fg3
        return lead + tail
    }

    private var header: some View {
        HStack(spacing: 18) {
            Text("Keyboard").font(Theme.ui(22, weight: .semibold))
            HStack(spacing: 2) {
                ForEach(HelpSheet.Tab.allCases, id: \.self) { tabButton($0) }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
            Spacer(minLength: 12)
            search.frame(width: 320)
        }
    }

    private func tabButton(_ item: HelpSheet.Tab) -> some View {
        let on = item == tab
        let color = Self.color(item)
        return HStack(spacing: 7) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(item.title)
        }
        .font(Theme.ui(12.5, weight: on ? .semibold : .regular))
        .foregroundStyle(on ? Theme.fg : Theme.fg3)
        .padding(.horizontal, 11).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? Theme.raised2 : .clear))
        .tap { model.showHelpTab(item) }
    }

    private static func color(_ tab: HelpSheet.Tab) -> Color {
        switch tab {
        case .normal: Theme.modeColor(.normal)
        case .insert: Theme.modeColor(.insert)
        case .visual: Theme.modeColor(.visual)
        case .command: Theme.modeColor(.command)
        case .hint: Theme.modeColor(.hint)
        case .filter: Theme.filter
        }
    }

    /// `/` types into it; with nothing typed it says what it finds.
    private var search: some View {
        CalmField(ring: model.helpSearching ? Theme.filter : nil) {
            if model.helpSearching || !model.helpSearch.isEmpty {
                CaretText(input: model.helpSearch, active: model.helpSearching).lineLimit(1)
            } else {
                Text("Find a command or key").foregroundStyle(Theme.fg3)
            }
        }
        .contentShape(Rectangle())
        .help("/ finds a command by what it does or by its key")
    }

    // MARK: Columns

    @ViewBuilder private func columns(_ sections: [HelpSheet.Section]) -> some View {
        if sections.count == 1, sections[0].column == 0, sections[0].rows.count > 12 {
            // A search: one card, its rows in three columns.
            card(sections[0], width: nil, wide: true)
        } else {
            HStack(alignment: .top, spacing: 14) {
                ForEach(0 ..< 3, id: \.self) { column in
                    VStack(spacing: 14) {
                        ForEach(sections.filter { $0.column == column }, id: \.title) { card($0, width: nil) }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                if tab == .normal || model.helpSearch.isEmpty { legend.frame(maxWidth: .infinity, alignment: .top) }
            }
        }
    }

    private func card(_ section: HelpSheet.Section, width _: CGFloat?, wide: Bool = false) -> some View {
        let here = section.chip != nil
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(section.title).font(Theme.ui(13, weight: .semibold))
                if let chip = section.chip { CalmChip(text: chip, tint: Theme.hint) }
            }
            .padding(.bottom, 6)
            if wide {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 28), count: 3), spacing: 4) {
                    ForEach(Array(section.rows.enumerated()), id: \.offset) { _, row in rowView(row) }
                }
            } else {
                ForEach(Array(section.rows.enumerated()), id: \.offset) { _, row in rowView(row) }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.raised.opacity(0.5)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(here ? Theme.fg4 : Theme.hairline, lineWidth: here ? 1.5 : 1))
    }

    private func rowView(_ row: HelpSheet.Row) -> some View {
        HStack(spacing: 10) {
            Text(row.label).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1)
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                ForEach(Array(row.keys.enumerated()), id: \.offset) { _, key in keyCaps(key) }
            }
        }
        .frame(height: 26)
        // A click runs it, as its key would (one that needs an argument opens `:` with it typed).
        .clickable()
        .tap { if let name = row.runs ?? row.keys.compactMap(Self.command).first { model.clickHelpRow(name) } }
        .help(row.runs.map { Clicks.help(CommandInvocation(name: $0)) } ?? "")
    }

    private static func command(_ key: HelpSheet.Key) -> String? {
        if case let .command(name) = key { name } else { nil }
    }

    /// One key: a cap per part of the key as bound (`⌃w v` is two); a command with no key shows its `:name`.
    @ViewBuilder private func keyCaps(_ key: HelpSheet.Key) -> some View {
        switch key {
        case let .literal(text):
            KeyCap(text: text, always: true)
        case let .command(name):
            if let label = model.keyLabel(for: name) {
                HStack(spacing: 3) {
                    ForEach(Array(label.split(separator: " ").enumerated()), id: \.offset) { _, part in
                        KeyCap(text: String(part), always: true)
                    }
                }
            } else {
                Text(":\(name)").font(Theme.mono(11)).foregroundStyle(Theme.ask).lineLimit(1)
            }
        }
    }

    // MARK: Legend

    private var legend: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("What the glyphs mean").font(Theme.ui(13, weight: .semibold)).padding(.bottom, 10)
            ForEach(Array(HelpSheet.legend.enumerated()), id: \.offset) { _, entry in
                HStack(spacing: 12) {
                    glyph(entry.glyph).frame(width: 16)
                    Text(entry.text).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1)
                }
                .frame(height: 26)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.raised.opacity(0.5)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.hairline))
    }

    @ViewBuilder private func glyph(_ glyph: HelpSheet.Glyph) -> some View {
        switch glyph {
        case let .state(state, guessed): StateGlyph(state: state, guessed: guessed, size: 12)
        case .autopilot: Image(systemName: "bolt.fill").font(.system(size: 11)).foregroundStyle(Theme.busy)
        case .pointer: Image(systemName: "cursorarrow").font(.system(size: 11)).foregroundStyle(Theme.fg2)
        }
    }

    // MARK: Foot

    private var footer: some View {
        HStack(spacing: 22) {
            hint(model.keyText(for: "mode.hint"), "shows keys in place")
            hint(model.keyText(for: "mode.command"), "runs any command by name")
            hint("/", "finds a command or a key")
            hint("t", "lesson for this view")
            Text("rebind in config.toml").foregroundStyle(Theme.fg3)
            Spacer()
            KeyHint("overlay.close", key: "⎋", spacing: 8, label: "close", color: Theme.fg2, font: Theme.ui(12))
        }
        .font(Theme.ui(12.5))
        .padding(.top, 4)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 1).offset(y: -10) }
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 8) {
            KeyCap(text: key, always: true)
            Text(label).foregroundStyle(Theme.fg2)
        }
    }
}
