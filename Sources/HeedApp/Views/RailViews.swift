import HeedCore
import SwiftUI

// The compact right rail's pieces (boards rail-compact, rail-affects, rail-ports): the Summary's clamped lead and its
// pills, the popovers they open, the dock's Ports row and the Ports popover. The timeline and the popout are in
// RailModals.swift.

/// Where the rail's pill row and Ports row are, so a popover can sit beside them (the window draws it, above the rail).
struct RailAnchorKey: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// The Summary in one look: What in three lines at most, then a pill for each of Why, Affects, How and the repos.
struct RailSummaryView: View {
    @Environment(AppModel.self) private var model
    let session: Session

    var body: some View {
        let summary = model.railSummary(of: session)
        VStack(alignment: .leading, spacing: 10) {
            if let lead = summary.lead {
                Text(lead).font(Theme.ui(13.5, weight: .medium)).foregroundStyle(Theme.fg)
                    .lineLimit(RailSummary.lines).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(lead)
                    .axID("rail-summary-lead")
            } else {
                Text("Nothing to say yet: a summary shows once its agent has finished a turn.")
                    .font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
            }
            if !summary.pills.isEmpty {
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    ForEach(summary.pills, id: \.kind) { pill in RailPillView(pill: pill) }
                }
                .anchorPreference(key: RailAnchorKey.self, value: .bounds) { ["pills": $0] }
            }
        }
        .task(id: session.id) { await model.ledger.ensureVersions(session.id) }
    }
}

private struct RailPillView: View {
    @Environment(AppModel.self) private var model
    let pill: RailSummary.Pill

    var body: some View {
        let open = model.railPopover == .pill(pill.kind)
        HStack(spacing: 5) {
            Text(pill.label)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
        }
        .font(Theme.ui(12))
        .foregroundStyle(open ? Theme.fg : Theme.fg2)
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(open ? Theme.raised2 : Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline))
        .fixedSize()
        .clickRuns(CommandInvocation(name: "rail.pill", arguments: [pill.kind.rawValue]))
        .axID("rail-pill-\(pill.kind.rawValue)")
    }
}

/// `v2 · PR merged ⌄` and the popout glyph in the Summary's header: both open the timeline.
struct RailVersionPill: View {
    @Environment(AppModel.self) private var model
    let session: Session

    var body: some View {
        let panel = SummaryPanel.of(
            session: session, entry: model.ledger.entries[session.id],
            versions: model.ledger.versionList(of: session.id), shown: model.ledger.inspectorShown[session.id]
        )
        HStack(spacing: 6) {
            if let label = panel.versionLabel {
                HStack(spacing: 5) {
                    Text(label).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                }
                .font(Theme.ui(11.5, weight: .medium)).foregroundStyle(Theme.fg)
                .padding(.horizontal, 9).frame(height: 24)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.raised2))
                .clickRuns(CommandInvocation(name: "rail.timeline"))
            }
            RailGlyphButton(symbol: "arrow.up.forward.square", command: "rail.timeline", help: "The timeline")
        }
    }
}

/// A small glyph button in a rail header: the shared hover and hand, one command.
struct RailGlyphButton: View {
    @Environment(AppModel.self) private var model
    let symbol: String
    let command: String
    let help: String

    var body: some View {
        Image(systemName: symbol).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.fg2)
            .frame(width: 26, height: 26)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.hairline))
            .clickRuns(CommandInvocation(name: command))
            .help("\(help) (\(model.keyText(for: command)))")
            .axID("rail-glyph-\(command)")
    }
}

/// What a pill opens beside it. Nothing in the rail moves.
struct RailPillPopover: View {
    let kind: RailPillKind
    let summary: RailSummary

    var body: some View {
        if let popover = summary.popover(kind) {
            VStack(alignment: .leading, spacing: 10) {
                Text(popover.heading).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                if !popover.chips.isEmpty {
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(popover.chips, id: \.self) { CalmChip(text: $0) }
                    }
                }
                if let body = popover.body {
                    Text(body).font(Theme.ui(12.5)).foregroundStyle(Theme.fg).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
                if let why = popover.why {
                    Rectangle().fill(Theme.hairline).frame(height: 1)
                    (Text("Why › ").foregroundColor(Theme.fg3) + Text(why).foregroundColor(Theme.fg2))
                        .font(Theme.ui(12)).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(width: 316, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bg2))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline2))
            .shadow(color: Theme.shadow(0.45), radius: 18)
            .shotRegion(.railPopover)
            .axID("rail-popover-\(kind.rawValue)")
        }
    }
}

// MARK: Ports

/// A port's icon: its favicon when it had one, else a dot that says whether anything answered.
private struct PortMark: View {
    let port: PortEntry

    var body: some View {
        if let data = port.answer?.favicon, let image = NSImage(data: data) {
            Image(nsImage: image).resizable().interpolation(.high).frame(width: 13, height: 13)
                .clipShape(RoundedRectangle(cornerRadius: 3))
        } else {
            Circle().fill(tint).frame(width: 7, height: 7)
        }
    }

    private var tint: Color {
        guard let answer = port.answer else { return port.speaksHTTP ? Theme.fg3 : Theme.block }
        return answer.status >= 500 ? Theme.err : answer.status >= 400 ? Theme.block : Theme.done
    }
}

/// The dock's Ports row: a chip for each listening port. A click on a chip opens it in the default browser (a port
/// with no page opens the popover); the label opens the popover.
struct RailPortsRow: View {
    @Environment(AppModel.self) private var model
    let ports: [PortEntry]

    var body: some View {
        let split = PortChips.split(ports)
        HStack(alignment: .center, spacing: 8) {
            Text("Ports").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).frame(width: 46, alignment: .leading)
                .clickRuns(CommandInvocation(name: "rail.ports"))
            FlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(split.shown) { port in chip(port) }
                if split.more > 0 {
                    Text("+\(split.more)").font(Theme.ui(11.5)).foregroundStyle(Theme.fg2)
                        .padding(.horizontal, 8).frame(height: 24)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
                        .clickRuns(CommandInvocation(name: "rail.ports"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .anchorPreference(key: RailAnchorKey.self, value: .bounds) { ["ports": $0] }
        .axID("rail-ports")
    }

    private func chip(_ port: PortEntry) -> some View {
        HStack(spacing: 6) {
            PortMark(port: port)
            Text(PortChips.chip(port)).font(Theme.mono(11.5)).lineLimit(1).truncationMode(.tail)
            if PortChips.opens(port) {
                Image(systemName: "arrow.up.forward.square").font(.system(size: 9.5)).foregroundStyle(Theme.fg3)
            }
        }
        .foregroundStyle(Theme.fg)
        .padding(.horizontal, 9).frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline))
        .frame(maxWidth: 150)
        .tap(radius: 8) {
            let opens = PortChips.opens(port)
            if opens { model.open(port: port) } else { model.perform(CommandInvocation(name: "rail.ports")) }
        }
        .help(
            "\(PortChips.address(port))\n\(PortChips.detail(port))\nClick opens it in your browser; \(model.keyText(for: "rail.ports")) lists them"
        )
        .axID("rail-port-\(port.port)")
    }
}

/// The ports' popover: each port's address, process, pid, what answered and how long it has been up, with Open and
/// Copy.
struct RailPortsPopover: View {
    @Environment(AppModel.self) private var model
    let ports: [PortEntry]

    var body: some View {
        let now = model.railNow
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(ports.enumerated()), id: \.element.id) { index, port in
                row(port, selected: index == model.portCursor, now: now)
            }
            Text("Ports listening from this session's terminals. Gone when the process stops.")
                .font(Theme.ui(12)).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10).padding(.horizontal, 4)
        }
        .padding(10)
        .frame(width: 330, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline2))
        .shadow(color: Theme.shadow(0.45), radius: 18)
        .shotRegion(.railPopover)
        .axID("rail-ports-popover")
    }

    private func row(_ port: PortEntry, selected: Bool, now: Date) -> some View {
        HStack(alignment: .top, spacing: 8) {
            PortMark(port: port).padding(.top, 6)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(PortChips.address(port)).font(Theme.mono(13, weight: .medium)).foregroundStyle(Theme.fg)
                        .lineLimit(1).fixedSize()
                    if !port.caption.isEmpty {
                        Text("· \(port.caption)").font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).lineLimit(1)
                    }
                }
                Text(PortChips.detail(port)).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Text(PortChips.age(port, now: now)).font(Theme.ui(11.5)).foregroundStyle(Theme.fg2)
            glyph("arrow.up.forward.square", help: "Open in your browser", enabled: PortChips.opens(port)) {
                model.open(port: port)
            }
            glyph("doc.on.doc", help: "Copy the address", enabled: true) { model.copy(port: port) }
        }
        .padding(.horizontal, 6).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? Theme.raised : .clear))
    }

    private func glyph(_ symbol: String, help: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(Theme.fg2)
            .frame(width: 26, height: 26)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.raised))
            .opacity(enabled ? 1 : 0.4)
            .tap(radius: 7, enabled: enabled, action)
            .help(help)
    }
}
