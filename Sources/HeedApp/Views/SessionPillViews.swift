import HeedCore
import SwiftUI

// The narrow top: one glass pill in the title bar for the session you are in, and a popover under it for the others
// (and, at its top, the views). What they say and when is `HeedCore/Sessions/SessionPill`; the pointer's and the
// keyboard's part is `AppModel+SessionPill`.

/// The pill. It takes the place of the view tabs below the width where they yield, so it also names the view when the
/// one on screen is not Sessions (Browse, Goals, Settings), where the session is not what you are looking at.
struct SessionPillView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The window's width (what the note and the tile depend on) and the pill's own.
    let windowWidth: CGFloat
    let width: CGFloat
    @State private var pulsing = false

    private var onSessions: Bool { model.view.tab == .sessions && !model.settingsShown }

    var body: some View {
        let content = SessionPill.content(
            current: model.currentSession, sessions: model.sessions, width: Double(windowWidth)
        )
        let showsSession = onSessions && !content.isEmpty
        let ink = tint(content)
        HStack(spacing: 8) {
            glyph(content, showsSession: showsSession)
            VStack(alignment: .leading, spacing: 0) {
                Text(showsSession ? content.title : viewTitle)
                    .font(Theme.ui(13, weight: .semibold)).foregroundStyle(showsSession ? ink : Theme.fg)
                    .lineLimit(1).truncationMode(.tail)
                if showsSession, let note = content.note {
                    Text(note).font(Theme.ui(11)).foregroundStyle(content.needsYou ? ink : Theme.fg3).lineLimit(1)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 2)
            if showsSession {
                if content.showsTile, let repo = content.repo {
                    OrgTile(org: repo.org, color: repo.color, size: 18).help(repo.slug)
                }
                if let id = content.shortID { SessionIDChip(id: id, selected: false) }
            }
            if content.hasOthers || !showsSession {
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.fg3)
            }
        }
        .padding(.leading, 13).padding(.trailing, 11)
        .frame(width: width, height: CGFloat(SegmentedMetrics.trackHeight))
        .chromeGlass(in: Capsule(style: .continuous)) { SegmentedTrack() }
        .contentShape(Capsule(style: .continuous))
        .tap(radius: CGFloat(SegmentedMetrics.trackHeight) / 2) { model.clickSessionPill() }
        .onHover { model.hoverSessionPill(inside: $0) }
        .overlay(alignment: .topTrailing) { badge(content.badge) }
        .anchorPreference(key: RailAnchorKey.self, value: .bounds) { ["sessionpill": $0] }
        .onChange(of: content.badge) { old, new in
            guard new > old, !reduceMotion else { return }
            pulsing = true
            withAnimation(.easeOut(duration: 0.9)) { pulsing = false }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(content, showsSession: showsSession))
        .accessibilityAddTraits(.isButton)
        .shotRegion(.viewTabs)
        .axID("session-pill")
    }

    private var viewTitle: String { model.settingsShown ? "Settings" : model.view.tab.tabTitle }

    private func tint(_ content: SessionPill.Content) -> Color {
        guard content.needsYou else { return Theme.fg }
        return content.state == .asking ? Theme.ask : Theme.block
    }

    @ViewBuilder private func glyph(_ content: SessionPill.Content, showsSession: Bool) -> some View {
        if showsSession {
            StateGlyph(state: content.state, guessed: content.guessed, size: 13)
        } else {
            let id = model.settingsShown ? nil : MainSwitcher.item(model.view.tab.rawValue)?.glyph
            Image(systemName: id ?? "gearshape").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.fg2)
                .frame(width: 13, height: 13)
        }
    }

    /// The other sessions that need you, as a purple count on the pill's corner. It rings once when it grows.
    @ViewBuilder private func badge(_ count: Int) -> some View {
        if count > 0 {
            Text("\(count)").font(Theme.mono(11, weight: .bold)).foregroundStyle(.white)
                .frame(minWidth: 18, minHeight: 18)
                .background(Circle().fill(Theme.ask))
                .overlay(Circle().strokeBorder(Theme.ask, lineWidth: 1.5).scaleEffect(pulsing ? 1 : 1.9)
                    .opacity(pulsing ? 0.9 : 0))
                .offset(x: 3, y: -5)
                .allowsHitTesting(false)
                .help(
                    "\(count) other \(count == 1 ? "session needs" : "sessions need") you: \(model.keyText(for: "session.attention")) goes to the next"
                )
                .axID("session-pill-badge")
        }
    }

    private func label(_ content: SessionPill.Content, showsSession: Bool) -> String {
        var parts = [showsSession ? content.title : viewTitle]
        if showsSession { parts.append(content.state.rawValue) }
        if content.badge > 0 { parts.append("\(content.badge) other needs you") }
        return parts.joined(separator: ", ")
    }
}

// MARK: The popover

/// The popover under the pill, over everything else in the window: the views first, then the sessions. Hover keeps it
/// open and the pointer leaving closes it after the grace (`HoverFlyout`); a click on the pill pins it, and a pinned
/// popover takes the keys (`SessionPillPicker`) until ⎋, a choice or a click away.
struct SessionPillLayer: View {
    @Environment(AppModel.self) private var model
    let anchor: Anchor<CGRect>?

    static let width: CGFloat = 380

    var body: some View {
        if model.sessionPill.isOpen, model.sessionPillShown, let anchor {
            GeometryReader { proxy in
                let rect = proxy[anchor]
                let width = min(Self.width, proxy.size.width - 2 * CGFloat(Gutters.gap))
                let x = min(max(rect.minX, CGFloat(Gutters.gap)), proxy.size.width - width - CGFloat(Gutters.gap))
                ZStack(alignment: .topLeading) {
                    if model.sessionPill.hover.pinned {
                        // hover-exempt: a backdrop that closes the popover, not a control
                        Color.clear.contentShape(Rectangle()).onTapGesture { model.closeSessionPill() }
                    }
                    SessionPillPopover(width: width)
                        .offset(x: x, y: rect.maxY + 6)
                        .transition(.opacity)
                }
            }
        }
    }
}

struct SessionPillPopover: View {
    @Environment(AppModel.self) private var model
    let width: CGFloat

    var body: some View {
        let listing = model.sessionPillListing
        let picker = model.sessionPill.picker
        let current = model.currentSession?.id
        let sunk = picker.cursor ?? listing.rows.firstIndex { $0.current }
        VStack(alignment: .leading, spacing: 4) {
            switcher
            if listing.total > 1 || picker.filtering {
                Theme.hairline.frame(height: 1).padding(.vertical, 4)
                if picker.filtering { filterField(picker.query) }
                if listing.rows.isEmpty {
                    Text("No session matches").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                }
                ForEach(Array(listing.rows.enumerated()), id: \.element.id) { index, row in
                    SessionPillRow(row: row, sunk: index == sunk, isCurrent: row.id == current)
                }
                if let more = listing.moreText(filtering: picker.filtering) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(Theme.fg3)
                            .frame(width: 16)
                        Text(more).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                }
                keys
            }
        }
        .padding(8)
        .frame(width: width, alignment: .leading)
        .popoverBox(radius: 18)
        .onHover { inside in
            if inside { model.sessionPill.hover.enterFlyout() } else { model.sessionPill.hover.leaveFlyout() }
        }
        .axID("session-pill-popover")
    }

    /// The views, as the row of tabs they replace: a glyph over its name, the one you are in sunken.
    private var switcher: some View {
        let items = SessionPillPopover.views
        return HStack(spacing: 2) {
            ForEach(items, id: \.id) { item in
                let on = item.id == (model.settingsShown ? "settings" : model.view.tab.rawValue)
                VStack(spacing: 3) {
                    Image(systemName: item.glyph).font(.system(size: 14, weight: .medium))
                    Text(item.title).font(Theme.ui(10.5, weight: on ? .semibold : .regular)).lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(on ? Theme.fg : Theme.fg2)
                .frame(maxWidth: .infinity, minHeight: 44)
                .heedSelected(on, radius: 10)
                .contentShape(Rectangle())
                .tap(radius: 10, hover: !on) { model.chooseViewFromPill(item.command) }
                .help(item.title)
                .axID("session-pill-view-\(item.id)")
            }
        }
    }

    private func filterField(_ query: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(Theme.fg3).frame(width: 16)
            if query.isEmpty {
                Text("Filter sessions").font(Theme.ui(13)).foregroundStyle(Theme.fg4)
            } else {
                Text(query).font(Theme.ui(13)).foregroundStyle(Theme.fg)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .axID("session-pill-filter")
    }

    /// The keys that switch without the popover.
    private var keys: some View {
        HStack(spacing: 8) {
            hint(model.keyText(for: "session.mru.next"), "recent")
            hint(model.keyText(for: "session.attention"), "next ask")
            hint(model.keyText(for: "session.back"), "back")
            hint("/", "filter")
        }
        .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 2)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            KeyCap(text: key, always: true)
            Text(label).font(Theme.ui(11)).foregroundStyle(Theme.fg3).lineLimit(1)
        }
    }

    /// The views the switcher lists: the five of the title bar's row and Settings (the cog stays where it is).
    static let views: [(id: String, title: String, glyph: String, command: String)] = {
        var items = AppView.tabs.map { view in
            (
                id: view.rawValue, title: view.tabTitle, glyph: MainSwitcher.item(view.rawValue)?.glyph ?? "circle",
                command: view.tabCommand
            )
        }
        items.append((id: "settings", title: "Settings", glyph: "gearshape", command: "settings.open"))
        return items
    }()
}

private struct SessionPillRow: View {
    @Environment(AppModel.self) private var model
    let row: SessionPill.Row
    let sunk: Bool
    let isCurrent: Bool

    var body: some View {
        let tint: Color = row.needsYou ? (row.state == .asking ? Theme.ask : Theme.block) : Theme.fg
        HStack(spacing: 10) {
            StateGlyph(state: row.state, guessed: row.guessed).frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.title).font(Theme.ui(13, weight: sunk ? .semibold : .regular)).foregroundStyle(tint)
                    .lineLimit(1).truncationMode(.tail)
                if let note = row.note {
                    Text(note).font(Theme.ui(11.5)).foregroundStyle(row.needsYou ? tint : Theme.fg3).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if let repo = row.repo { OrgTile(org: repo.org, color: repo.color, size: 18).help(repo.slug) }
            if let id = row.shortID { SessionIDChip(id: id, selected: sunk) }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .heedSelected(sunk, radius: 10)
        .contentShape(Rectangle())
        .tap(radius: 10, hover: !sunk) { model.chooseSessionFromPill(row.id) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.title), \(row.state.rawValue)\(isCurrent ? ", this session" : "")")
        .axID("session-pill-row-\(row.shortID ?? row.id)")
    }
}
