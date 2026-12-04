import HeedCore
import SwiftUI

// The rail's two modals (ZOOM): the timeline, and the Pull requests and Issues popout (boards rail-timeline,
// pulls-popout and issues-popout), and the layer that draws the rail's popovers over the window.

/// The popovers beside the rail: a Summary pill's, or the ports'. A click anywhere else closes it.
struct RailPopoverLayer: View {
    @Environment(AppModel.self) private var model
    let anchors: [String: Anchor<CGRect>]

    var body: some View {
        if model.summaryFlyoutShown, let session = model.currentSession, let anchor = anchors["summary"] {
            GeometryReader { proxy in
                let rect = proxy[anchor]
                RailSummaryFlyout(session: session)
                    // Beside the card, level with its top, with a gap for the notch.
                    .offset(x: rect.minX - RailSummaryFlyout.width - 12, y: rect.minY)
            }
        }
        if let popover = model.railPopover, let session = model.currentSession {
            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    // hover-exempt: a backdrop that closes the popover, not a control
                    Color.clear.contentShape(Rectangle()).onTapGesture { model.railPopover = nil }
                    switch popover {
                    case let .pill(kind):
                        if let anchor = anchors["pills"] {
                            let rect = proxy[anchor]
                            RailPillPopover(kind: kind, summary: model.railSummary(of: session))
                                .offset(x: rect.maxX - 316, y: rect.maxY + 10)
                        }
                    case let .glancePulls(id), let .glanceRepos(id):
                        if id == session.id, let anchor = anchors["glance"] {
                            let rect = proxy[anchor]
                            let below = rect.maxY < proxy.size.height * 0.55
                            // The notch sits under the strip or pill the popover opened from.
                            let notch: Edge = below ? .top : .bottom
                            VStack(spacing: 0) {
                                if !below { Spacer(minLength: 0) }
                                Group {
                                    if case .glancePulls = popover {
                                        GlancePullsPopover(session: session, notch: notch)
                                    } else {
                                        GlanceReposPopover(session: session, notch: notch)
                                    }
                                }
                                .padding(.top, below ? rect.maxY + 6 : 0)
                                .padding(.bottom, below ? 0 : proxy.size.height - rect.minY + 6)
                                if below { Spacer(minLength: 0) }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(.leading, max(rect.minX - 6, 8))
                        }
                    case .sessionsMenu:
                        // Drawn by its own popover under the buttons.
                        EmptyView()
                    case .ports:
                        if let anchor = anchors["ports"] {
                            let rect = proxy[anchor]
                            VStack(spacing: 0) {
                                Spacer(minLength: 0)
                                RailPortsPopover(ports: model.railPorts)
                                    .padding(.bottom, proxy.size.height - rect.minY + 8)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                            .padding(.leading, rect.maxX - 330)
                        }
                    }
                }
            }
        }
    }
}

private enum ModalFrame {
    static let corner: CGFloat = 14
}

private extension View {
    func modalSurface() -> some View {
        background(RoundedRectangle(cornerRadius: ModalFrame.corner, style: .continuous).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: ModalFrame.corner, style: .continuous)
                .strokeBorder(Theme.hairline2))
            .shadow(color: Theme.shadow(0.5), radius: 30)
    }
}

/// The two modals, over a scrim, under the window's dialogs.
struct RailModalLayer: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let modal = model.railModal, let session = model.currentSession {
            ZStack(alignment: .top) {
                // hover-exempt: a scrim that closes the modal, not a control
                Theme.scrim.opacity(0.4).contentShape(Rectangle()).onTapGesture { model.railModal = nil }
                switch modal {
                case .timeline: TimelineModal(session: session).padding(.top, 70).padding(.horizontal, 60)
                case .popout: PopoutModal(session: session).padding(.top, 60).padding(.horizontal, 60)
                }
            }
        }
    }
}

// MARK: Timeline

struct TimelineModal: View {
    @Environment(AppModel.self) private var model
    let session: Session

    var body: some View {
        let events = model.timelineEvents(of: session)
        let versions = model.timelineVersions(of: session)
        let shown = model.timelineShown(of: session)
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.hairline).frame(height: 1)
            Group {
                switch model.railTimeline.tab {
                case .summary:
                    HStack(alignment: .top, spacing: 0) {
                        spine(events, shown: shown).frame(width: 376)
                        Rectangle().fill(Theme.hairline).frame(width: 1)
                        detail(versions, shown: shown)
                    }
                case .commits: commits
                case .prs: pulls
                }
            }
            .frame(maxHeight: .infinity)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            footer
        }
        .frame(maxWidth: 940, minHeight: 440, maxHeight: 560)
        .modalSurface()
        .shotRegion(.timeline)
        .axID("rail-timeline")
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(session.title).font(Theme.ui(16, weight: .semibold)).foregroundStyle(Theme.fg).lineLimit(1)
            Text("· timeline").font(Theme.ui(13)).foregroundStyle(Theme.fg3)
            Spacer(minLength: 12)
            HStack(spacing: 2) {
                ForEach(RailTimelineState.Tab.allCases, id: \.self) { tab in
                    let on = model.railTimeline.tab == tab
                    Text(tab.rawValue).font(Theme.ui(12.5, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.fg : Theme.fg2)
                        .padding(.horizontal, 12).frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(on ? Theme.raised2 : .clear))
                        .tap(radius: 8) { model.pickTimelineTab(tab) }
                }
            }
            .padding(2).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
            RailGlyphButton(symbol: "xmark", command: "rail.timeline", help: "Close")
        }
        .padding(.horizontal, 22).padding(.vertical, 16)
    }

    private func spine(_ events: [RailTimeline.Event], shown _: Int) -> some View {
        let now = model.railNow
        return ScrollViewReader { proxy in
            ListScroll {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                        spineRow(
                            event,
                            index: index,
                            last: index == events.count - 1,
                            selected: index == model.railTimeline.event,
                            now: now
                        )
                        .id(event.id)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 12)
            }
            .onChange(of: model.railTimeline.event) { _, new in
                if events.indices.contains(new) { proxy.scrollTo(events[new].id) }
            }
            .onAppear {
                let at = model.railTimeline.event
                if events.indices.contains(at) { proxy.scrollTo(events[at].id) }
            }
        }
    }

    private func spineRow(
        _ event: RailTimeline.Event,
        index: Int,
        last: Bool,
        selected: Bool,
        now _: Date
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(event.at, format: .dateTime.month(.abbreviated).day()).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                .frame(width: 44, alignment: .trailing).padding(.top, 3)
            VStack(spacing: 0) {
                Circle().fill(Self.tint(event.kind)).frame(width: selected ? 11 : 8, height: selected ? 11 : 8)
                    .overlay(Circle().strokeBorder(Theme.fg.opacity(selected ? 0.5 : 0), lineWidth: 2).padding(-3))
                    .padding(.top, 5)
                if !last { Rectangle().fill(Theme.hairline2).frame(width: 1).frame(maxHeight: .infinity) }
            }
            .frame(width: 12)
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title).font(Theme.ui(13.5, weight: .semibold)).foregroundStyle(Theme.fg)
                if let detail = event.detail {
                    Text(detail).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !event.chips.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(event.chips, id: \.self) { chip in
                            Text(chip).font(Theme.ui(11)).foregroundStyle(Theme.fg2)
                                .padding(.horizontal, 7).frame(height: 20)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.raised))
                        }
                    }
                }
            }
            .padding(.bottom, 16)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(selected ? Theme.raised.opacity(0.6) : .clear))
        .contentShape(Rectangle())
        .tap(radius: 8, hover: false) { model.pickTimelineEvent(index) }
    }

    private static func tint(_ kind: RailTimeline.Kind) -> Color {
        switch kind {
        case .started: Theme.fg3
        case .version: Theme.busy
        case .pull: Theme.block
        case .merged: Theme.done
        case .closed: Theme.err
        }
    }

    private func detail(_ versions: [LedgerVersion], shown: Int) -> some View {
        ListScroll {
            VStack(alignment: .leading, spacing: 18) {
                if let detail = RailTimeline.detail(of: versions, at: shown) {
                    HStack(spacing: 8) {
                        Text(detail.label).font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.busy)
                            .padding(.horizontal, 8).frame(height: 22)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Theme.busy.opacity(0.16)))
                        Text(written(detail)).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    }
                    if let what = detail.what {
                        block("What") {
                            Text(what).font(Theme.ui(15, weight: .medium)).foregroundStyle(Theme.fg).lineSpacing(3)
                            if let was = detail.whatWas {
                                Text(
                                    "Changed from \(detail.previousLabel ?? "the version before"): \u{201C}\(was)\u{201D}"
                                )
                                .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                            }
                        }
                    } else if let legacy = detail.legacy {
                        block("Summary") { Text(legacy).font(Theme.ui(13.5)).foregroundStyle(Theme.fg).lineSpacing(3) }
                    }
                    if let why = detail.why { block("Why") { body(why, changed: detail.whyChanged) } }
                    if !detail.affects.isEmpty || !detail.removed.isEmpty {
                        block("Affects") {
                            FlowLayout(spacing: 6, lineSpacing: 6) {
                                ForEach(detail.affects, id: \.name) { item in
                                    CalmChip(
                                        text: item.added ? "+ \(item.name)" : item.name,
                                        tint: item.added ? Theme.done : nil
                                    )
                                }
                                ForEach(detail.removed, id: \.self) { name in
                                    CalmChip(text: "− \(name)", tint: Theme.err)
                                }
                            }
                        }
                    }
                    if let how = detail.how { block("How") { body(how, changed: detail.howChanged) } }
                } else {
                    Text(
                        "No version of the summary has been written yet: one is written when its agent finishes a turn."
                    )
                    .font(Theme.ui(13)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(24).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func written(_ detail: RailTimeline.Detail) -> String {
        let date = detail.writtenAt.formatted(.dateTime.month(.abbreviated).day())
        return detail.isFirst ? "\(date) · the first version" : "\(date) · changed since \(detail.previousLabel ?? "the version before")"
    }

    private func body(_ text: String, changed: Bool) -> some View {
        Text(text).font(Theme.ui(13.5)).foregroundStyle(Theme.fg).lineSpacing(3).fixedSize(
            horizontal: false,
            vertical: true
        )
        .overlay(alignment: .leading) {
            if changed { Rectangle().fill(Theme.done.opacity(0.6)).frame(width: 2).offset(x: -10) }
        }
    }

    private func block(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            content()
        }
    }

    private var commits: some View {
        ListScroll {
            VStack(alignment: .leading, spacing: 0) {
                if model.railTimeline.commits.isEmpty {
                    Text("No commits on this branch since it left its base.").font(Theme.ui(13))
                        .foregroundStyle(Theme.fg3)
                        .padding(24)
                }
                ForEach(model.railTimeline.commits) { commit in
                    HStack(spacing: 14) {
                        Text(commit.sha).font(Theme.mono(12)).foregroundStyle(Theme.fg3)
                        Text(commit.subject).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 24).frame(height: 36)
                }
            }
            .padding(.vertical, 8)
        }
    }

    private var pulls: some View {
        let rows = model.popoutRows(of: session, tab: .pulls)
        return ListScroll {
            VStack(alignment: .leading, spacing: 0) {
                if rows.isEmpty {
                    Text("This session tracks no PR yet.").font(Theme.ui(13)).foregroundStyle(Theme.fg3).padding(24)
                }
                ForEach(rows) { row in
                    PopoutLine(row: row, selected: false, now: model.railNow)
                        .tap(radius: 6) { model.open(.pull(row.pull!), browser: true) }
                }
            }
            .padding(.vertical, 8).padding(.horizontal, 12)
        }
    }

    private var footer: some View {
        HStack(spacing: 18) {
            hint(
                model.keyText(for: "timeline.older", in: "railtimeline") + " " + model.keyText(
                    for: "timeline.newer",
                    in: "railtimeline"
                ),
                "move between versions"
            )
            hint(model.keyText(for: "overlay.close", in: "railtimeline"), "close")
            Spacer()
            HStack(spacing: 6) {
                Text("Copy as text").font(Theme.ui(12)).foregroundStyle(Theme.fg2)
                KeyCap(text: model.keyText(for: "timeline.copy", in: "railtimeline"), always: true)
            }
            .clickRuns(CommandInvocation(name: "timeline.copy"))
        }
        .padding(.horizontal, 22).frame(height: 44)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 6) {
            Text(key).font(Theme.mono(11)).foregroundStyle(Theme.fg2)
            Text(label).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        }
    }
}

// MARK: Pull requests and Issues

/// One line of the popout: a state dot, the number, the title over `repo · note`, the word and the age.
struct PopoutLine: View {
    let row: RailLists.Row
    let selected: Bool
    let now: Date

    var body: some View {
        HStack(spacing: 14) {
            Circle().fill(tint).frame(width: 7, height: 7).frame(width: 12)
            Text(verbatim: "#\(row.number)").font(Theme.mono(12)).foregroundStyle(Theme.fg3).frame(
                width: 52,
                alignment: .leading
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).font(Theme.ui(13.5, weight: .medium)).foregroundStyle(Theme.fg).lineLimit(1)
                Text([row.repo, row.note].compactMap(\.self).joined(separator: " · "))
                    .font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(row.word).font(Theme.ui(12.5)).foregroundStyle(wordTint).lineLimit(1)
            Text(RailLists.age(row.at, now: now)).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                .frame(width: 54, alignment: .trailing)
        }
        .padding(.horizontal, 10).frame(height: 52)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? Theme.raised : .clear))
        .contentShape(Rectangle())
    }

    private var tint: Color {
        switch row.state {
        case .merged: Theme.fg3
        case .closed: row.tab == .issues ? Theme.ask : Theme.err
        case .open: row.needsMe ? Theme.err : row.running ? Theme.busy : Theme.done
        }
    }

    private var wordTint: Color { row.needsMe && row.state == .open ? Theme.err : Theme.fg2 }
}

struct PopoutModal: View {
    @Environment(AppModel.self) private var model
    let session: Session

    var body: some View {
        let state = model.railPopout
        let rows = model.popoutRows(of: session, tab: state.tab)
        let groups = model.popoutGroups(of: session)
        let now = model.railNow
        VStack(spacing: 0) {
            header(rows: rows, now: now)
            chips(rows: rows)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            list(groups, cursor: state.cursor, now: now, empty: rows.isEmpty)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            footer
        }
        .frame(maxWidth: 985, minHeight: 440, maxHeight: 640)
        .modalSurface()
        .shotRegion(.popout)
        .axID("rail-popout")
    }

    private func counts(_ tab: RailLists.Tab) -> Int {
        tab == .pulls ? session.trackedPRs.count : model.issues(of: session).count
    }

    private func header(rows: [RailLists.Row], now: Date) -> some View {
        let state = model.railPopout
        return HStack(spacing: 14) {
            HStack(spacing: 2) {
                ForEach(RailLists.Tab.allCases, id: \.self) { tab in
                    let on = state.tab == tab
                    HStack(spacing: 6) {
                        Text(tab.title)
                        Text("\(counts(tab))").foregroundStyle(on ? Theme.fg2 : Theme.fg3)
                    }
                    .font(Theme.ui(12.5, weight: on ? .semibold : .regular)).foregroundStyle(on ? Theme.fg : Theme.fg2)
                    .padding(.horizontal, 12).frame(height: 30)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? Theme.raised2 : .clear))
                    .tap(radius: 8) { model.pickPopoutTab(tab) }
                }
            }
            .padding(2).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
            filter
            if state.tab == .pulls, let checked = RailLists.checked(rows, now: now) {
                Text(checked).font(Theme.ui(12)).foregroundStyle(Theme.fg2)
            }
            Spacer(minLength: 0)
            Group {
                if model.refreshingTracked {
                    ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 26, height: 26)
                } else {
                    RailGlyphButton(
                        symbol: "arrow.clockwise",
                        command: "refresh.pulls",
                        help: "Read every PR and issue again"
                    )
                }
            }
            RailGlyphButton(symbol: "xmark", command: state.tab == .pulls ? "rail.pulls" : "rail.issues", help: "Close")
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
    }

    /// The popout's own field, drawn like the shared filter control (36 pt, a count slot that never moves, the ring
    /// the only change on focus). The control itself is bound to a list's own filter state, so it is not used here.
    private var filter: some View {
        let state = model.railPopout
        let rows = model.popoutRows(of: session, tab: state.tab)
        let shown = model.popoutGroups(of: session).flatMap(\.rows).count
        let narrowed = !state.filter.isEmpty || state.chip != .all
        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Theme.fg3)
            if state.filter.isEmpty, !state.typing {
                Text("Filter").font(Theme.ui(13)).foregroundStyle(Theme.fg3)
            } else {
                Text(state.filter.text + (state.typing ? "\u{258F}" : "")).font(Theme.ui(13)).foregroundStyle(Theme.fg)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text(state.typing || narrowed ? "\(shown) of \(rows.count)" : "\(rows.count)")
                .font(Theme.ui(12)).foregroundStyle(state.typing || narrowed ? Theme.fg2 : Theme.fg3)
                .frame(width: 58, alignment: .trailing)
        }
        .padding(.horizontal, 12).frame(width: 260, height: 36)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(state.typing ? Theme.filter : Theme.hairline, lineWidth: state.typing ? 1.5 : 1)
        )
        .clickRuns(CommandInvocation(name: "popout.filter"))
        .axID("rail-popout-filter")
    }

    private func chips(rows: [RailLists.Row]) -> some View {
        let state = model.railPopout
        return HStack(spacing: 6) {
            ForEach(RailLists.Chip.offered(for: state.tab), id: \.self) { chip in
                let on = state.chip == chip
                let count = RailLists.count(chip, in: rows)
                HStack(spacing: 5) {
                    Text(chip.title)
                    Text("\(count)").foregroundStyle(on ? Theme.fg2 : Theme.fg3)
                }
                .font(Theme.ui(12, weight: on ? .semibold : .regular)).foregroundStyle(on ? Theme.fg : Theme.fg2)
                .padding(.horizontal, 10).frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(on ? Theme.raised2 : Theme.raised.opacity(0.5)))
                .tap(radius: 8) { model.pickPopoutChip(chip) }
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Text("Group: state").font(Theme.ui(12)).foregroundStyle(Theme.fg2)
            }
        }
        .padding(.horizontal, 20).padding(.bottom, 12)
    }

    private func list(_ groups: [RailLists.Group], cursor: Int, now: Date, empty: Bool) -> some View {
        var offset = 0
        let numbered: [(group: RailLists.Group, start: Int)] = groups.map { group in
            defer { offset += group.rows.count }
            return (group, offset)
        }
        return ScrollViewReader { proxy in
            ListScroll {
                VStack(alignment: .leading, spacing: 4) {
                    if groups.isEmpty {
                        Text(empty ? "Nothing tracked here yet." : "Nothing matches.")
                            .font(Theme.ui(13)).foregroundStyle(Theme.fg3).padding(20)
                    }
                    ForEach(numbered, id: \.group.id) { entry in
                        Text(entry.group.heading).font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.fg2)
                            .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 4)
                        ForEach(Array(entry.group.rows.enumerated()), id: \.element.id) { index, row in
                            PopoutLine(row: row, selected: entry.start + index == cursor, now: now)
                                .id(row.id)
                                .tap(radius: 8, hover: false) { model.openPopoutRow(at: entry.start + index) }
                        }
                    }
                }
                .padding(.horizontal, 12).padding(.bottom, 10)
            }
            .onChange(of: cursor) { _, new in
                if let row = groups.flatMap(\.rows).dropFirst(new).first { proxy.scrollTo(row.id) }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var footer: some View {
        func key(_ command: String) -> String { model.keyText(for: command, in: "railpopout") }
        return HStack(spacing: 20) {
            hint("\(key("popout.down")) \(key("popout.up"))", "move")
            hint(key("popout.open"), "open")
            hint(key("popout.filter"), "filter")
            hint(key("popout.chip"), "chip")
            hint(key("refresh.pulls"), "refresh")
            hint(key("overlay.close"), "close")
            Spacer()
        }
        .padding(.horizontal, 20).frame(height: 44)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 6) {
            Text(key).font(Theme.mono(11)).foregroundStyle(Theme.fg2)
            Text(label).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        }
    }
}
