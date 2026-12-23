import HeedCore
import SwiftUI

// The pieces the size ladder and quiet mode add (`HeedCore/Zen`): the queue as a strip, the dock that rises on need,
// the Mini card and its pill, the amber line, and the quiet header. Each reads `model.zen.layout`; none holds state
// of its own that a resize could lose (the selection, the terminal and the drafts are the model's).

private struct ZenLayoutKey: EnvironmentKey { static let defaultValue = ZenLayout.standard }

extension EnvironmentValues {
    /// The ladder's rung and quiet, for any view that draws differently below Full.
    var zenLayout: ZenLayout {
        get { self[ZenLayoutKey.self] }
        set { self[ZenLayoutKey.self] = newValue }
    }
}

/// Sessions' queue as a strip over the focus, for Side (four rows) and Slim (one row and a pager). j k move through
/// it as they do through the sidebar.
struct QueueStrip: View {
    @Environment(AppModel.self) private var model
    let rows: Int

    var body: some View {
        let list = model.list
        let ordered = list.ordered
        let cursor = min(max(model.cursor, 0), max(ordered.count - 1, 0))
        // The page holding the cursor, `rows` at a time.
        let start = ordered.isEmpty ? 0 : (cursor / rows) * rows
        let page = ordered.isEmpty ? [] : Array(ordered[start ..< min(start + rows, ordered.count)])
        VStack(spacing: 0) {
            if ordered.isEmpty {
                Text("No sessions yet").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 10)
            }
            ForEach(Array(page.enumerated()), id: \.element.id) { offset, session in
                let index = start + offset
                QueueStripRow(session: session, selected: index == cursor)
            }
            if ordered.count > rows || rows == 1 {
                HStack(spacing: 6) {
                    ForEach(Array(ordered.enumerated()), id: \.element.id) { index, session in
                        Circle().fill(dot(session, selected: index == cursor)).frame(width: 5, height: 5)
                    }
                    Spacer(minLength: 0)
                    Text("\(min(cursor + 1, ordered.count)) of \(ordered.count)")
                        .font(Theme.mono(10.5)).foregroundStyle(Theme.fg3)
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
            }
        }
        .padding(.vertical, 4)
        .railIsland()
        .shotRegion(.sidebar)
        .axID("queue-strip")
    }

    private func dot(_ session: Session, selected: Bool) -> Color {
        switch session.state.state {
        case .blocked: Theme.block
        case .asking: Theme.ask
        default: selected ? Theme.fg : Theme.fg4
        }
    }
}

private struct QueueStripRow: View {
    @Environment(AppModel.self) private var model
    let session: Session
    let selected: Bool

    var body: some View {
        HStack(spacing: 8) {
            StateGlyph(state: session.state.state, guessed: session.state.source == .guessed)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.title).font(Theme.ui(13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(Theme.fg).lineLimit(1)
                if let reason = session.state.reason, !reason.isEmpty {
                    Text(reason).font(Theme.ui(11.5)).foregroundStyle(tint).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .contentShape(Rectangle())
        .rowHover(selected: selected)
        .tap(hover: false) { model.clickSession(session.id) }
    }

    private var tint: Color {
        switch session.state.state {
        case .blocked: Theme.block
        case .asking: Theme.ask
        default: Theme.fg3
        }
    }
}

/// The dock that exists only when something asks: a blocked or asking session, a goal's question. One row; the keys are
/// the commands' own as bound. It rises by itself and never takes the keys or the focus.
struct NeedsDock: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let needs = model.needsFacts
        HStack(spacing: 8) {
            if let item = model.miniItem {
                StateGlyph(state: item.state.state)
                Text(item.shortID.map { "\($0) · needs you" } ?? "needs you")
                    .font(Theme.mono(11.5)).foregroundStyle(Theme.fg2).lineLimit(1)
            }
            Spacer(minLength: 0)
            if !model.approvalGroups.isEmpty {
                DockKey(label: "Answer", command: "approvals.open", primary: true)
            }
            if needs.blocked + needs.asking > 0 {
                DockKey(label: "Next", command: "session.attention", primary: model.approvalGroups.isEmpty)
            }
            if needs.goalAsks > 0 { DockKey(label: "Goal asks", command: "asks.focus") }
        }
        .padding(.horizontal, 12).frame(height: CGFloat(ActionsDockLayout.buttonHeight + 14))
        .section()
        .axID("needs-dock")
    }
}

private struct DockKey: View {
    @Environment(AppModel.self) private var model
    let label: String
    let command: String
    var primary = false

    var body: some View {
        KeyHint(command) { Text(label).fontWeight(primary ? .semibold : .regular) }
            .font(Theme.ui(12.5))
            .foregroundStyle(primary ? Theme.ink : Theme.fg)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(primary ? Theme.inverse : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(primary ? Color.clear : Theme.line))
    }
}

/// Mini: a card for the one thing that needs you, with the keys that answer it; ⎋ collapses the window to a pill.
struct MiniCard: View {
    @Environment(AppModel.self) private var model
    let height: CGFloat

    var body: some View {
        Group {
            if MiniForm.form(height: Double(height)) == .pill { pill } else { card }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .axID("mini")
    }

    private var pill: some View {
        let needs = model.needsFacts
        return HStack(spacing: 8) {
            StateGlyph(state: model.miniItem?.state.state ?? .idle)
            Text(needs.count > 0 ? "\(needs.count) need\(needs.count == 1 ? "s" : "") you" : "nothing needs you")
                .font(Theme.ui(12.5, weight: .semibold)).foregroundStyle(needs.count > 0 ? Theme.block : Theme.fg2)
                .lineLimit(1)
            Spacer(minLength: 0)
            KeyCap(text: "esc", always: true)
        }
        // Clear of the window's own buttons, which sit on this row's centre line.
        .padding(.leading, CGFloat(TitleBarGeometry.tabsLeading(fullScreen: TitleBarButtons.shared.fullScreen)) - 6)
        .padding(.trailing, 12)
        .contentShape(Rectangle())
        .tap(hover: false) { model.toggleMiniPill() }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let item = model.miniItem {
                HStack(spacing: 6) {
                    StateGlyph(state: item.state.state)
                    Text(item.shortID ?? "").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                }
                Text(item.title).font(Theme.ui(15, weight: .semibold)).foregroundStyle(Theme.fg).lineLimit(3)
                if let reason = item.state.reason, !reason.isEmpty {
                    Text(reason).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).lineLimit(3)
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    if !model.approvalGroups
                        .isEmpty { DockKey(label: "Answer", command: "approvals.open", primary: true) }
                    DockKey(label: "Open", command: "session.attention", primary: model.approvalGroups.isEmpty)
                }
                let more = model.needsFacts.count - 1
                if more > 0 {
                    Text("\(more) more waiting").font(Theme.ui(11)).foregroundStyle(Theme.fg3)
                }
            } else {
                Spacer(minLength: 0)
                Text("Nothing needs you").font(Theme.ui(14, weight: .semibold)).foregroundStyle(Theme.fg)
                Text("A session that asks or is blocked shows here.").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                KeyCap(text: "esc", always: true)
                Text("pill").font(Theme.ui(11)).foregroundStyle(Theme.fg3)
            }
        }
        .padding(14)
        .padding(.top, CGFloat(TitleBarGeometry.barHeight) - 22)
    }
}

/// The 2 pt amber line along the window's top while something needs you in a narrow rung or in quiet. It breathes once
/// when something new does (400 ms); under Reduce Motion it is simply there.
struct AmberLine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = true

    var body: some View {
        Rectangle().fill(Theme.block)
            .frame(height: CGFloat(ZenAlert.lineHeight))
            .opacity(lit ? 1 : 0.35)
            .allowsHitTesting(false)
            .onChange(of: model.zen.breaths) {
                guard !reduceMotion else { return }
                lit = false
                withAnimation(.easeInOut(duration: ZenAlert.breath)) { lit = true }
            }
            .axID("amber-line")
    }
}

/// Quiet's header: one line naming the item, and a small state pill. The title strip comes back under the pointer.
struct QuietHeader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            if let session = model.currentSession {
                StateGlyph(state: session.state.state)
                Text(session.title).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg).lineLimit(1)
                if let reason = session.state.reason, !reason.isEmpty {
                    Text(reason).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
                }
            } else {
                Text(model.view.tab.tabTitle).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
            }
            Spacer(minLength: 0)
            let needs = model.needsFacts
            if needs.count > 0 {
                HStack(spacing: 5) {
                    StateGlyph(state: model.blockedCount > 0 ? .blocked : .asking, size: 10)
                    Text("\(needs.count)").font(Theme.mono(11.5, weight: .semibold))
                }
                .foregroundStyle(model.blockedCount > 0 ? Theme.block : Theme.ask)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill((model.blockedCount > 0 ? Theme.block : Theme.ask).opacity(0.13)))
            }
        }
        .frame(height: 28)
        .padding(.horizontal, 4)
        .axID("quiet-header")
    }
}

/// Hover regions at the window's top and left edges for quiet mode: the pointer on the top edge shows the title strip
/// (after a short pause, so a pointer heading for the system's menu bar in full screen does not trigger it), on the
/// left edge the queue. Each is `QuietReveal.edge` points thick and takes no click.
struct QuietEdges: View {
    @Environment(AppModel.self) private var model
    @State private var pending: Task<Void, Never>?

    var body: some View {
        ZStack {
            VStack(spacing: 0) { strip(.top).frame(height: CGFloat(QuietReveal.edge)); Spacer(minLength: 0) }
            HStack(spacing: 0) { strip(.left).frame(width: CGFloat(QuietReveal.edge)); Spacer(minLength: 0) }
        }
    }

    private func strip(_ zone: QuietReveal.Zone) -> some View {
        Color.clear.contentShape(Rectangle())
            .onHover { inside in
                pending?.cancel()
                guard inside else { return }
                if zone == .top {
                    pending = Task { @MainActor in
                        try? await Task.sleep(for: .seconds(QuietReveal.topDelay))
                        if !Task.isCancelled { model.zen.revealed = .top }
                    }
                } else {
                    model.zen.revealed = zone
                }
            }
    }
}

/// Goals below Medium (and in quiet): the goal list is one menu over the page. The cursor is the model's, so the
/// choice is the same one j and k make.
struct GoalSwitcher: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let goals = model.goals
        HStack(spacing: 8) {
            ShotSafeMenu {
                ForEach(Array(goals.rows.enumerated()), id: \.element.id) { index, goal in
                    Button(goal.title) { model.clickGoal(index) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(goals.selected?.title ?? "Goals").font(Theme.ui(13, weight: .semibold))
                        .foregroundStyle(Theme.fg)
                        .lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.fg3)
                }
            }
            Spacer(minLength: 0)
            Text("\(goals.rows.count) of \(goals.snapshot.goals.count)").font(Theme.mono(10.5))
                .foregroundStyle(Theme.fg3)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .axID("goal-switcher")
    }
}
