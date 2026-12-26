import HeedCore
import SwiftUI

/// ⌃Tab's switcher: the sessions in the order you used them, the one the walk stands on sunken, over the window while
/// ⌃ is held. Letting go goes there, ⎋ stays (`RecencyCycle`). It has no hit testing: it is driven from the keyboard.
struct RecencySwitcher: View {
    @Environment(AppModel.self) private var model
    /// More than this many sessions show a window of them around the walk.
    static let rows = 9

    var body: some View {
        if let cycle = model.mruCycle {
            let sessions = model.recencyCycleSessions
            let window = Self.window(count: sessions.count, at: cycle.index)
            VStack(alignment: .leading, spacing: 2) {
                Text("Sessions, last used first").font(Theme.ui(11.5, weight: .medium)).foregroundStyle(Theme.fg3)
                    .padding(.horizontal, 10).padding(.bottom, 4)
                if window.lowerBound > 0 { more(window.lowerBound) }
                ForEach(window, id: \.self) { index in
                    if sessions.indices.contains(index) {
                        row(sessions[index], target: index == cycle.index, current: index == 0)
                    }
                }
                if window.upperBound < sessions.count { more(sessions.count - window.upperBound) }
                Text("release ⌃ to switch  ·  ⇥ older  ⇧⇥ newer  ·  ⎋ stay")
                    .font(Theme.ui(11)).foregroundStyle(Theme.fg4).padding(.horizontal, 10).padding(.top, 6)
            }
            .padding(10)
            .frame(width: 380, alignment: .leading)
            .popoverBox(radius: 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
            .transition(.opacity)
            .axID("recency-switcher")
        }
    }

    /// The rows to show: all of them, or `rows` of them with `index` inside.
    static func window(count: Int, at index: Int) -> Range<Int> {
        guard count > rows else { return 0 ..< count }
        let start = min(max(index - rows / 2, 0), count - rows)
        return start ..< start + rows
    }

    private func more(_ count: Int) -> some View {
        Text("\(count) more").font(Theme.ui(11)).foregroundStyle(Theme.fg4).padding(.horizontal, 10)
    }

    private func row(_ session: Session, target: Bool, current: Bool) -> some View {
        HStack(spacing: 10) {
            SessionAvatar(session: session, size: 24)
                .overlay(alignment: .bottomTrailing) {
                    StateBadge(state: session.state.state).scaleEffect(0.8).offset(x: 5, y: 5)
                }
            if let id = session.shortID { SessionIDChip(id: id, selected: target) }
            Text(session.title).font(Theme.ui(13, weight: target ? .semibold : .regular)).foregroundStyle(Theme.fg)
                .lineLimit(1)
            Spacer(minLength: 4)
            if current { Text("now").font(Theme.ui(11)).foregroundStyle(Theme.fg3) }
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .heedSelected(target, radius: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(session.title)\(target ? ", selected" : "")")
    }
}
