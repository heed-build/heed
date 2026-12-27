import HeedCore
import SwiftUI

// Zen, the flat page (`HeedCore/Zen/ZenColumns` decides what is shown): the same three columns and a status line,
// all of it always on screen. One flat field, one font, two text tones; colour is for state only. Nothing here is
// revealed by the pointer. Design: design-r2/narrow-zen round 4, variant Z-B.

enum ZenType {
    static let size: CGFloat = 11.5
    static var line: Font { Theme.mono(size) }
}

/// The window in Zen: the bare title row, the sessions, the terminal, the context, the status line.
struct ZenPage<Center: View>: View {
    @Environment(AppModel.self) private var model
    let width: CGFloat
    /// The width of one terminal cell in points (measured, else assumed): the terminal's column is 120 of them.
    var cell: Double = ZenColumns.assumedCell
    /// Terminal panes side by side in the tab (`PaneTree.sideBySide`): the terminal column is that many 120s.
    var panes: Int = 1
    let showsRails: Bool
    @ViewBuilder let center: Center

    var body: some View {
        let columns = ZenColumns.at(width: Double(width), cell: cell, panes: panes)
        VStack(spacing: 0) {
            ZenTitleRow()
            if showsRails, columns.sessionsRow { ZenSessionsRow().zenHairline(.horizontal) }
            // The composition (rails and terminal) is centred: from the width where the rails stop growing, the same
            // empty field sits on both outer sides, and the hairlines stay with the rails, not the window's edge.
            HStack(spacing: 0) {
                if showsRails, columns.gutter > 0 { Color.clear.frame(width: CGFloat(columns.gutter)) }
                if showsRails, columns.sessionsRail > 0 {
                    ZenSessionRailView(form: columns.form, showsKey: columns.sessionsShowKey)
                        .frame(width: CGFloat(columns.sessionsRail)).zenHairline(.vertical)
                }
                center.frame(maxWidth: .infinity, maxHeight: .infinity)
                if showsRails, columns.contextRail > 0 {
                    ZenContextRailView(form: columns.form).frame(width: CGFloat(columns.contextRail))
                        .zenHairline(.vertical, leading: true)
                }
                if showsRails, columns.gutter > 0 { Color.clear.frame(width: CGFloat(columns.gutter)) }
            }
            ZenStatusLineView(columns: showsRails ? columns : .bare, gutter: showsRails ? columns.gutter : 0)
        }
        .background(Theme.zenField)
        .zenScheme(model.zenScheme)
        .environment(\.zenFlat, true)
        .axID("zen-page")
    }
}

private extension View {
    /// The hairline between two columns: a tenth of the text colour, the only line Zen draws.
    func zenHairline(_ axis: Axis, leading: Bool = false) -> some View {
        overlay(alignment: axis == .horizontal ? .bottom : leading ? .leading : .trailing) {
            Rectangle().fill(Theme.fg.opacity(ZenInk.hairline))
                .frame(width: axis == .vertical ? 1 : nil, height: axis == .horizontal ? 1 : nil)
        }
    }
}

/// The row the window's own buttons sit on, and at the right the one thing besides them: the Zen button, sunken while
/// Zen is on. It runs `zen.quiet`, so a click leaves.
struct ZenTitleRow: View {
    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            IconButton(
                "viewfinder", "Leave Zen, the flat page", command: "zen.quiet", active: true, ax: "zen-button"
            )
            .padding(.trailing, 10)
        }
        .frame(height: TitleBarGeometry.barHeight)
    }
}

// MARK: Sessions

struct ZenSessionRailView: View {
    @Environment(AppModel.self) private var model
    var form: ZenRailForm = .lines
    var showsKey = false

    var body: some View {
        let cards = form == .cards
        let open = model.railFolds.contains(ZenSessionRail.expandKey)
        let rail = ZenSessionRail.make(
            cards ? model.zenSessionCards : model.zenSessionLines, cap: ZenSessionRail.cap(for: form), expanded: open
        )
        // Collapsed it fits the column; open it scrolls within it, to the session in view.
        ScrollViewReader { proxy in
            ListScroll(.vertical, indicators: false) {
                VStack(alignment: .leading, spacing: cards ? 8 : 0) {
                    ForEach(rail.lines) { line in
                        Group {
                            if cards {
                                ZenSessionCardView(line: line)
                            } else {
                                ZenSessionLineView(line: line, showsKey: showsKey)
                            }
                        }
                        .id(line.id)
                    }
                    if rail.hasToggle {
                        ZenRowButton(
                            help: rail.toggleHelp, label: rail.toggleSpoken,
                            action: { model.toggleRailFold(ZenSessionRail.expandKey) }
                        ) {
                            HStack(spacing: 6) {
                                if rail.expanded { Image(systemName: "chevron.up").font(.system(size: 9)) }
                                Text(rail.toggleLabel).font(ZenType.line)
                            }
                            .foregroundStyle(rail.moreNeedYou ? Theme.ask : Theme.fg3)
                        }
                        .padding(.horizontal, cards ? 2 : 0)
                        .axID("zen-sessions-toggle")
                    }
                }
                .padding(.vertical, cards ? 10 : 6).padding(.horizontal, cards ? 10 : 0)
            }
            .onChange(of: open) {
                if open, let current = rail.lines.first(where: \.current) { proxy.scrollTo(current.id) }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .axID("zen-sessions")
    }
}

private struct ZenSessionLineView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let line: ZenSessionLine
    var showsKey = false

    var body: some View {
        HStack(spacing: 8) {
            StateGlyph(state: line.state)
            Text(line.title).font(ZenType.line).lineLimit(1).truncationMode(.tail)
                .foregroundStyle(line.needsYou ? Theme.ask : Theme.fg)
            if showsKey, let key = line.key {
                Spacer(minLength: 4)
                Text(key).font(ZenType.line).foregroundStyle(Theme.fg3)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: CGFloat(ZenColumns.lineHeight), alignment: .leading)
        .background(line.current ? Theme.fg.opacity(ZenInk.currentTint(dark: scheme == .dark)) : Color.clear)
        .contentShape(Rectangle())
        // hover-exempt: Zen draws nothing on hover, by design
        .onTapGesture { model.clickSession(line.id) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spoken)
        .accessibilityAddTraits(line.current ? [.isButton, .isSelected] : .isButton)
    }
}

/// Under 800 points: the session in view and `2 of 12`, one row at the top.
struct ZenSessionsRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let row = ZenSessionRail.row(model.zenSessionLines) {
            HStack(spacing: 8) {
                StateGlyph(state: row.line.state)
                Text(row.line.title).font(ZenType.line).lineLimit(1)
                    .foregroundStyle(row.line.needsYou ? Theme.ask : Theme.fg)
                Spacer(minLength: 8)
                Text(row.position).font(ZenType.line).foregroundStyle(Theme.fg3)
            }
            .padding(.horizontal, 12)
            .frame(height: CGFloat(ZenColumns.lineHeight) + 8)
            .background(Theme.fg.opacity(ZenInk.currentTint(dark: scheme == .dark)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(row.line.spoken), session \(row.position)")
            .axID("zen-sessions-row")
        }
    }
}

// MARK: Context

struct ZenContextRailView: View {
    @Environment(AppModel.self) private var model
    var form: ZenRailForm = .lines

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let context = model.zenContext, !context.isEmpty, let session = model.currentSession {
                if form == .cards { ZenCardsContext(context: context) } else { linesContext(context) }
                if !context.finished.isEmpty {
                    ZenFoldGroup(
                        group: .closed,
                        count: context.finished.total,
                        session: session.id,
                        cards: form == .cards,
                        word: context.finished.lines.allSatisfy(\.merged) ? "merged" : "merged or closed"
                    ) {
                        ForEach(context.finished.lines) { line in
                            ZenLinkLineView(
                                link: .pull(line.ref), glyph: line.glyph, number: line.number, title: line.title,
                                tint: line.merged ? Theme.ask : Theme.err, spoken: line.spoken
                            )
                        }
                        ZenMoreLine(more: context.finished.more, what: "closed pull requests", command: "rail.pulls")
                    }
                    .padding(.bottom, form == .cards ? 4 : 12)
                }
                if !context.issues.isEmpty {
                    ZenFoldGroup(
                        group: .issues,
                        count: context.issues.total,
                        session: session.id,
                        cards: form == .cards
                    ) {
                        ForEach(context.issues.lines) { line in
                            ZenLinkLineView(
                                link: .issue(line.ref), glyph: line.glyph, number: line.number, title: line.title,
                                tint: line.closed ? Theme.ask : Theme.done, spoken: line.spoken
                            )
                        }
                        ZenMoreLine(more: context.issues.more, what: "issues", command: "rail.issues")
                    }
                    .padding(.bottom, form == .cards ? 4 : 12)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, form == .cards ? 10 : 6).padding(.horizontal, form == .cards ? 10 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .axID("zen-context")
    }

    /// The lines of the built rail: the summary sentence, `#44 ✗ 3/5`, `3/9 step`, `⚑ 2 loose ends`.
    @ViewBuilder private func linesContext(_ context: ZenContext) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let summary = context.summary {
                ZenRowButton(
                    help: Clicks.help(CommandInvocation(name: "rail.timeline")),
                    label: "Summary: \(summary). Opens the timeline", wraps: true,
                    action: { model.clickHint(CommandInvocation(name: "rail.timeline")) }
                ) {
                    Text(summary).font(ZenType.line).foregroundStyle(Theme.fg3)
                        .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 2)
                }
                .padding(.bottom, 10)
            }
            if !context.pulls.lines.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(context.pulls.lines) { ZenPullLineView(line: $0) }
                    if context.pulls.more > 0 {
                        ZenRowButton(
                            help: "Every pull request in a popout",
                            label: "\(context.pulls.more) more pull requests",
                            action: { model.clickHint(CommandInvocation(name: "rail.pulls")) }
                        ) {
                            Text("+\(context.pulls.more)").font(ZenType.line).foregroundStyle(Theme.fg3)
                        }
                    }
                }
                .padding(.bottom, 12)
            }
            if let plan = context.plan { ZenPlanLineView(plan: plan).padding(.bottom, 12) }
            if context.looseEnds > 0 {
                ZenRowButton(
                    help: Clicks.help(CommandInvocation(name: "helpers.loose")),
                    label: context.looseEnds == 1 ? "1 loose end" : "\(context.looseEnds) loose ends",
                    action: { model.clickHint(CommandInvocation(name: "helpers.loose")) }
                ) {
                    Text("⚑ \(context.looseEnds) loose end\(context.looseEnds == 1 ? "" : "s")")
                        .font(ZenType.line).foregroundStyle(Theme.fg3).lineLimit(1)
                }
                .padding(.bottom, 12)
            }
        }
    }
}

/// A line of the context rail that can be clicked and is never needed: a button with no chrome (so the keyboard
/// reaches it and VoiceOver reads it), the pointing hand, and a sunken wash under the pointer. Nothing else about it
/// changes with the pointer.
struct ZenRowButton<Content: View>: View {
    let help: String
    let label: String
    var wraps = false
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: action) {
            content
                .padding(.horizontal, 12)
                .frame(
                    maxWidth: .infinity, minHeight: wraps ? 0 : CGFloat(ZenColumns.lineHeight), alignment: .leading
                )
        }
        .buttonStyle(ZenRowStyle())
        .help(help)
        .accessibilityLabel(label)
    }
}

struct ZenRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ZenRowBody(configuration: configuration)
    }

    private struct ZenRowBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.colorScheme) private var scheme
        @State private var hovering = false

        var body: some View {
            configuration.label
                .contentShape(Rectangle())
                .background(Theme.fg
                    .opacity(hovering || configuration.isPressed ? ZenInk.hoverWash(dark: scheme == .dark) : 0))
                .onHover { hovering = $0 }
                .pointerStyle(.link)
        }
    }
}

/// `▸ 96 closed`: a line that opens a list under it; remembered per session (`ZenGroup.foldKey`).
private struct ZenFoldGroup<Lines: View>: View {
    @Environment(AppModel.self) private var model
    let group: ZenGroup
    let count: Int
    let session: String
    var cards = false
    /// What a card's fold calls the finished pull requests (`merged`).
    var word = "merged"
    @ViewBuilder let lines: Lines

    var body: some View {
        let key = group.foldKey(session: session)
        let open = model.railFolds.contains(key)
        VStack(alignment: .leading, spacing: 0) {
            ZenRowButton(
                help: open ? "Fold" : "Show", label: group.spoken(count: count, open: open),
                action: { model.toggleRailFold(key) }
            ) {
                Text(cards ? group.cardLabel(count: count, open: open, word: word) : group.label(
                    count: count,
                    open: open
                ))
                .font(ZenType.line).foregroundStyle(Theme.fg3).lineLimit(1)
            }
            .accessibilityAddTraits(.isButton)
            if open { lines }
        }
    }
}

private struct ZenMoreLine: View {
    @Environment(AppModel.self) private var model
    let more: Int
    let what: String
    let command: String

    var body: some View {
        if more > 0 {
            ZenRowButton(
                help: "Every one in a popout", label: "\(more) more \(what)",
                action: { model.clickHint(CommandInvocation(name: command)) }
            ) {
                Text("+\(more)").font(ZenType.line).foregroundStyle(Theme.fg3)
            }
        }
    }
}

/// A closed PR or a linked issue: `#44 ◆ title`, which opens on GitHub; the right-click menu is the Inspector's.
private struct ZenLinkLineView: View {
    @Environment(AppModel.self) private var model
    let link: SessionLink
    let glyph: String
    let number: Int
    let title: String
    let tint: Color
    let spoken: String

    var body: some View {
        ZenRowButton(
            help: "\(link.url)\nClick opens it on GitHub; right-click for more", label: spoken,
            action: { model.open(link, browser: true) }
        ) {
            HStack(spacing: 6) {
                Text(verbatim: "#\(number)").foregroundStyle(Theme.fg)
                Text(glyph).foregroundStyle(tint)
                if !title.isEmpty { Text(title).foregroundStyle(Theme.fg3).truncationMode(.tail) }
            }
            .font(ZenType.line).lineLimit(1)
        }
        .rightClickMenu { model.rightClickNamed() } _: {
            switch link {
            case let .pull(ref): model.pullMenu(ref, place: .inspector)
            case let .issue(ref): ContextMenus.issue(ref)
            case .repo: []
            }
        }
    }
}

private struct ZenPullLineView: View {
    @Environment(AppModel.self) private var model
    let line: ZenPullLine

    var body: some View {
        if let ref = line.ref {
            // The Inspector's PR card: a click opens it on GitHub, the right-click menu does the rest.
            ZenRowButton(
                help: "\(ref.url)\nClick opens it on GitHub; right-click for more", label: line.spoken,
                action: { model.open(.pull(ref), browser: true) }
            ) { content }
                .rightClickMenu { model.rightClickNamed() } _: { model.pullMenu(ref, place: .inspector) }
        } else {
            content.padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: CGFloat(ZenColumns.lineHeight), alignment: .leading)
                .accessibilityElement(children: .ignore).accessibilityLabel(line.spoken)
        }
    }

    private var content: some View {
        HStack(spacing: 6) {
            Text(verbatim: "#\(line.number)").foregroundStyle(Theme.fg)
            Text(line.mark.glyph).foregroundStyle(color)
            if !line.note.isEmpty { Text(line.note).foregroundStyle(Theme.fg3) }
        }
        .font(ZenType.line).lineLimit(1)
    }

    private var color: Color { line.mark.zenColor }
}

private struct ZenPlanLineView: View {
    @Environment(AppModel.self) private var model
    let plan: ZenPlanLine

    var body: some View {
        ZenRowButton(
            help: Clicks.help(CommandInvocation(name: "pane.plan")), label: plan.spoken,
            action: { model.clickHint(CommandInvocation(name: "pane.plan")) }
        ) {
            HStack(spacing: 6) {
                Text(plan.fraction)
                Text(plan.step).foregroundStyle(plan.tone == .rest ? Theme.fg3 : tint)
            }
            .font(ZenType.line).lineLimit(1).truncationMode(.tail)
            .foregroundStyle(plan.tone == .rest ? Theme.fg : tint)
        }
    }

    private var tint: Color { plan.tone == .waiting ? Theme.ask : Theme.busy }
}

// MARK: The status line

/// The mode pill (always), the session key, `repo / branch`, and at the right at most one thing: an ask, a failing
/// check or a message; with no context rail, the chips instead.
struct ZenStatusLineView: View {
    @Environment(AppModel.self) private var model
    let columns: ZenColumns
    /// The empty field either side of the composition: the row's items align to the composition's edges, not the
    /// window's.
    var gutter: Double = 0

    var body: some View {
        let line = model.zenStatusLine(columns: columns)
        HStack(spacing: 12) {
            ModePill(text: line.mode, color: Theme.modeColor(model.modeName))
                .accessibilityLabel("Mode \(line.mode.lowercased())")
                .axID("zen-mode")
            if let key = line.key { Text(key).foregroundStyle(Theme.fg3).accessibilityLabel("Session \(key)") }
            if let crumb = line.crumb {
                Text(crumb).foregroundStyle(Theme.fg3).lineLimit(1).truncationMode(.head)
            }
            Spacer(minLength: 8)
            // The Run split of the title bar's slot, as glyphs: the same faces, keys and picker (`ToolbarSlot` decides
            // whether the session has anything to run).
            if ToolbarSlot.content(tab: model.toolbarTab, hasRun: model.runControl != nil) == .run {
                ToolbarRunSplit(dropWord: false, zen: true)
            }
            ForEach(line.chips) { chip in
                Text(chip.text).foregroundStyle(color(chip.kind)).accessibilityLabel(chip.spoken)
            }
            if let item = line.attention {
                Text(item.text).foregroundStyle(color(item.kind)).lineLimit(1).accessibilityLabel(item.spoken)
            }
            UpdateDot(state: line.update, withWord: true)
        }
        .font(Theme.mono(12))
        .frame(height: 28).padding(.horizontal, 14 + CGFloat(gutter))
        .task(id: model.currentSession?.id) { model.readTasksForControl() }
        .axID("zen-status")
    }

    private func color(_ kind: ZenChip.Kind) -> Color {
        switch kind {
        case .ask: Theme.ask
        case .failingPull: Theme.err
        case .looseEnds: Theme.block
        }
    }

    private func color(_ kind: ZenStatusLine.Attention.Kind) -> Color {
        switch kind {
        case .notice: Theme.fg3
        case .ask: Theme.ask
        case .failingCheck: Theme.err
        }
    }
}
