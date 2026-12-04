import HeedCore
import SwiftUI

// Autopilot inside Browse: a repo's tab (a row per capability), the all-checkouts matrix, and the rail's queries. What
// they read is the domain's, cached (`AppModel+Autopilot`); nothing here asks GitHub or the disk.

// MARK: The level control

/// A level as a button: its glyph (a bolt for Auto, a pointer for Ask and Off) and its name. The chosen one is lifted.
struct AutopilotLevelButton: View {
    let choice: AutopilotSwitch.Choice
    let selected: Bool
    let run: () -> Void

    var body: some View {
        let glyph = AutopilotRepoTab.glyph(choice)
        HStack(spacing: 5) {
            Image(systemName: glyph.symbol).font(.system(size: 10, weight: .semibold))
                .foregroundStyle(glyph == .bolt && selected ? Theme.busy : selected ? Theme.fg : Theme.fg3)
            Text(title).font(Theme.ui(12.5, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Theme.fg : Theme.fg3)
        }
        .padding(.horizontal, 10).frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(selected ? Theme.raised2 : .clear))
        .contentShape(Rectangle())
        .tap(run)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private var title: String {
        switch choice {
        case .on: "Auto"
        case .ask: "Ask"
        case .off: "Off"
        }
    }
}

/// The levels a capability offers, on a quiet track.
struct AutopilotLevels: View {
    let capability: Capability
    let current: AutopilotSwitch.Choice
    let choose: (AutopilotSwitch.Choice) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AutopilotRepoTab.choices(capability), id: \.self) { choice in
                AutopilotLevelButton(choice: choice, selected: choice == current) { choose(choice) }
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.raised))
        .fixedSize()
    }
}

// MARK: A repo's tab

/// `gw` on a repo: a row per capability (its level, what it did here this week, a chip when the repo differs from the
/// default), and on the right what runs here now and what was done here this week.
struct AutopilotRepoTabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let repo = model.autopilotRepoShown {
            let rows = model.autopilotRows(of: repo)
            let cursor = model.autopilotBrowser.repoRow
            GeometryReader { geometry in
                HStack(alignment: .top, spacing: 0) {
                    ListScroll {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("What heed does in \(repo.name). The buttons on a PR always work, whatever the level.")
                                .font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                                .padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 10)
                            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                                AutopilotRepoRow(row: row, selected: index == cursor)
                                if index < rows.count - 1 {
                                    Theme.hairline.frame(height: 1).padding(.horizontal, 16)
                                }
                            }
                        }
                        .padding(.bottom, 16)
                    }
                    .frame(maxWidth: .infinity)
                    .shotRegion(.autopilotCards)
                    if geometry.size.width >= 820 {
                        Theme.line.frame(width: 1)
                        AutopilotHere(repo: repo).frame(width: min(340, geometry.size.width * 0.32))
                            .frame(maxHeight: .infinity, alignment: .top)
                            .shotRegion(.autopilotDetail)
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
        } else {
            EmptyState(
                title: "No repo picked", detail: "Pick a repo in the rail to see what heed does in it.",
                actions: [.init("All checkouts", "autopilot.where")]
            )
        }
    }
}

/// One capability in the repo: tile, name (and `override`), its sentence, the week, and its levels.
private struct AutopilotRepoRow: View {
    @Environment(AppModel.self) private var model
    let row: AutopilotRepoTab.Row
    let selected: Bool

    var body: some View {
        let capability = row.capability
        HStack(alignment: .center, spacing: 16) {
            CapabilityTile(capability: capability, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(capability.title).font(Theme.ui(14.5, weight: .semibold)).foregroundStyle(Theme.fg)
                    if row.isOverride { CalmChip(text: "override", tint: Theme.ask) }
                }
                Text(sentence).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 8)
            Text(row.status).font(Theme.ui(12)).foregroundStyle(row.cell.warning ? Theme.err : Theme.fg3).lineLimit(1)
            AutopilotLevels(capability: capability, current: AutopilotRepoTab.level(of: row.cell, capability)) {
                model.clickAutopilotLevel(capability, $0)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selected ? Theme.selected : .clear))
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
        .tap { model.clickAutopilotRow(capability) }
    }

    /// The row's one sentence, short: the capability's, but for what is set once for every repo.
    private var sentence: String {
        switch row.capability {
        case .green: "Sends review comments and failing checks to the PR's agent."
        case .merge: "Merges a green, approved PR."
        case .copilot: "Hands conflicts and comments to Copilot."
        case .reviewers: "Asks the people you name to review."
        case .cleanup: "Removes idle worktrees whose work is pushed."
        case .goals: "Puts each session on its goal."
        case .summaries: "Writes the ledger's summary of each piece of work."
        case .resume, .names: row.capability.sentence
        }
    }
}

/// The right column of a repo's tab: what runs here now, and what was done here this week.
private struct AutopilotHere: View {
    @Environment(AppModel.self) private var model
    let repo: Repo

    var body: some View {
        let pulls = model.allPilotRows.filter { $0.ref.repo == repo }
        let running = pulls.filter { AutopilotNow.Facet.running.matches(model.autopilotPull($0)) }
        let stalled = pulls.filter { AutopilotNow.Facet.stalled.matches(model.autopilotPull($0)) }
        let done = model.autopilotWeek.filter { $0.repo == repo.slug }
        ListScroll {
            VStack(alignment: .leading, spacing: 14) {
                heading("Running now", count: running.count + stalled.count)
                if running.isEmpty, stalled.isEmpty {
                    Text("Nothing is running here.").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                }
                ForEach(running + stalled, id: \.id) { row in
                    AutopilotRunLine(row: row)
                }
                heading("Done here this week", count: done.count).padding(.top, 6)
                if done.isEmpty {
                    Text("Nothing yet this week.").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                }
                ForEach(done.prefix(4)) { entry in
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(Theme.done)
                        Text(entry.text).font(Theme.ui(12.5)).lineLimit(1)
                        Spacer(minLength: 6)
                        Text(entry.at.formatted(.dateTime.weekday(.abbreviated))).font(Theme.ui(12))
                            .foregroundStyle(Theme.fg3)
                    }
                }
                if done.count > 4 {
                    Text("\(done.count - 4) more ›").font(Theme.ui(12.5)).foregroundStyle(Theme.busy)
                        .contentShape(Rectangle())
                        .tap {
                            model.autopilotBrowser.doneRepo = repo.slug
                            model.autopilotBrowser.doneCapability = nil
                            model.perform(CommandInvocation(name: "autopilot.done"))
                        }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func heading(_ title: String, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(title).font(Theme.ui(13, weight: .semibold))
            Text("\(count)").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        }
    }
}

/// A PR heed works on, as a small card: what and where, its state, and Stop while a helper is on it.
private struct AutopilotRunLine: View {
    @Environment(AppModel.self) private var model
    let row: AppModel.PilotRow

    var body: some View {
        let pull = model.autopilotPull(row)
        let section = AutopilotNow.section(of: pull)
        let working = model.isWorking(on: row.ref)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if working { ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 14, height: 14) }
                Text(verbatim: "\(section?.title ?? "Watching") · #\(row.ref.number)").font(Theme.ui(
                    13,
                    weight: .semibold
                ))
                Spacer(minLength: 6)
                if working {
                    Text("Stop").font(Theme.ui(12, weight: .medium)).padding(.horizontal, 10).frame(height: 24)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.raised2))
                        .contentShape(Rectangle())
                        .clickRuns(CommandInvocation(name: "pilot.run.stop", target: .pull(row.ref)))
                } else {
                    PilotMark(status: row.status, compact: true)
                }
            }
            Text(model.workText(for: row.ref) ?? (section == .stalled ? AutopilotNow.why(row.status) : row.title))
                .font(Theme.ui(12)).foregroundStyle(section == .stalled ? Theme.block : Theme.fg2)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised))
        .contentShape(Rectangle())
        .tap { model.openAutopilotRun(row.ref) }
    }
}

// MARK: All checkouts: Where

/// The tab at the widest scope: repos down, capabilities across, one glyph a cell, a Default row on top. A click on a
/// cell moves it to its next level. What heed can do stays below as the explainer.
struct AutopilotMatrixView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let repos = model.autopilotRepos
        let week = model.autopilotWeek
        let strip = AutopilotRepoTab.strip(done: week.count, repos: Set(week.compactMap(\.repo)).count)
        ListScroll {
            VStack(alignment: .leading, spacing: 16) {
                (Text(strip.lead).foregroundColor(Theme.fg2) + Text(strip.figure).foregroundColor(Theme.done).bold()
                    + Text(strip.tail).foregroundColor(Theme.fg2))
                    .font(Theme.ui(13))
                if repos.isEmpty {
                    Text("No repos yet: a repo shows here once heed knows it (gr adds one).")
                        .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                } else {
                    matrix(repos: repos, week: week).shotRegion(.autopilotMatrix)
                }
                legend
                canDo
            }
            .padding(.horizontal, 24).padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private static let nameWidth: CGFloat = 220

    private func matrix(repos: [Repo], week: [AutopilotEntry]) -> some View {
        let browser = model.autopilotBrowser
        let columns = AutopilotBrowser.whereColumns
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("Where it is on").frame(width: Self.nameWidth, alignment: .leading)
                ForEach(columns) { capability in Text(capability.title).frame(maxWidth: .infinity) }
                Text("").frame(width: 90)
            }
            .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            .padding(.horizontal, 16).frame(height: 40)
            line(index: 0, repo: nil, week: week, browser: browser)
            ForEach(Array(repos.enumerated()), id: \.element.slug) { offset, repo in
                Theme.hairline.frame(height: 1).padding(.horizontal, 8)
                line(index: offset + 1, repo: repo, week: week, browser: browser)
            }
        }
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).fill(Theme.raised))
    }

    private func line(index: Int, repo: Repo?, week: [AutopilotEntry], browser: AutopilotBrowser) -> some View {
        let columns = AutopilotBrowser.whereColumns
        let count = repo.map { slug in week.count { $0.repo == slug.slug } }
        return HStack(spacing: 0) {
            HStack(spacing: 10) {
                if let repo {
                    OrgTile(org: repo.org, color: repo.color, size: 18)
                    Text(repo.name).font(Theme.ui(13.5, weight: .medium)).lineLimit(1)
                } else {
                    Text("Default for every repo").font(Theme.ui(13.5)).foregroundStyle(Theme.fg2)
                        .padding(.leading, 28)
                }
            }
            .frame(width: Self.nameWidth, alignment: .leading)
            ForEach(Array(columns.enumerated()), id: \.element) { column, capability in
                let cell = repo.map { model.autopilotCell(capability, repo: $0) }
                    ?? AutopilotCoverage.global(capability, config: model.config)
                let picked = index == browser.row && column == browser.column
                MatrixGlyph(cell: cell, capability: capability)
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(picked ? Theme.raised2 : .clear))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(picked ? Theme.fg4 : .clear, lineWidth: 1.5))
                    .contentShape(Rectangle())
                    .tap { model.clickAutopilotCell(row: index, column: column) }
                    .help(helpText(capability, cell, repo))
            }
            Text(count.map { $0 > 0 ? "\($0) this week" : "" } ?? "").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                .frame(width: 90, alignment: .trailing)
        }
        .padding(.horizontal, 16)
    }

    private func helpText(_ capability: Capability, _ cell: AutopilotCell, _ repo: Repo?) -> String {
        let place = capability.scope == .everywhere ? "everywhere" : repo.map { "in \($0.name)" } ?? "by default"
        return "\(capability.title) \(place): \(cell.value). Click to change it."
    }

    private var legend: some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill").font(.system(size: 10)).foregroundStyle(Theme.busy)
                Text("heed does it on its own").foregroundStyle(Theme.busy)
            }
            HStack(spacing: 6) {
                Image(systemName: "cursorarrow").font(.system(size: 10)).foregroundStyle(Theme.fg3)
                Text("only when you click").foregroundStyle(Theme.fg3)
            }
            Spacer()
            Text("Click a cell to change it · the buttons on a PR always work").foregroundStyle(Theme.fg3)
        }
        .font(Theme.ui(12))
    }

    private var canDo: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("What heed can do").font(Theme.ui(13, weight: .semibold))
                Text("\(Capability.allCases.count) capabilities").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                Spacer()
                Text("Show all ›").font(Theme.ui(12.5)).foregroundStyle(Theme.busy)
                    .contentShape(Rectangle())
                    .clickRuns(CommandInvocation(name: "autopilot.cando"))
            }
            HStack(alignment: .top, spacing: 12) {
                ForEach([Capability.green, .merge, .reviewers]) { capability in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(capability.title).font(Theme.ui(13, weight: .semibold))
                        Text(capability.sentence).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                        .fill(Theme.raised))
                }
            }
        }
    }
}

/// A cell's one glyph: a bolt where heed does it on its own, a pointer where it waits to be clicked (brighter where it
/// asks first, dim where it is off).
private struct MatrixGlyph: View {
    let cell: AutopilotCell
    let capability: Capability

    var body: some View {
        let level = AutopilotRepoTab.level(of: cell, capability)
        Image(systemName: AutopilotRepoTab.glyph(level).symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(color(level))
            .accessibilityLabel("\(capability.title) \(cell.value)")
    }

    private func color(_ level: AutopilotSwitch.Choice) -> Color {
        switch level {
        case .on: Theme.busy
        case .ask: Theme.fg2
        case .off: Theme.fg4
        }
    }
}

// MARK: The queries

/// The bar over Running now, Stalled and Done: the `autopilot:` facet as a chip (× goes back to Issues & PRs), what is
/// shown of what heed follows, and the `/` filter.
struct AutopilotQueryBar: View {
    @Environment(AppModel.self) private var model
    var shown: Int
    var of: Int
    var facet: AutopilotNow.Facet?
    var done = false

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                Text("autopilot").foregroundStyle(Theme.fg3)
                Text(done ? "did this week" : facet?.rawValue ?? "any").foregroundStyle(Theme.fg)
                Image(systemName: "xmark").font(.system(size: 8, weight: .semibold)).foregroundStyle(Theme.fg3)
            }
            .font(Theme.ui(12.5))
            .padding(.horizontal, 10).frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.raised))
            .contentShape(Rectangle())
            .clickRuns(CommandInvocation(name: "view.browse"))
            .help("Back to Issues & PRs")
            Spacer(minLength: 8)
            Text("\(shown) of \(of)").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            if !done { FilterPill(view: .watch) }
        }
        .padding(.horizontal, 18)
        .frame(height: 48)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
    }
}

/// A helper's run on the PR, in the detail: that a helper is on it, its round, its latest steps, and Stop.
struct AutopilotRunCard: View {
    @Environment(AppModel.self) private var model
    let run: HelperRun
    let ref: PullRef

    var body: some View {
        let pipeline = model.feedback[ref.description]
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small).scaleEffect(0.8).frame(width: 16, height: 16)
                Text("A helper is on it").font(Theme.ui(13.5, weight: .semibold))
                if let pipeline, pipeline.rounds > 0 {
                    CalmChip(text: "round \(pipeline.rounds) of \(pipeline.maxRounds)", tint: Theme.busy)
                }
                Spacer(minLength: 6)
                Text("Stop").font(Theme.ui(12.5, weight: .medium)).padding(.horizontal, 12).frame(height: 26)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised2))
                    .contentShape(Rectangle())
                    .clickRuns(CommandInvocation(name: "pilot.run.stop", target: .pull(ref)))
            }
            VStack(alignment: .leading, spacing: 5) {
                ForEach(steps, id: \.self) { step in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(Theme.done).frame(width: 6, height: 6)
                        Text(step).font(Theme.mono(12)).foregroundStyle(Theme.fg2).lineLimit(1)
                    }
                }
                if let now = run.now {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(Theme.busy).frame(width: 6, height: 6)
                        Text(now).font(Theme.mono(12)).foregroundStyle(Theme.fg).lineLimit(1)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised))
    }

    /// The last few things it did.
    private var steps: [String] {
        run.feed.compactMap { entry -> String? in
            if case let .tool(tool) = entry.body { return tool.title }
            return nil
        }
        .suffix(3).map { $0 }
    }
}

// MARK: The rail

/// The rail's Autopilot queries: Running now, Done this week and Stalled, each with how many it holds. They are
/// Browse queries like the others: a click runs one, the list and the run beside it answer.
struct AutopilotRailSection: View {
    @Environment(AppModel.self) private var model
    let compact: Bool

    var body: some View {
        let counts = model.autopilotRailCounts
        let view = model.view
        let facet = model.autopilotBrowser.nowFacet
        VStack(alignment: .leading, spacing: 0) {
            row(
                "Running now", symbol: "bolt.fill", tint: Theme.busy, count: counts.running, dot: counts.running > 0,
                active: view == .watch && facet == .running, command: "autopilot.now"
            )
            row(
                "Done this week", symbol: "checkmark", tint: Theme.done, count: counts.done, dot: false,
                active: view == .autopilotDone, command: "autopilot.done", arguments: ["all"]
            )
            row(
                "Stalled", symbol: "square.fill", tint: Theme.err, count: counts.stalled, dot: false,
                active: view == .watch && facet == .stalled, command: "autopilot.stalled"
            )
        }
        .padding(.bottom, 8)
    }

    private func row(
        _ title: String, symbol: String, tint: Color, count: Int, dot: Bool, active: Bool, command: String,
        arguments: [String] = []
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: symbol == "square.fill" ? 9 : 12, weight: .semibold))
                .foregroundStyle(tint).frame(width: 20)
                .overlay(alignment: .topTrailing) {
                    if compact, dot { Circle().fill(Theme.busy).frame(width: 6, height: 6).offset(x: 5, y: -3) }
                }
            if !compact {
                Text(title).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1)
                if dot { Circle().fill(Theme.busy).frame(width: 6, height: 6) }
                Spacer(minLength: 4)
                Text(verbatim: BrowseNumber.compact(count)).font(Theme.ui(12)).foregroundStyle(Theme.fg4)
            }
        }
        .padding(.horizontal, compact ? 0 : 14).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
        .calmRow(selected: active).padding(.horizontal, compact ? 4 : 8)
        .help(title)
        .tap { model.perform(CommandInvocation(name: command, arguments: arguments)) }
    }
}
