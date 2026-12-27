import HeedCore
import SwiftUI

// The collapsed Sessions rail: a column of avatar tiles in the order you used the sessions (`SessionRecency`), with a
// hover flyout for the session under the pointer. The rules (what fits, the tooltip) are
// `HeedCore/Sessions/CollapsedSessionRail`.

/// The collapsed sidebar: one tile per session, the current one first and then the ones you used before, so ⌃Tab walks
/// it top to bottom. A tile is the repo's org avatar with the session's state as a badge, and its two-letter id under
/// it.
struct SessionRail: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        GeometryReader { area in
            let current = model.currentSession?.id
            let (shown, more) = CollapsedSessionRail.visible(model.recentSessions, height: area.size.height)
            let selecting = model.sessionSelectActive
            let picks = selecting ? Set(model.selectedSessionIDs) : []
            VStack(spacing: 0) {
                IconButton("sidebar.left", "Collapse / expand sidebar", command: "sidebar.toggle") {
                    model.toggleSidebar()
                }
                .padding(.vertical, 10)
                VStack(spacing: CGFloat(CollapsedSessionRail.entryGap)) {
                    ForEach(shown) { session in
                        SessionRailTile(
                            session: session,
                            current: session.id == current,
                            picked: selecting
                                ? picks.contains(session.id) : nil
                        )
                    }
                }
                if more > 0 { overflow(more) }
                Spacer(minLength: 0)
            }
        }
        .frame(width: 48)
        .axID("session-rail")
    }

    /// `+N`: the rest of the sessions are in the open sidebar.
    private func overflow(_ more: Int) -> some View {
        Text("+\(more)").font(Theme.mono(11, weight: .semibold)).foregroundStyle(Theme.fg3)
            .frame(width: 44, height: CGFloat(CollapsedSessionRail.footerHeight))
            .contentShape(Rectangle())
            .tap(radius: 8) { model.toggleSidebar() }
            .help("\(more) more sessions: open the sidebar (\(model.keyText(for: "sidebar.toggle")))")
            .axID("session-rail-more")
    }
}

/// The repo's avatar with the state on its corner and the id under it.
private struct SessionRailTile: View {
    @Environment(AppModel.self) private var model
    let session: Session
    let current: Bool
    /// In select mode: whether the session is picked; nil outside it.
    let picked: Bool?

    var body: some View {
        let state = session.state.state
        let needsYou = state == .asking || state == .blocked
        VStack(spacing: 3) {
            SessionAvatar(session: session, size: CGFloat(CollapsedSessionRail.tileSize))
                .overlay(alignment: .bottomTrailing) {
                    Group {
                        if let picked {
                            SelectBox(on: picked)
                        } else {
                            StateBadge(state: state, guessed: session.state.source == .guessed)
                        }
                    }
                    .offset(x: 5, y: 5)
                }
            Text(session.shortID ?? "··").font(Theme.mono(11, weight: .semibold))
                .foregroundStyle(needsYou ? tint(state) : current ? Theme.fg : Theme.fg3)
        }
        .frame(width: 44, height: CGFloat(CollapsedSessionRail.entryHeight))
        .rowHover(selected: current)
        .overlay(alignment: .topLeading) {
            if let hint = model.hintLabel(for: .session(session.id)) { HintBadge(label: hint) }
        }
        .contentShape(Rectangle())
        .tap(hover: false) { model.clickSession(session.id) }
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.clickSession(session.id, insert: true) })
        .onHover { model.hoverSessionTile(session.id, inside: $0) }
        .rightClickMenu { model.rightClickSession(session.id) } _: { model.sessionMenu(session.id) }
        .help(CollapsedSessionRail.tooltip(title: session.title, repo: session.placeRepo, id: session.shortID))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(session.title), \(state.rawValue)")
        .axID("session-rail-\(session.shortID ?? session.id)")
    }

    private func tint(_ state: AgentState) -> Color { state == .asking ? Theme.ask : Theme.block }
}

/// A session's avatar: its repo's org tile (a second repo adds a small `+n`), or a speech bubble for a chat.
struct SessionAvatar: View {
    let session: Session
    let size: CGFloat

    var body: some View {
        Group {
            if let repo = session.placeRepo {
                OrgTile(org: repo.org, color: repo.color, size: size)
            } else {
                Image(systemName: "bubble.left.fill").font(.system(size: size * 0.46)).foregroundStyle(Theme.fg3)
                    .frame(width: size, height: size)
                    .background(RoundedRectangle(cornerRadius: size / 4).fill(Theme.raised))
            }
        }
        .overlay(alignment: .topTrailing) {
            if session.repos.count > 1 {
                Text("+\(session.repos.count - 1)").font(Theme.mono(9, weight: .bold)).foregroundStyle(Theme.fg)
                    .padding(.horizontal, 3)
                    .background(Capsule().fill(StateBadge.ring))
                    .offset(x: 5, y: -4)
            }
        }
    }
}

/// The state as a small mark on a corner: asks purple, blocked amber, working blue, done a green check, idle a hollow
/// ring. A ring of the canvas colour separates it from the tile.
struct StateBadge: View {
    /// The colour under a badge: the rail island's, so the ring reads as a cut-out of the tile.
    static let ring = Theme.canvas
    let state: AgentState
    var guessed = false

    var body: some View {
        let waiting = state == .asking || state == .blocked
        StateGlyph(state: state, guessed: guessed, size: waiting ? 8 : 11)
            .frame(width: 17, height: 17)
            .background(Circle().fill(Self.ring))
    }
}

// MARK: The flyout

/// The flyout of the session under the pointer, beside the rail: its card, and the sessions that need you.
struct SessionRailFlyoutLayer: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let id = model.sessionRailFlyout.open, let session = model.sessions.first(where: { $0.id == id }) {
            GeometryReader { area in
                let (shown, _) = CollapsedSessionRail.visible(model.recentSessions, height: area.size.height)
                let index = shown.firstIndex { $0.id == id } ?? 0
                // The rail is the column before this area: its right edge is a gutter to the left of the area's own.
                let tile = CGRect(
                    x: -CGFloat(Gutters.gap) - 44, y: CGFloat(CollapsedSessionRail.headerHeight)
                        + CGFloat(index) * CGFloat(CollapsedSessionRail.pitch),
                    width: 44, height: CGFloat(CollapsedSessionRail.entryHeight)
                )
                let frame = FlyoutPlacement.frame(
                    anchor: tile, size: CGSize(width: SessionRailFlyout.width, height: 0),
                    container: area.size,
                    side: .after, margin: 0
                )
                SessionRailFlyout(
                    session: session, notchAlong: CGFloat(FlyoutPlacement.notch(
                        anchor: tile,
                        frame: frame,
                        side: .after
                    ))
                )
                .offset(x: frame.minX, y: frame.minY)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .transition(.opacity)
            }
        }
    }
}

struct SessionRailFlyout: View {
    @Environment(AppModel.self) private var model
    let session: Session
    let notchAlong: CGFloat
    static let width: CGFloat = 300

    var body: some View {
        let state = session.state.state
        let phrase = SessionRowText.phrase(.init(
            state: state,
            activity: session.activity,
            reason: session.state.reason
        ))
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                SessionAvatar(session: session, size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.title).font(Theme.ui(13.5, weight: .semibold)).foregroundStyle(Theme.fg).lineLimit(2)
                    Text(session.placeRepo?.slug ?? "chat").font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
                }
                Spacer(minLength: 4)
                if let id = session.shortID { SessionIDChip(id: id, selected: false) }
            }
            HStack(spacing: 8) {
                StateGlyph(state: state, guessed: session.state.source == .guessed)
                Text(phrase?.text ?? state.rawValue).font(Theme.ui(12.5, weight: .medium))
                    .foregroundStyle(state == .asking ? Theme.ask : state == .blocked ? Theme.block : Theme.fg2)
                    .lineLimit(2)
            }
            if let message = session.lastMessage?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty {
                Text(message).font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(3)
            }
            facts
            DrawerNeedsYou()
        }
        .padding(14)
        .frame(width: Self.width, alignment: .leading)
        .popoverBox(radius: 16, notch: .leading, along: max(notchAlong, 24))
        .onHover { inside in
            if inside { model.sessionRailFlyout.enterFlyout() } else { model.sessionRailFlyout.leaveFlyout() }
        }
        .axID("session-rail-flyout")
    }

    /// Notes and PRs, in words, when there are any.
    @ViewBuilder private var facts: some View {
        let parts = [
            session.notes.isEmpty ? nil : session.notes.count == 1 ? "1 note" : "\(session.notes.count) notes",
            session.trackedPRs.isEmpty ? nil : session.trackedPRs
                .count == 1 ? "1 PR" : "\(session.trackedPRs.count) PRs",
        ].compactMap(\.self)
        if !parts.isEmpty {
            Text(parts.joined(separator: " · ")).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        }
    }
}
