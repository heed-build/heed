import HeedCore
import SwiftUI

// Zen, the flat page (`HeedCore/Zen/ZenColumns` decides what is shown): the same three columns and a status line,
// all of it always on screen. One flat field, one font, two text tones; colour is for state only. Nothing here is
// revealed by the pointer. Design: design-r2/narrow-zen round 4, variant Z-B.

private enum ZenType {
    static let size: CGFloat = 11.5
    static var line: Font { Theme.mono(size) }
}

/// The window in Zen: the bare title row, the sessions, the terminal, the context, the status line.
struct ZenPage<Center: View>: View {
    let width: CGFloat
    let showsRails: Bool
    @ViewBuilder let center: Center

    var body: some View {
        let columns = ZenColumns.at(width: Double(width))
        VStack(spacing: 0) {
            ZenTitleRow()
            if showsRails, columns.sessionsRow { ZenSessionsRow().zenHairline(.horizontal) }
            HStack(spacing: 0) {
                if showsRails, columns.sessionsRail > 0 {
                    ZenSessionRailView().frame(width: CGFloat(columns.sessionsRail)).zenHairline(.vertical)
                }
                center.frame(maxWidth: .infinity, maxHeight: .infinity)
                if showsRails, columns.contextRail > 0 {
                    ZenContextRailView().frame(width: CGFloat(columns.contextRail))
                        .zenHairline(.vertical, leading: true)
                }
            }
            ZenStatusLineView(columns: showsRails ? columns : .bare)
        }
        .background(Theme.zenField)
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

    var body: some View {
        let rail = ZenSessionRail.make(model.zenSessionLines)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rail.lines) { line in ZenSessionLineView(line: line) }
            if rail.more > 0 {
                Text("+\(rail.more)").font(ZenType.line)
                    .foregroundStyle(rail.moreNeedYou ? Theme.ask : Theme.fg3)
                    .padding(.horizontal, 12).frame(height: CGFloat(ZenColumns.lineHeight))
                    .accessibilityLabel(
                        "\(rail.more) more sessions\(rail.moreNeedYou ? ", some of them need you" : "")"
                    )
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .frame(maxHeight: .infinity, alignment: .top)
        .axID("zen-sessions")
    }
}

private struct ZenSessionLineView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let line: ZenSessionLine

    var body: some View {
        HStack(spacing: 8) {
            StateGlyph(state: line.state)
            Text(line.title).font(ZenType.line).lineLimit(1).truncationMode(.tail)
                .foregroundStyle(line.needsYou ? Theme.ask : Theme.fg)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let context = model.zenContext, !context.isEmpty {
                if let summary = context.summary {
                    Text(summary).font(ZenType.line).foregroundStyle(Theme.fg3)
                        .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12).padding(.bottom, 12)
                }
                if !context.pulls.lines.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(context.pulls.lines) { ZenPullLineView(line: $0) }
                        if context.pulls.more > 0 {
                            Text("+\(context.pulls.more)").font(ZenType.line).foregroundStyle(Theme.fg3)
                                .padding(.horizontal, 12).frame(height: CGFloat(ZenColumns.lineHeight))
                                .accessibilityLabel("\(context.pulls.more) more pull requests")
                        }
                    }
                    .padding(.bottom, 12)
                }
                if let plan = context.plan { ZenPlanLineView(plan: plan).padding(.bottom, 12) }
                if context.looseEnds > 0 {
                    Text("⚑ \(context.looseEnds) loose end\(context.looseEnds == 1 ? "" : "s")")
                        .font(ZenType.line).foregroundStyle(Theme.fg3).lineLimit(1)
                        .padding(.horizontal, 12).frame(height: CGFloat(ZenColumns.lineHeight))
                        .accessibilityLabel(context.looseEnds == 1 ? "1 loose end" : "\(context.looseEnds) loose ends")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .axID("zen-context")
    }
}

private struct ZenPullLineView: View {
    let line: ZenPullLine

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: "#\(line.number)").foregroundStyle(Theme.fg)
            Text(line.mark.glyph).foregroundStyle(color)
            if !line.note.isEmpty { Text(line.note).foregroundStyle(Theme.fg3) }
        }
        .font(ZenType.line).lineLimit(1)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: CGFloat(ZenColumns.lineHeight), alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spoken)
    }

    private var color: Color {
        switch line.mark {
        case .failing: Theme.err
        case .changes: Theme.block
        case .running: Theme.busy
        case .ready: Theme.done
        case .waiting: Theme.fg3
        }
    }
}

private struct ZenPlanLineView: View {
    let plan: ZenPlanLine

    var body: some View {
        HStack(spacing: 6) {
            Text(plan.fraction)
            Text(plan.step).foregroundStyle(plan.tone == .rest ? Theme.fg3 : tint)
        }
        .font(ZenType.line).lineLimit(1).truncationMode(.tail)
        .foregroundStyle(plan.tone == .rest ? Theme.fg : tint)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: CGFloat(ZenColumns.lineHeight), alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plan.spoken)
    }

    private var tint: Color { plan.tone == .waiting ? Theme.ask : Theme.busy }
}

// MARK: The status line

/// The mode pill (always), the session key, `repo / branch`, and at the right at most one thing: an ask, a failing
/// check or a message; with no context rail, the chips instead.
struct ZenStatusLineView: View {
    @Environment(AppModel.self) private var model
    let columns: ZenColumns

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
            ForEach(line.chips) { chip in
                Text(chip.text).foregroundStyle(color(chip.kind)).accessibilityLabel(chip.spoken)
            }
            if let item = line.attention {
                Text(item.text).foregroundStyle(color(item.kind)).lineLimit(1).accessibilityLabel(item.spoken)
            }
        }
        .font(Theme.mono(12))
        .frame(height: 28).padding(.horizontal, 14)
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
