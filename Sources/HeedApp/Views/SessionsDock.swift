import HeedCore
import SwiftUI

/// The Sessions right rail's foot: the shared `ActionsDock` with Open diff, Second opinion, Tackle loose ends and
/// Park as a 2 by 2, the tab carrying the session's id and live state, and two collapsible chips under the tab line,
/// ports (green) and loose ends (amber). A chip opens its list inside the dock; the tab opens the agent's events. All
/// are closed to start with, and a chip with nothing behind it is not drawn (boards review4, "Sessions dock").
struct SessionsDock: View {
    @Environment(AppModel.self) private var model
    let session: Session
    private enum Section: String { case ports, looseEnds, events }

    /// What is open inside the dock; one list at a time. Kept on the model, so it survives a redraw and a shot can set
    /// it.
    private var open: Section? {
        get { model.sideHelper.dockOpen.flatMap(Section.init(rawValue:)) }
        nonmutating set { model.sideHelper.dockOpen = newValue?.rawValue }
    }

    var body: some View {
        let ports = model.railPorts
        let ends = model.sideHelper.looseEnds[session.id] ?? []
        let chips = SessionDock.chips(ports: ports.count, looseEnds: ends.count)
        let shown = shown(chips)
        ActionsDock(
            tab: tab, actions: SessionDock.actions(parked: session.parked, looseEnds: ends.count, opinion: opinion),
            target: .session(session.id), tabAction: { toggle(.events) }, grown: shown != nil, chips: !chips.isEmpty,
            under: { room in
                if !chips.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(chips) { chip in
                            DockChipView(chip: chip, open: shown == section(chip.kind)) { toggle(section(chip.kind)) }
                        }
                        Spacer(minLength: 0)
                    }
                }
                if let shown {
                    CappedScroll(cap: room) { list(shown, ports: ports, ends: ends) }
                }
            }
        )
        // What is left is read again when its sources change; the chip and the button count from the last reading.
        .task(id: model.sideLooseEndsKey(session)) { await model.refreshSideLooseEnds(session) }
        .onAppear { model.railDockShown(session) }
        .onChange(of: session.id) {
            open = nil
            model.railDockShown(session)
        }
        .onDisappear { model.railDockShown(nil) }
    }

    /// What the panel has to say, for the Second opinion button's tooltip: the offer at a milestone, or the verdict.
    private var opinion: String? {
        let row = model.helperRows(for: session).first { $0.id == .secondOpinions }
        return SessionDock.opinionHelp(offer: row?.note, concerns: row?.count)
    }

    private var tab: DockTab {
        let subagents = model.liveSubagents(of: session).count
        let detail = [session.state.reason, subagents > 0 ? "\(subagents) subagent\(subagents == 1 ? "" : "s")" : nil]
            .compactMap(\.self).joined(separator: " · ")
        return DockTab.of(
            id: session.shortID, state: session.state.state,
            detail: detail.isEmpty ? "The agent's latest events" : detail
        )
    }

    private func section(_ kind: DockChip.Kind) -> Section { kind == .ports ? .ports : .looseEnds }

    /// The list that is open: a chip's list folds itself once nothing is behind it.
    private func shown(_ chips: [DockChip]) -> Section? {
        guard let open else { return nil }
        if open == .events { return .events }
        let kind: DockChip.Kind = open == .ports ? .ports : .looseEnds
        return SessionDock.open(kind, among: chips) == nil ? nil : open
    }

    private func toggle(_ next: Section) { open = open == next ? nil : next }

    @ViewBuilder private func list(_ shown: Section, ports: [PortEntry], ends: [SideLooseEnd]) -> some View {
        switch shown {
        case .ports:
            VStack(alignment: .leading, spacing: 6) {
                ForEach(ports) { port in DockPortRow(port: port) }
            }
        case .looseEnds:
            VStack(alignment: .leading, spacing: 8) {
                ForEach(ends) { end in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(SessionDock.isOld(end, now: Clock.now) ? Theme.block : Theme.fg4)
                            .frame(width: 7, height: 7)
                        Text(end.title).font(Theme.ui(12.5)).foregroundStyle(Theme.fg).lineLimit(2)
                        Spacer(minLength: 0)
                    }
                }
            }
        case .events:
            AgentEventsList(session: session)
        }
    }
}

/// A port of the session's panes: its dot (live, or what answered), `:5173`, what is behind it and Open, which opens it
/// in the browser (the same open the Ports popover has).
private struct DockPortRow: View {
    @Environment(AppModel.self) private var model
    let port: PortEntry

    var body: some View {
        HStack(spacing: 8) {
            PortMark(port: port).frame(width: 13)
            Text(port.label).font(Theme.mono(12.5, weight: .semibold)).foregroundStyle(Theme.fg).fixedSize()
            Text(port.caption).font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(1)
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                Text("Open").font(Theme.ui(11.5, weight: .medium))
                Image(systemName: "arrow.up.forward.square").font(.system(size: 10))
            }
            .foregroundStyle(Theme.fg)
            .padding(.horizontal, 9).frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.dockButtonFill))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.dockButtonEdge))
            .tap(radius: 8, enabled: PortChips.opens(port)) { model.open(port: port) }
            .help(PortChips
                .opens(port) ? "Open \(PortChips.address(port)) in your browser" : "Nothing speaks HTTP here")
        }
        .help("\(PortChips.address(port))\n\(PortChips.detail(port))")
        .axID("dock-port-\(port.port)")
    }
}

/// The agent's latest events, the subagents running and what it used: what the tab opens.
private struct AgentEventsList: View {
    @Environment(AppModel.self) private var model
    let session: Session

    var body: some View {
        let log = model.events[session.id] ?? []
        let subagents = model.liveSubagents(of: session)
        VStack(alignment: .leading, spacing: 5) {
            UsageLine(session: session)
            ForEach(subagents) { subagent in
                HStack(spacing: 8) {
                    StateGlyph(state: .working)
                    Text(subagent.type ?? "subagent").foregroundStyle(Theme.fg).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(Ages.short(subagent.startedAt)).foregroundStyle(Theme.fg3)
                }
                .font(Theme.mono(11))
            }
            ForEach(Array(log.prefix(8).enumerated()), id: \.offset) { _, event in
                HStack(spacing: 8) {
                    StateGlyph(state: event.state)
                    Text(event.state.rawValue).foregroundStyle(Theme.fg)
                    Text(event.reason ?? "").foregroundStyle(Theme.fg3).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 4)
                    Text(event.at, format: .dateTime.hour().minute()).foregroundStyle(Theme.fg3)
                }
                .font(Theme.mono(11))
            }
        }
    }
}

/// The ports of the session's panes as the dock lists them, for the narrow rail's Ports flyout and drawer.
struct RailPortsList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let ports = model.railPorts
        if ports.isEmpty {
            Text("Nothing is listening from this session's terminals.").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(ports) { port in DockPortRow(port: port) }
            }
        }
    }
}

/// What is left on the session, as the dock lists it (the amber dot once it is a week old), for the narrow rail's Loose
/// ends flyout and drawer.
struct RailLooseEndsList: View {
    @Environment(AppModel.self) private var model
    let session: Session

    var body: some View {
        let ends = model.sideHelper.looseEnds[session.id] ?? []
        if ends.isEmpty {
            Text("Nothing is left on this session.").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(ends) { end in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(SessionDock.isOld(end, now: Clock.now) ? Theme.block : Theme.fg4)
                            .frame(width: 7, height: 7)
                        Text(end.title).font(Theme.ui(12.5)).foregroundStyle(Theme.fg).lineLimit(2)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }
}
