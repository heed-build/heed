import HeedCore
import SwiftUI

extension Capability {
    /// Its icon, wherever it is named.
    var symbol: String {
        switch self {
        case .green: "checkmark"
        case .merge: "arrow.triangle.merge"
        case .copilot: "circle.circle"
        case .reviewers: "person.2"
        case .cleanup: "delete.backward"
        case .goals: "diamond"
        case .summaries: "text.alignleft"
        case .resume: "arrow.clockwise"
        case .names: "pencil"
        }
    }

    /// Its own tint, from the theme.
    var tint: Color {
        switch self {
        case .green: Theme.busy
        case .merge: Theme.done
        case .copilot: Theme.ask
        case .reviewers: OrgPalette.teal.foreground
        case .cleanup: Theme.block
        case .goals: OrgPalette.lime.foreground
        case .summaries: Theme.fg2
        case .resume: OrgPalette.sky.foreground
        case .names: OrgPalette.pink.foreground
        }
    }
}

/// A capability's icon on a tile of its tint.
struct CapabilityTile: View {
    let capability: Capability
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: capability.symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(capability.tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.25).fill(capability.tint.opacity(0.14)))
    }
}

/// A cell's state as a dot: on, asks first, off.
struct CoverageDot: View {
    let state: AutopilotCell.State

    var body: some View {
        Text(state == .on ? "●" : state == .ask ? "◐" : "○")
            .font(.system(size: 9))
            .foregroundStyle(color)
    }

    var color: Color {
        switch state {
        case .on: Theme.done
        case .ask: Theme.block
        case .off: Theme.fg3
        }
    }
}

// MARK: Can do

/// `gw`, `C`: a tile per thing heed can do, and the picked one's explanation beside them.
struct AutopilotCanDoView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let picked = model.autopilotBrowser.capability
        let week = AutopilotDone.counts(model.autopilotWeek)
        let nudges = model.autopilotNudges
        GeometryReader { geometry in
            HStack(spacing: 0) {
                ListScroll {
                    LazyVGrid(
                        columns: Array(
                            repeating: GridItem(.flexible(), spacing: Theme.gap + 2, alignment: .top),
                            count: AutopilotBrowser.columns
                        ),
                        spacing: Theme.gap + 2
                    ) {
                        ForEach(Capability.allCases) { capability in
                            CapabilityCard(
                                capability: capability, picked: capability == picked,
                                summary: model.autopilotSummary(capability), week: week[capability] ?? 0,
                                nudge: AutopilotNudges.best(capability, in: nudges)
                            )
                            .tap { model.clickAutopilotCard(capability) }
                        }
                    }
                    .padding(Theme.inset - 2)
                }
                .shotRegion(.autopilotCards)
                Theme.line.frame(width: 1)
                CapabilityDetail(capability: picked, nudge: AutopilotNudges.best(picked, in: nudges))
                    .frame(width: geometry.size.width >= 1300 ? 440 : max(340, geometry.size.width * 0.34))
                    .background(Theme.bg2)
                    .shotRegion(.autopilotDetail)
            }
        }
    }
}

/// A capability as a tile: its icon and name, one sentence, and one line of state with what it did this week.
private struct CapabilityCard: View {
    @Environment(AppModel.self) private var model
    let capability: Capability
    let picked: Bool
    let summary: AutopilotCoverage.Summary
    let week: Int
    let nudge: AutopilotNudge?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                CapabilityTile(capability: capability, size: 30)
                Text(capability.title).font(Theme.ui(14.5, weight: .semibold)).foregroundStyle(Theme.fg)
                Spacer(minLength: 4)
                if let command = capability.command { KeyCap(text: model.keyText(for: command)) }
            }
            Text(capability.sentence).font(Theme.ui(13)).foregroundStyle(Theme.fg2).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            HStack {
                Text(summary.line).foregroundStyle(Theme.fg3)
                Spacer(minLength: 6)
                Text(trailing).foregroundStyle(Theme.fg3)
            }
            .font(Theme.ui(12))
            .lineLimit(1)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(
            picked ? Theme.fg4 : .clear, lineWidth: 1.5
        ))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
    }

    private var trailing: String {
        if week > 0 { return "\(week) this week" }
        if capability == .cleanup, summary.global?.state == .off, let nudge, nudge.repo == nil {
            return "would remove \(nudge.weight)"
        }
        return "none this week"
    }
}

/// The picked capability, explained: what it is, without and with it, how it goes, what it never does, where it is
/// on, and the way to turn it on.
private struct CapabilityDetail: View {
    @Environment(AppModel.self) private var model
    let capability: Capability
    let nudge: AutopilotNudge?

    var body: some View {
        ListScroll {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    CapabilityTile(capability: capability, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(capability.title).font(Theme.ui(17, weight: .semibold))
                        Text(capability.tagline).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    compare("Without", capability.without, tint: Theme.fg3)
                    compare("With", capability.with, tint: capability.tint)
                }
                VStack(alignment: .leading, spacing: 8) {
                    groupTitle("How it goes")
                    ForEach(Array(capability.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(index + 1)").font(Theme.mono(10.5, weight: .semibold)).foregroundStyle(Theme.fg2)
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(Theme.raised))
                            Text(step).font(Theme.ui(13)).foregroundStyle(Theme.fg2).lineSpacing(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    groupTitle("It never")
                    ForEach(capability.never, id: \.self) { rail in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("·").foregroundStyle(Theme.fg4)
                            Text(rail).font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    groupTitle("Where it is on")
                    if capability.scope == .perRepo {
                        FlowLayout(spacing: 6, lineSpacing: 6) {
                            ForEach(model.autopilotRepos, id: \.slug) { repo in
                                RepoStateChip(repo: repo, cell: model.autopilotCell(capability, repo: repo))
                            }
                        }
                    } else {
                        let cell = AutopilotCoverage.global(capability, config: model.config)
                        CalmChip(text: "everywhere · \(cell.value)", tint: CoverageDot(state: cell.state).color)
                    }
                }
                .shotRegion(.autopilotMatrix)
                if let nudge {
                    Text(nudge.text).font(Theme.ui(13)).foregroundStyle(Theme.fg)
                        .fixedSize(horizontal: false, vertical: true)
                }
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    if capability.scope == .perRepo {
                        if let repo = model.autopilotHere(capability) {
                            AutopilotButton(
                                "Turn on for \(repo.name)",
                                "autopilot.on",
                                scope: "autopilot",
                                primary: true
                            )
                        }
                        AutopilotButton("All repos", "autopilot.everywhere", scope: "autopilot")
                    } else if AutopilotCoverage.global(capability, config: model.config).state != .on {
                        AutopilotButton("Turn on", "autopilot.on", scope: "autopilot", primary: true)
                    } else {
                        AutopilotButton("Turn off", "autopilot.off", scope: "autopilot")
                    }
                    AutopilotButton("What it did", "autopilot.open", scope: "autopilot")
                    AutopilotButton("Settings", "autopilot.settings", scope: "autopilot")
                }
            }
            .padding(Theme.inset + 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func groupTitle(_ title: String) -> some View {
        Text(title).font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.fg3)
    }

    private func compare(_ name: String, _ text: String, tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(name).font(Theme.ui(12, weight: .medium)).foregroundStyle(tint)
                .frame(width: 54, alignment: .leading)
            Text(text).font(Theme.ui(13)).foregroundStyle(name == "With" ? Theme.fg : Theme.fg2).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A repo and the capability's state there: `docs-toolkit`, `markgraph · ask`, tinted by the state.
private struct RepoStateChip: View {
    let repo: Repo
    let cell: AutopilotCell

    var body: some View {
        CalmChip(
            text: repo.name + (cell.state == .on ? "" : " · \(cell.value)"),
            tint: cell.state == .off ? nil : CoverageDot(state: cell.state).color
        )
    }
}

/// A button: what it does, and its key (shown by F), which a click runs.
struct AutopilotButton: View {
    @Environment(AppModel.self) private var model
    let label: String
    let command: String
    let arguments: [String]
    let scope: String
    var primary = false

    init(_ label: String, _ command: String, _ arguments: [String] = [], scope: String, primary: Bool = false) {
        self.label = label
        self.command = command
        self.arguments = arguments
        self.scope = scope
        self.primary = primary
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(Theme.ui(12.5, weight: primary ? .semibold : .medium))
                .foregroundStyle(primary ? Theme.ink : Theme.fg)
                .lineLimit(1)
            KeyCap(text: model.keyText(for: command, in: scope))
        }
        .padding(.horizontal, 13)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
            .fill(primary ? Theme.inverse : Theme.raised))
        .overlay {
            if !primary {
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .strokeBorder(Theme.hairline2, lineWidth: 1)
            }
        }
        .fixedSize()
        .clickRuns(CommandInvocation(name: command, arguments: arguments))
    }
}

// MARK: Done

/// `D`: what heed did on its own this week, by day, narrowed by capability and repo.
struct AutopilotDoneView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let week = model.autopilotWeek
        let days = model.autopilotDays
        let cursor = model.autopilotBrowser.doneCursor
        VStack(spacing: 0) {
            AutopilotQueryBar(shown: model.autopilotDoneLines.count, of: week.count, facet: nil, done: true)
            // Sized to what it is given: a day list taller than the window must not grow the row (shots draw it
            // unscrolled).
            GeometryReader { geometry in
                HStack(spacing: 0) {
                    DoneRail(week: week).frame(width: 230).frame(height: geometry.size.height, alignment: .top)
                        .shotRegion(.autopilotRail)
                    Theme.line.frame(width: 1)
                    if days.isEmpty {
                        EmptyState(
                            title: "Nothing done on its own yet",
                            detail: "What heed sends, fixes, merges, asks and names on your behalf shows here by day. "
                                + "A repo's Autopilot tab turns a capability on.",
                            actions: [.init("Where it is on", "autopilot.where")]
                        )
                    } else {
                        ScrollViewReader { _ in
                            ListScroll {
                                VStack(alignment: .leading, spacing: 4) {
                                    let starts = dayStarts(days)
                                    ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                                        HStack(spacing: 8) {
                                            Text(day.title).font(Theme.ui(12, weight: .medium))
                                                .foregroundStyle(Theme.fg2)
                                            Text(day.totals).font(Theme.ui(12)).foregroundStyle(Theme.fg4)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.top, index == 0 ? 0 : 14)
                                        .padding(.bottom, 4)
                                        ForEach(Array(day.entries.enumerated()), id: \.element.id) { offset, entry in
                                            let line = starts[index] + offset
                                            DoneRow(entry: entry, selected: line == cursor)
                                                .id(entry.id)
                                                .tap { model.clickRow(.autopilotDone, line) }
                                        }
                                    }
                                }
                                .padding(Theme.inset)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .frame(height: geometry.size.height, alignment: .top)
                        .shotRegion(.autopilotDone)
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
    }

    private func dayStarts(_ days: [AutopilotDone.Day]) -> [Int] {
        var starts: [Int] = []
        var total = 0
        for day in days {
            starts.append(total)
            total += day.entries.count
        }
        return starts
    }
}

private struct DoneRow: View {
    let entry: AutopilotEntry
    let selected: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Text(entry.at, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                .font(Theme.mono(12)).foregroundStyle(Theme.fg2)
                .frame(width: 48, alignment: .leading)
            CapabilityTile(capability: entry.capability, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.text).font(Theme.ui(13)).lineLimit(1)
                if !entry.detail.isEmpty {
                    Text(entry.detail).font(Theme.mono(10.5)).foregroundStyle(Theme.fg3).lineLimit(1)
                }
            }
            Spacer(minLength: 12)
            Text(place).font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .calmRow(selected: selected)
    }

    private var place: String {
        if let ref = entry.ref { return "\(ref.repo.name) #\(ref.number)" }
        return entry.repo.map { $0.split(separator: "/").last.map(String.init) ?? $0 } ?? ""
    }
}

/// Done's filters: by capability (`t`) and by repo (`r`), each with this week's count.
private struct DoneRail: View {
    @Environment(AppModel.self) private var model
    let week: [AutopilotEntry]

    var body: some View {
        let browser = model.autopilotBrowser
        let counts = AutopilotDone.counts(week)
        let repos = AutopilotDone.repoCounts(week)
        ListScroll {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    SectionHeader(title: "What")
                    Spacer()
                    KeyCap(text: model.keyText(for: "autopilot.what", in: "done"))
                }
                railRow("Everything", nil, count: week.count, active: browser.doneCapability == nil)
                    .clickRuns(CommandInvocation(name: "autopilot.what", arguments: ["all"]))
                ForEach(Capability.allCases.filter { counts[$0] != nil }) { capability in
                    railRow(
                        capability.title,
                        capability,
                        count: counts[capability] ?? 0,
                        active: browser.doneCapability == capability
                    )
                    .clickRuns(CommandInvocation(name: "autopilot.what", arguments: [capability.rawValue]))
                }
                HStack {
                    SectionHeader(title: "Repo")
                    Spacer()
                    KeyCap(text: model.keyText(for: "autopilot.repo", in: "done"))
                }
                .padding(.top, 14)
                railRow("all", nil, count: nil, active: browser.doneRepo == nil)
                    .clickRuns(CommandInvocation(name: "autopilot.repo", arguments: ["all"]))
                ForEach(repos.keys.sorted(), id: \.self) { slug in
                    railRow(
                        String(slug.split(separator: "/").last ?? ""),
                        nil,
                        count: repos[slug],
                        active: browser.doneRepo == slug
                    )
                    .clickRuns(CommandInvocation(name: "autopilot.repo", arguments: [slug]))
                }
            }
            .padding(Theme.inset)
        }
    }

    private func railRow(_ title: String, _ capability: Capability?, count: Int?, active: Bool) -> some View {
        HStack(spacing: 8) {
            if let capability {
                Image(systemName: capability.symbol).font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(capability.tint).frame(width: 14)
            }
            Text(title).font(Theme.ui(13, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? Theme.fg : Theme.fg2)
            Spacer()
            if let count { Text("\(count)").font(Theme.mono(11)).foregroundStyle(Theme.fg3) }
        }
        .padding(.vertical, 2)
    }
}
