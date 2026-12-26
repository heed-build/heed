import HeedCore
import SwiftUI

// The pieces the size ladder adds (`HeedCore/Zen`): the Mini card and its pill, the amber line. (The narrow top is
// `SessionPillViews`.)
// Zen's flat page is `ZenColumnsViews`. Each reads `model.zen.layout`; none holds state
// of its own that a resize could lose (the selection, the terminal and the drafts are the model's).

private struct ZenLayoutKey: EnvironmentKey { static let defaultValue = ZenLayout.standard }

extension EnvironmentValues {
    /// The ladder's rung and quiet, for any view that draws differently below Full.
    var zenLayout: ZenLayout {
        get { self[ZenLayoutKey.self] }
        set { self[ZenLayoutKey.self] = newValue }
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
