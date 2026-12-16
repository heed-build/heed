import HeedCore
import SwiftUI

/// Settings (⌘,, the cog in the title bar): a view of config.toml that writes single values back into it, comments
/// and layout kept. It fills the main window in place of the view you were in: the search across the top, the
/// catalog's tree (group ▸ page ▸ the page's sections) on the left, the page's entries on the right; every row
/// carries the catalog's modified and refused marks, and the counts roll up to the tree. Key bindings are shown but
/// edited only in the file.
struct SettingsView: View {
    /// The names Settings had before its pages; `:settings.open` still takes them (`SettingsPage.named`).
    typealias Section = SettingsPage

    @Environment(AppModel.self) private var model
    @State private var tree: SettingsTree
    @State private var cursor: SettingsNode
    /// The section at the top of the pane, which the tree marks.
    @State private var inView: String?
    /// A section the tree asked to scroll to.
    @State private var scrollTarget: String?
    @FocusState private var focus: SettingsFocus?
    /// Bumped to put the keyboard in the search field.
    @State private var searchFocusRequest = 0
    /// The search pane's rows, top to bottom, and the one ↑ ↓ are on (nil: none yet, ↩ opens the first).
    @State private var spots: [SettingsSearchSpot] = []
    @State private var resultCursor: String?
    /// The row just opened from the search, flashed on its page, and its section, scrolled to first.
    @State private var flashed: String?
    @State private var spotSection: String?
    /// The rows the page drew, and what their controls are, until both are known and the keys' list is made.
    @State private var rowMarks: [SettingsRowMark] = []
    @State private var rowControls: [String: SettingsRowControl] = [:]
    /// Drawn inside the main window (which has the status card, the canvas and the gutters); the shots draw it alone.
    private let embedded: Bool

    static let scrollSpace = "settingsPage"

    /// Opens on `section` (General; screenshots open others).
    init(section: SettingsPage = .general, embedded: Bool = false) {
        self.embedded = embedded
        _tree = State(initialValue: SettingsTree(page: section))
        _cursor = State(initialValue: .page(section))
    }

    /// The page's groups: in columns where the page is made of groups and the window is wide.
    @ViewBuilder private var pageBody: some View {
        let body = SettingsPageBody(page: tree.page).environment(\.settingsPage, tree.page)
            .environment(\.settingsMarkedRow, flashed)
        if tree.page.flowsInColumns {
            SettingsColumns { body }
        } else {
            body
        }
    }

    /// Under this width the rail narrows, Configure is an icon, one column of groups and the search says "Search".
    static let compactWidth = 900.0
    @State private var compact = false

    var body: some View {
        let counts = SettingsCatalog.counts(in: model.config, problems: model.configProblems)
        let search = currentSearch
        VStack(spacing: Theme.gap) {
            HStack(spacing: Theme.gap) {
                // The rail is bare on the canvas: its title, Configure and the search, then the tree. Only the page
                // is an island.
                SettingsRail(
                    tree: $tree, cursor: $cursor, focus: $focus, inView: inView, counts: counts, search: search,
                    compact: compact, searchFocusRequest: searchFocusRequest,
                    matches: search?.matches.count, gaps: model.settingsGaps.count,
                    key: { key in
                        switch key {
                        case .up: moveResult(-1)
                        case .down: moveResult(1)
                        case .open: openResult()
                        case .clear: clearSearch()
                        }
                    },
                    pickMatch: { page in
                        resultCursor = spots.first { $0.page == page }?.key
                        model.settingsRows.focus(resultCursor)
                    },
                    picked: { node in
                        if case let .section(_, title) = node { scrollTarget = title }
                    }
                )
                .frame(width: compact ? 224 : 268)
                .shotRegion(.settingsTabs)
                VStack(spacing: 0) {
                    if search == nil, tree.page != .personas,
                       !(tree.kept.map { !$0.contains(.page(tree.page)) } ?? false)
                    {
                        SettingsPageHeader(page: tree.page, compact: compact)
                            .padding(.horizontal, 36).padding(.top, 22).padding(.bottom, 16)
                        Theme.hairline.frame(height: 1)
                    }
                    Group {
                        if search == nil, tree.page == .personas, tree.kept == nil {
                            // Personas lays out its own list and detail, each scrolling on its own.
                            PersonasPage().frame(minHeight: 0, maxHeight: .infinity, alignment: .top).clipped()
                        } else {
                            ScrollViewReader { proxy in
                                ListScroll {
                                    VStack(alignment: .leading, spacing: 22) {
                                        Color.clear.frame(height: 0).id("top")
                                        let unmatched = SettingsCatalog.problems(model.configProblems).unmatched
                                        if !unmatched.isEmpty {
                                            VStack(alignment: .leading, spacing: 4) {
                                                ForEach(unmatched, id: \.description) { problem in
                                                    Text("config.toml: \(problem.description)")
                                                }
                                            }
                                            .font(Theme.ui(12))
                                            .foregroundStyle(Theme.err)
                                            .padding(10)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.err.opacity(0.1)))
                                        }
                                        // The session key, as read at launch: one heed could not read or keep is this
                                        // run's
                                        // only.
                                        if let notice = model.sessionKeyNotice {
                                            Label(notice, systemImage: "exclamationmark.triangle.fill")
                                                .font(Theme.ui(12))
                                                .foregroundStyle(Theme.block)
                                                .textSelection(.enabled)
                                                .padding(10)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .background(RoundedRectangle(cornerRadius: 6)
                                                    .fill(Theme.block.opacity(0.1)))
                                        }
                                        if let search {
                                            SettingsSearchPane(search: search)
                                                .environment(\.settingsMarkedRow, resultCursor)
                                        } else if let kept = tree.kept, !kept.contains(.page(tree.page)) {
                                            NothingModified(page: kept.isEmpty ? nil : tree.page)
                                        } else {
                                            pageBody
                                        }
                                    }
                                    .padding(.horizontal, 36)
                                    .padding(.vertical, 24)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .coordinateSpace(name: Self.scrollSpace)
                                .onPreferenceChange(SectionOffsetsKey.self) { offsets in
                                    let shown = Self.inView(offsets, sections: tree.page.sections)
                                    if shown != inView { inView = shown }
                                }
                                .onPreferenceChange(SettingsRowMarksKey.self) { marks in
                                    rowMarks = marks
                                    reportRows()
                                }
                                .onPreferenceChange(SettingsControlsKey.self) { controls in
                                    rowControls = controls
                                    reportRows()
                                }
                                .onPreferenceChange(SettingsSearchSpotsKey.self) { found in
                                    let ordered = found.sorted { $0.minY < $1.minY }
                                    if ordered.map(\.key) != spots.map(\.key) { spots = ordered }
                                }
                                .onChange(of: scrollTarget) {
                                    guard let target = scrollTarget else { return }
                                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(target, anchor: .top) }
                                    scrollTarget = nil
                                }
                                .onChange(of: tree.page) { proxy.scrollTo("top", anchor: .top) }
                                .onChange(of: model.settingsRows.focused) {
                                    guard let key = model.settingsRows.focused else { return }
                                    withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(key, anchor: .center) }
                                }
                                .onChange(of: resultCursor) {
                                    guard let key = resultCursor else { return }
                                    withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(key, anchor: .center) }
                                }
                                .onChange(of: model.settingsQuery) {
                                    resultCursor = nil
                                    proxy.scrollTo("top", anchor: .top)
                                }
                                // A row opened from the search: its section first (in case the row is not drawn there),
                                // then the
                                // row,
                                // once the page is laid out; then the flash fades.
                                .onChange(of: flashed) {
                                    guard let key = flashed else { return }
                                    let section = spotSection
                                    Task { @MainActor in
                                        try? await Task.sleep(for: .milliseconds(80))
                                        if let section { proxy.scrollTo(section, anchor: .top) }
                                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(key, anchor: .center) }
                                        try? await Task.sleep(for: .milliseconds(1400))
                                        if flashed == key { flashed = nil }
                                    }
                                }
                            }
                            // A page taller than the window starts at its top (shots draw it unscrolled, cut at the
                            // foot).
                            .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
                            .clipped()
                        }
                    }
                }
                // The page is the one island: its title over a hairline, then its groups.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .island()
                .environment(\.settingsFocusedRow, model.settingsRows.focused)
            }
            if !embedded {
                SettingsStatusBar(
                    card: SettingsStatus.card(
                        page: tree.page, focus: model.settingsRows, query: model.settingsQuery,
                        typing: model.settingsTyping, keysShown: model.settingsKeysShown
                    )
                )
            }
        }
        .padding(embedded ? 0 : Theme.gap)
        .onGeometryChange(for: Bool.self) { $0.size.width < Self.compactWidth } action: { compact = $0 }
        // Sized by the window, not by the page: the page scrolls inside it.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(embedded ? Color.clear : Theme.canvas)
        .foregroundStyle(Theme.fg)
        // Key caps stay out of the view until F shows them, as in the main window's own views.
        .environment(\.keyVisibility, model.settingsKeysShown ? .revealed : .hidden)
        // Shots never draw a scroller, which this Mac may show always and another never.
        .scrollIndicators(ShotMode.active ? .never : .automatic)
        // ⌘F: the search field.
        .background {
            Button("") { searchFocusRequest += 1 }
                .keyboardShortcut("f", modifiers: .command)
                .opacity(0)
                .allowsHitTesting(false)
        }
        // Configure… over the whole window; nothing behind it takes a click while it is open.
        .overlay {
            if let draft = model.configure {
                ZStack {
                    // hover-exempt: shield: nothing behind the sheet takes a click
                    Theme.bg.opacity(0.78).contentShape(Rectangle()).onTapGesture {}
                    ConfigureView(draft: draft).padding(24)
                }
            }
        }
        .onAppear {
            tree.folded = model.settingsFolded.subtracting([.group(tree.page.group)])
        }
        .onChange(of: tree.page, initial: true) { model.settingsShownPage = tree.page }
        .onChange(of: tree.folded) { model.settingsFolded = tree.folded }
        // Only modified keeps the lines with a change; the page shown moves to one that has one.
        .onChange(of: model.settingsFilter.onlyModified ? counts.changedNodes : nil, initial: true) { _, kept in
            tree.kept = kept
            if let page = tree.keptPage, page != tree.page {
                tree.show(.page(page))
                cursor = .page(page)
            }
        }
        // `:settings.open agents` turns the window to that page, open or not.
        .onChange(of: model.settingsPage, initial: true) { _, asked in
            if let asked {
                model.settingsQuery = ""
                tree.show(.page(asked))
                cursor = .page(asked)
                model.settingsPage = nil
            }
        }
        // `:settings.find` fills the field: the keyboard goes there, as ⌘F would.
        .onChange(of: model.settingsFindAsked, initial: true) { _, asked in
            guard asked else { return }
            model.settingsFindAsked = false
            if !ShotMode.active { searchFocusRequest += 1 }
        }
        // A breadcrumb: the first of its card's rows, on its page.
        .onChange(of: model.settingsReveal, initial: true) { _, asked in
            guard let asked else { return }
            model.settingsReveal = nil
            // A nudge's Open in Settings: the entry's page, scrolled to its row, which flashes.
            if let id = asked.entry, let entry = SettingsCatalog.entry(id) {
                reveal(page: entry.page, entry: entry, target: .global)
                flashed = SettingsSearchSpot.key(entry.id, .global)
                return
            }
            let spot = spots.first { spot in
                spot.page == asked.page && (asked.card == nil || spot.card == asked.card)
                    && (asked.target == nil || spot.target == asked.target)
            }
            if let spot { open(spot) } else { reveal(page: asked.page, entry: nil, target: asked.target) }
        }
    }

    /// The search the field holds; nil when it is empty.
    private var currentSearch: SettingsSearch? {
        let query = model.settingsQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return nil }
        // The orgs and repos Orgs & repos lists, for an org or repo setting set nowhere yet.
        let repos = model.repos.map(\.repo)
        let orgs = Set(repos.map(\.org)).sorted { $0.lowercased() < $1.lowercased() }
        let known = orgs.map(SettingTarget.org) + repos.map { SettingTarget.repo($0.slug) }
        return SettingsCatalog.search(
            query, in: model.config, problems: model.configProblems,
            onlyModified: model.settingsFilter.onlyModified, known: known
        )
    }

    private func moveResult(_ offset: Int) {
        guard !spots.isEmpty else { return }
        let index = resultCursor.flatMap { key in spots.firstIndex { $0.key == key } }
        let next = index.map { min(max($0 + offset, 0), spots.count - 1) } ?? (offset > 0 ? 0 : spots.count - 1)
        resultCursor = spots[next].key
        model.settingsRows.focus(resultCursor)
    }

    /// The rows the page drew, top to bottom, with what each one's control is: what `j` `k` `h` `l` work on.
    private func reportRows() {
        let rows = rowMarks.sorted { $0.minY < $1.minY }.map { mark in
            SettingsRowSpec(id: mark.key, label: mark.label, control: rowControls[mark.key] ?? .none)
        }
        model.settingsRows.update(rows)
        if ShotMode.active, let shot = model.settingsShotFocus, model.settingsRows.focused != shot {
            model.settingsRows.focus(shot)
        }
    }

    /// ↩: the row the cursor is on (the first when it has not moved), on its page.
    private func openResult() {
        guard let spot = spots.first(where: { $0.key == resultCursor }) ?? spots.first else { return }
        open(spot)
    }

    /// ⎋: the search goes, the tree has the keyboard.
    private func clearSearch() {
        model.settingsQuery = ""
        model.settingsTyping = false
        focus = .tree
    }

    private func open(_ spot: SettingsSearchSpot) {
        reveal(page: spot.page, entry: SettingsCatalog.entry(spot.ids[0]), target: spot.target)
        flashed = spot.key
    }

    /// Turns to a row's page: its tab, its agent, org or repo; Show advanced on when the row is advanced and would be
    /// hidden there. The search is cleared.
    private func reveal(page: SettingsPage, entry: SettingsEntry?, target: SettingTarget?) {
        if let entry {
            switch (page, target) {
            case let (.agents, .agent(name)?):
                model.settingsAgent = name
                if let tab = entry.tab { model.agentTab = tab }
            case (.pilot, _):
                if let tab = entry.tab { model.pilotTab = tab }
            case let (.orgsAndRepos, target?):
                if let scope = target.overrideScope { model.settingsScope = scope }
                if let tab = entry.tab?.overrideTab { model.orgRepoTab = tab }
            default:
                break
            }
            let ids = spots.first { $0.ids.contains(entry.id) }?.ids ?? [entry.id]
            if !model.settingsFilter.showAdvanced, !model.settingsFilter.onlyModified,
               SettingsCatalog.visibility(
                   ids, at: target ?? .global, in: model.config, problems: model.configProblems,
                   filter: model.settingsFilter
               ) == .hiddenAdvanced
            {
                model.settingsFilter.showAdvanced = true
            }
            spotSection = page.sections.contains(entry.section) ? entry.section : nil
        }
        model.settingsQuery = ""
        tree.show(.page(page))
        cursor = .page(page)
        focus = .tree
    }

    /// The section at the top of the pane: the last one whose name has scrolled up to it, else the first.
    static func inView(_ offsets: [String: CGFloat], sections: [String]) -> String? {
        sections.last { (offsets[$0] ?? .infinity) <= 60 } ?? sections.first
    }
}

/// The tree: groups that fold (▸ ▾), their pages, and the shown page's sections, each with the modified count
/// (`● 3`, a folded group too) and a red ! where config.toml has a value heed refused. Click a page to show it, a
/// section to scroll to it; with the tree focused ↑ ↓ move and ← → fold.
struct SettingsSidebar: View {
    @Environment(AppModel.self) private var model
    @Binding var tree: SettingsTree
    @Binding var cursor: SettingsNode
    var focus: FocusState<SettingsFocus?>.Binding
    let inView: String?
    let counts: SettingsCounts
    /// While searching: the tree keeps the pages with matches, each with how many, and a page picked moves the
    /// search's cursor to its first row.
    let search: SettingsSearch?
    let pickMatch: (SettingsPage) -> Void
    /// A line was picked (clicked or reached with the keys).
    let picked: (SettingsNode) -> Void

    private var focused: Bool { focus.wrappedValue == .tree }

    /// The tree drawn: the search's (its fold state untouched), else the tree.
    private var shown: SettingsTree { search.map { tree.searching($0) } ?? tree }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(shown.visible, id: \.self) { node in
                        line(node)
                    }
                    if search?.isEmpty == true {
                        Text("No matches.").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                            .padding(.horizontal, 8).padding(.vertical, 5)
                    } else if search == nil, tree.kept?.isEmpty == true {
                        Text("Nothing is modified.").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                            .padding(.horizontal, 8).padding(.vertical, 5)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
            .focusable()
            .focusEffectDisabled()
            .focused(focus, equals: .tree)
            .onKeyPress(.upArrow) { search == nil ? go(tree.move(cursor, by: -1)) : step(-1) }
            .onKeyPress(.downArrow) { search == nil ? go(tree.move(cursor, by: 1)) : step(1) }
            .onKeyPress(.leftArrow) { search == nil ? go(tree.left(cursor)) : .ignored }
            .onKeyPress(.rightArrow) { search == nil ? go(tree.right(cursor)) : .ignored }
            VStack(alignment: .leading, spacing: 9) {
                FootSwitch(
                    title: "Only modified", isOn: Bindable(model).settingsFilter.onlyModified,
                    help: "Only what differs from heed's defaults, or that config.toml has and heed refused "
                        + "(:settings.modified)"
                )
                FootSwitch(
                    title: "Show advanced", isOn: Bindable(model).settingsFilter.showAdvanced,
                    help: model.settingsFilter.onlyModified
                        ? "Only modified shows every changed setting, advanced or not"
                        : "Tuning: timeouts, limits, retention, tool paths, command lines. A set one always shows "
                        + "(:settings.advanced)"
                )
                .disabled(model.settingsFilter.onlyModified)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open config.toml").font(Theme.ui(12.5)).foregroundStyle(Theme.fg)
                    Text(Paths.abbreviate(model.configFile.path)).font(Theme.mono(11)).foregroundStyle(Theme.fg4)
                        .lineLimit(1).truncationMode(.middle)
                }
                .contentShape(Rectangle())
                .tap { NSWorkspace.shared.open(model.configFile) }
                .help("Open config.toml in your editor (:config.edit)")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .environment(\.listFocused, focused)
    }

    /// Increase Contrast, followed live (the tick changes with the display options).
    private var increaseContrast: Bool {
        _ = FrostedState.shared.tick
        return NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    private func go(_ node: SettingsNode) -> KeyPress.Result {
        cursor = node
        picked(node)
        return .handled
    }

    /// ↑ ↓ over the search's tree: its pages, each moving the search's cursor there.
    private func step(_ offset: Int) -> KeyPress.Result {
        let pages = shown.visible.filter { $0.page != nil && !$0.isSection }
        guard !pages.isEmpty else { return .handled }
        let index = pages.firstIndex(of: cursor).map { min(max($0 + offset, 0), pages.count - 1) } ?? 0
        cursor = pages[index]
        if let page = pages[index].page { pickMatch(page) }
        return .handled
    }

    private func line(_ node: SettingsNode) -> some View {
        let isCursor = focused && cursor == node
        return HStack(spacing: 8) {
            switch node {
            case let .group(group):
                // The group's name, then (right) its marks when folded and the chevron, as Sessions' group headers.
                Text(group.title).font(Theme.ui(12.5, weight: .medium)).foregroundStyle(Theme.fg3)
                Spacer(minLength: 4)
                if search == nil, shown.folded.contains(node) {
                    marks(page: nil, group: group, counts: counts)
                }
                Image(systemName: shown.folded.contains(node) ? "chevron.right" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.fg4)
                    .frame(width: 10)
            case let .page(page):
                let look = navLook(node)
                Text(page.title).font(Theme.ui(13.5, weight: look.bold ? .semibold : .regular))
                    .foregroundStyle(look.fullInk ? Theme.fg : Theme.fg2)
                    .padding(.leading, 16)
                Spacer(minLength: 4)
                if let search {
                    Text("\(search.count(page))").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                        .help("\(search.count(page)) matching setting\(search.count(page) == 1 ? "" : "s")")
                } else {
                    marks(page: page, group: nil, counts: counts)
                }
            case let .section(_, title):
                let current = inView == title
                Text(title).font(Theme.ui(12.5))
                    .foregroundStyle(current ? Theme.fg : Theme.fg3)
                    .padding(.leading, 32)
                Spacer(minLength: 4)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .padding(.vertical, node.isSection ? 3.5 : 6)
        .padding(.top, node.isGroup && node != shown.visible.first ? 8 : 0)
        .heedSelected(isSelected(node) || isCursor, radius: 10)
        .overlay {
            // Increase Contrast: the sunken well is outlined, as the well alone is not a 3:1 shape on the canvas.
            if navLook(node).outlined {
                RoundedRectangle(cornerRadius: 10, style: .continuous).inset(by: 0.75)
                    .strokeBorder(Theme.busy, lineWidth: 1.5)
            }
        }
        .contentShape(Rectangle())
        .tap {
            if let search {
                // Searching, a page moves the search's cursor to its first match; groups stay open.
                guard !node.isGroup, let page = node.page, search.count(page) > 0 else { return }
                cursor = node
                pickMatch(page)
                return
            }
            focus.wrappedValue = .tree
            if node.isGroup {
                tree.toggle(node)
            } else {
                tree.show(node)
            }
            cursor = node
            picked(node)
        }
    }

    /// How the page shown (or the cursor's line) is drawn beyond the well: weight, ink, and the Increase Contrast
    /// outline.
    private func navLook(_ node: SettingsNode) -> SettingsNavLook {
        let cursorHere = focused && cursor == node
        return SettingsNavLook.of(
            selected: isSelected(node) || cursorHere, keyboard: focused, increaseContrast: increaseContrast
        )
    }

    /// The page shown is lifted, as a navigation rail's chosen row.
    private func isSelected(_ node: SettingsNode) -> Bool {
        if search == nil, case let .page(page) = node, page == tree.page { return true }
        return false
    }

    /// A quiet amber dot and count where the page has gaps (the settings still worth deciding) or refused values, red
    /// where config.toml has one heed refused. Under Only modified the tree lists what changed, so it counts that
    /// instead, in blue.
    @ViewBuilder private func marks(page: SettingsPage?, group: SettingsGroup?, counts: SettingsCounts) -> some View {
        let onlyModified = model.settingsFilter.onlyModified
        let count = onlyModified
            ? (page.map { counts.modified(.page($0)) } ?? group.map { counts.modified(.group($0)) } ?? 0)
            : (page.map(settingsMarks.count) ?? group.map(settingsMarks.count) ?? 0)
        let problem = page.map(settingsMarks.isProblem) ?? false
        if count > 0 {
            HStack(spacing: 6) {
                Circle().fill(problem ? Theme.err : onlyModified ? Theme.busy : Theme.block).frame(width: 6, height: 6)
                Text("\(count)").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).frame(
                    minWidth: 12,
                    alignment: .trailing
                )
            }
            .help(helpText(page: page, group: group, onlyModified: onlyModified))
        }
    }

    private func helpText(page: SettingsPage?, group _: SettingsGroup?, onlyModified: Bool) -> String {
        if onlyModified { return "Modified settings" }
        guard let page else { return "Settings still worth deciding, or refused by heed" }
        let gaps = settingsMarks.gaps(page), refused = settingsMarks.problems(page)
        var parts: [String] = []
        if gaps > 0 { parts.append("\(gaps) still worth deciding (Configure…)") }
        if refused > 0 { parts.append("\(refused) value\(refused == 1 ? "" : "s") config.toml has that heed refused") }
        return parts.joined(separator: ", ")
    }

    private var settingsMarks: SettingsMarks {
        SettingsMarks(gaps: model.settingsGaps.map(\.entry), counts: counts)
    }
}

/// Configure… beside the title, with how many settings are still worth deciding (none: no badge). Narrow, only its
/// icon, the count a dot.
private struct ConfigureButton: View {
    @Environment(AppModel.self) private var model
    let gaps: Int
    let compact: Bool

    var body: some View {
        Button { model.openConfigure() } label: {
            HStack(spacing: 7) {
                Image(systemName: "sparkle").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.block)
                if !compact { Text("Configure").font(Theme.ui(13)).foregroundStyle(Theme.fg) }
            }
            .padding(.horizontal, compact ? 9 : 13)
            .frame(height: 34)
            .raisedCard(radius: 17)
            .overlay(alignment: .topTrailing) {
                if gaps > 0 { Circle().fill(Theme.block).frame(width: 7, height: 7).offset(x: -1, y: 1) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverButtonStyle())
        .fixedSize()
        .help("A profile, then the settings still worth deciding, then the changes to apply (:settings.configure)")
    }
}

/// The bare rail: the title with how many settings the page holds and Configure…, the search, the tree.
private struct SettingsRail: View {
    @Environment(AppModel.self) private var model
    @Binding var tree: SettingsTree
    @Binding var cursor: SettingsNode
    var focus: FocusState<SettingsFocus?>.Binding
    let inView: String?
    let counts: SettingsCounts
    let search: SettingsSearch?
    let compact: Bool
    let searchFocusRequest: Int
    let matches: Int?
    let gaps: Int
    let key: (SettingsSearchKey) -> Void
    let pickMatch: (SettingsPage) -> Void
    let picked: (SettingsNode) -> Void

    var body: some View {
        let total = SettingsCatalog.entries(on: tree.page).count
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Settings").font(Theme.ui(CalmType.pageTitle)).foregroundStyle(Theme.fg).fixedSize()
                    Text("\(total) settings").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                }
                Spacer(minLength: 4)
                ConfigureButton(gaps: gaps, compact: compact)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            SettingsSearchField(focusRequest: searchFocusRequest, matches: matches, compact: compact, key: key)
                .padding(.horizontal, 4)
            SettingsSidebar(
                tree: $tree, cursor: $cursor, focus: focus, inView: inView, counts: counts, search: search,
                pickMatch: pickMatch, picked: picked
            )
        }
    }
}

/// A switch at the foot of the tree: its name left, the switch right.
private struct FootSwitch: View {
    let title: String
    @Binding var isOn: Bool
    let help: String

    var body: some View {
        HStack {
            Text(title).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
            Spacer()
            Toggle("", isOn: $isOn).toggleStyle(CalmToggleStyle()).labelsHidden()
        }
        .help(help)
    }
}

/// Only modified with nothing modified (on the page asked for, or anywhere): every setting is at heed's default.
private struct NothingModified: View {
    @Environment(AppModel.self) private var model
    /// The page asked for; nil: nothing is modified on any page.
    let page: SettingsPage?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(page.map { "Nothing on \($0.title) is modified" } ?? "Nothing is modified")
                .font(Theme.ui(CalmType.pageTitle))
            Text(page == nil
                ? "Every setting is at heed's default, and config.toml has nothing heed refused."
                : "Its settings are at heed's defaults; the tree lists the pages with changes.")
                .font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
            Button("Show every setting") { model.settingsFilter.onlyModified = false }
                .buttonStyle(.link)
                .font(Theme.ui(12.5))
        }
    }
}

private extension SettingsNode {
    var isGroup: Bool { if case .group = self { true } else { false } }
    var isSection: Bool { if case .section = self { true } else { false } }
}
