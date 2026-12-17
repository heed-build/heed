import HeedCore
import SwiftUI

/// Insights' dashboard (`history.dashboard`, where `gh` opens): a sentence about the range, four numbers set against
/// the range before with a line each, merged per week against the weeks before, twelve weeks of agent time, what
/// shipped (j k through it, ↩ reads the PR), the agents' record and where the time went, your bests and the goals that
/// moved. Nothing is shown that heed did not record; what no agent reported (cost) is left out rather than guessed.
struct DashboardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let browser = model.dashboard
        let board = browser.board
        GeometryReader { geometry in
            let wide = geometry.size.width >= 1150
            VStack(spacing: 0) {
                // The island's header: the sentence and the range switch, over a hairline.
                headline(board, range: browser.range).shotRegion(.dashboardHeadline)
                    .padding(.horizontal, CalmSpace.xl).padding(.vertical, CalmSpace.l)
                Theme.hairline.frame(height: 1)
                ListScroll {
                    VStack(alignment: .leading, spacing: CalmSpace.l) {
                        if board.isEmpty, board.shipped.isEmpty {
                            Text(empty(browser))
                                .font(Theme.ui(12.5))
                                .foregroundStyle(Theme.fg3)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 40)
                        } else {
                            Tiles(board: board).shotRegion(.dashboardTiles)
                            if wide {
                                HStack(alignment: .top, spacing: Theme.gap) {
                                    WeeksPanel(board: board).shotRegion(.dashboardWeeks)
                                    CalendarPanel(board: board).shotRegion(.dashboardCalendar)
                                        .frame(width: 352)
                                }
                                .frame(height: 262)
                                HStack(alignment: .top, spacing: Theme.gap) {
                                    ShippedPanel(board: board, cursor: browser.cursor).shotRegion(.dashboardShipped)
                                        .frame(width: (geometry.size.width - 2 * CalmSpace.xl - 2 * Theme.gap) * 0.4)
                                    AgentsPanel(board: board).shotRegion(.dashboardAgents)
                                    RepoTimePanel(board: board).shotRegion(.dashboardRepos)
                                }
                                .fixedSize(horizontal: false, vertical: true)
                                HStack(alignment: .top, spacing: Theme.gap) {
                                    BestsPanel(board: board).shotRegion(.dashboardBests)
                                    GoalsPanel(moved: browser.moved, next: browser.next, days: board.days)
                                        .shotRegion(.dashboardGoals)
                                }
                                .fixedSize(horizontal: false, vertical: true)
                            } else {
                                WeeksPanel(board: board).shotRegion(.dashboardWeeks).frame(height: 262)
                                CalendarPanel(board: board).shotRegion(.dashboardCalendar)
                                ShippedPanel(board: board, cursor: browser.cursor).shotRegion(.dashboardShipped)
                                AgentsPanel(board: board).shotRegion(.dashboardAgents)
                                RepoTimePanel(board: board).shotRegion(.dashboardRepos)
                                BestsPanel(board: board).shotRegion(.dashboardBests)
                                GoalsPanel(moved: browser.moved, next: browser.next, days: board.days)
                                    .shotRegion(.dashboardGoals)
                            }
                        }
                    }
                    // The wells sit a CalmSpace step in from the island's edge, the same on every side.
                    .padding(CalmSpace.xl)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
    }

    private func empty(_ browser: DashboardBrowser) -> String {
        if browser.unavailable { return "The event log could not be opened; the dashboard has nothing to sum." }
        return "Nothing recorded in the last \(DashboardText.range(browser.range)) yet. Sessions, agent time and "
            + "PRs show here as they happen."
    }

    /// The sentence, the line under it, and the range switch (`r`).
    private func headline(_ board: Dashboard, range: Int) -> some View {
        let headline = board.headline
        return HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                (Text(headline.lead).foregroundColor(Theme.fg) + Text(headline.figure).foregroundColor(Theme.done)
                    + Text(headline.tail).foregroundColor(Theme.fg))
                    .font(Theme.ui(CalmType.pageTitle))
                    .lineLimit(2)
                if !headline.detail.isEmpty {
                    Text(headline.detail).font(Theme.ui(14)).foregroundStyle(Theme.fg2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            SegmentedControl(
                options: Dashboard.ranges.map { (value: $0, title: DashboardText.switchLabel($0)) }, selection: range
            ) { days in model.perform(CommandInvocation(name: "dashboard.range", arguments: ["\(days)"])) }
            KeyCap(text: model.keyText(for: "dashboard.range", in: "dashboard"))
        }
    }
}

enum DashboardText {
    /// `7 days`, `4 weeks`, `12 weeks`.
    static func range(_ days: Int) -> String {
        days % 7 == 0 && days > 7 ? "\(days / 7) weeks" : "\(days) day\(days == 1 ? "" : "s")"
    }

    /// The range switch: `Week`, `4 weeks`, `12 weeks`.
    static func switchLabel(_ days: Int) -> String { days == 7 ? "Week" : range(days) }

    static func hours(_ seconds: TimeInterval) -> String { DashboardWords.hours(seconds) }
}

/// A panel with a title and what it shows.
struct Panel<Content: View>: View {
    let title: String
    let note: String
    /// What a click on the note runs: the range's note cycles the range, as r does.
    var noteRuns: CommandInvocation?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(Theme.ui(14, weight: .semibold)).foregroundStyle(Theme.fg)
                Spacer()
                Text(note).font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1).clickRuns(noteRuns)
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .well()
    }
}

/// The four numbers: merged, agent time, your median answer, and what a merge cost as agents reported it (or, when
/// none reported a cost, the questions you answered), each with its line.
private struct Tiles: View {
    let board: Dashboard

    var body: some View {
        let sparks = board.sparks
        let unit = sparks.bucket == 1 ? "day" : "week"
        HStack(spacing: Theme.gap) {
            tile(
                "\(board.merged)", delta: DashboardWords.delta(
                    Double(board.merged), Double(board.mergedBefore), percent: false
                ), good: board.merged >= board.mergedBefore, label: "PRs merged",
                spark: sparks.merged, summary: "PRs merged per \(unit)"
            )
            tile(
                (board.estimated ? "≈" : "") + DashboardWords.hours(board.agentTime),
                delta: DashboardWords.delta(board.agentTime, board.agentTimeBefore, percent: true),
                good: board.agentTime >= board.agentTimeBefore,
                label: "agent time" + (board.mostAtOnce > 1 ? ", up to \(board.mostAtOnce) at once" : ""),
                spark: sparks.agentTime, summary: "Agent time per \(unit)"
            )
            tile(
                board.medianWait.map(DashboardWords.duration) ?? "–",
                delta: board.medianWait.flatMap { now in
                    board.medianWaitBefore.flatMap { before in
                        DashboardWords.delta((now / 60).rounded(), (before / 60).rounded(), percent: false)
                            .map { $0 + " m" }
                    }
                },
                good: (board.medianWait ?? 0) <= (board.medianWaitBefore ?? .infinity),
                label: board.medianWait == nil ? "no question answered" : "your median answer to an agent",
                spark: sparks.wait.map { $0.map { $0 / 60 } }, summary: "Median answer in minutes per \(unit)"
            )
            if let perMerge = board.costPerMerge {
                tile(
                    String(format: "$%.2f", perMerge),
                    delta: board.costPerMergeBefore.flatMap { before in
                        before > 0 ? DashboardWords.delta(perMerge, before, percent: true) : nil
                    },
                    good: perMerge <= (board.costPerMergeBefore ?? .infinity),
                    label: "reported cost per merged PR",
                    spark: sparks.costPerMerge, summary: "Reported cost per merged PR per \(unit)"
                )
            } else {
                tile(
                    "\(board.answered)", delta: nil, good: true, label: "questions you answered",
                    spark: sparks.answered, summary: "Questions answered per \(unit)"
                )
            }
        }
        .frame(height: CalmType.tileHeight)
    }

    private func tile(
        _ value: String, delta: String?, good: Bool, label: String, spark: [Double], summary: String
    ) -> some View {
        tile(value, delta: delta, good: good, label: label, spark: spark.map { Optional($0) }, summary: summary)
    }

    private func tile(
        _ value: String, delta: String?, good: Bool, label: String, spark: [Double?], summary: String
    ) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(value).font(Theme.ui(CalmType.figure)).foregroundStyle(Theme.fg)
                    if let delta {
                        Text(delta).font(Theme.ui(CalmType.secondary).weight(.medium))
                            .foregroundStyle(delta.hasPrefix("=") ? Theme.fg3 : good ? Theme.done : Theme.err)
                    }
                }
                .lineLimit(1).fixedSize()
                Text(label).font(Theme.ui(CalmType.secondary)).foregroundStyle(Theme.fg3).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            SparkLine(values: spark)
                .hoverTip(summary + ": " + spark
                    .map { $0.map { String(format: "%g", ($0 * 10).rounded() / 10) } ?? "–" }
                    .joined(separator: ", "))
        }
        .padding(CalmSpace.xl)
        // Every tile is the same height whatever its label says (design audit finding 9).
        .frame(maxWidth: .infinity, minHeight: CalmType.tileHeight, maxHeight: CalmType.tileHeight, alignment: .leading)
        .well()
    }
}

/// Merged per week against the same weeks of the period before.
private struct WeeksPanel: View {
    let board: Dashboard

    var body: some View {
        CalmPanel(title: "Merged per week", note: "last \(board.weeks.count) weeks") {
            HStack(spacing: 14) {
                LegendItem(text: "this period", color: Theme.chart, style: .line)
                LegendItem(text: "the \(board.weeks.count) weeks before", color: Theme.chartQuiet, style: .dashed)
            }
        } content: {
            WeeksChart(weeks: board.weeks)
        }
    }
}

/// Twelve weeks of agent time per day, whatever the range: one hue, stronger is more.
private struct CalendarPanel: View {
    let board: Dashboard

    var body: some View {
        let grid = board.heat()
        CalmPanel(title: "Agent time per day", note: "\(grid.count) weeks") {
            HeatMap(grid: grid)
        }
    }
}

/// The agents' record: what their sessions that ended came to (merged in green, abandoned in red, of those that
/// ended) beside their working time.
private struct AgentsPanel: View {
    let board: Dashboard

    var body: some View {
        CalmPanel(title: "Your agents", note: "merged of ended · time") {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(board.agents.prefix(5), id: \.agent) { score in
                    let ended = Double(max(score.ended, 1))
                    ChartBar(
                        name: score.agent, mark: nil,
                        parts: [
                            .init(fraction: Double(score.merged) / ended, color: Theme.done),
                            .init(fraction: Double(score.abandoned) / ended, color: Theme.err),
                        ],
                        figure: score.ended == 0 ? "–" : "\(score.merged) of \(score.ended)",
                        trailing: (score.estimated ? "≈" : "") + DashboardWords.short(score.seconds), tip: score.text,
                        nameWidth: 74
                    )
                }
                if board.agents.isEmpty {
                    Text("No agent worked in this \(DashboardWords.period(board.days)).")
                        .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                }
                HStack(spacing: 14) {
                    LegendItem(text: "merged", color: Theme.done, glyph: "✓")
                    LegendItem(text: "abandoned", color: Theme.err, glyph: "✕")
                }
            }
        }
    }
}

/// Where the time went, by repo: one hue, the length is the time.
private struct RepoTimePanel: View {
    @Environment(AppModel.self) private var model
    let board: Dashboard

    var body: some View {
        let most = max(board.byRepo.map(\.seconds).max() ?? 1, 1)
        CalmPanel(title: "Where the time went", note: "by repo") {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(board.byRepo.prefix(5), id: \.name) { share in
                    ChartBar(
                        name: share.name, mark: mark(of: share.name),
                        parts: [.init(fraction: share.seconds / most, color: Theme.chart)],
                        trailing: (share.estimated ? "≈" : "") + DashboardWords.short(share.seconds), tip: share.text,
                        nameWidth: 120
                    )
                }
                if board.byRepo.isEmpty {
                    Text("No time recorded in this \(DashboardWords.period(board.days)).")
                        .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                }
            }
        }
    }

    /// The repo's own tile, which says which repo it is and nothing about how much.
    private func mark(of name: String) -> AnyView? {
        guard let repo = model.repos.first(where: { $0.repo.name == name })?.repo else { return nil }
        return AnyView(OrgTile(org: repo.org, color: repo.color, size: 16))
    }
}

/// What merged in the range, as cards in two columns edged in their repo's colour; j k move through them, ↩ reads
/// the PR.
private struct ShippedPanel: View {
    @Environment(AppModel.self) private var model
    let board: Dashboard
    let cursor: Int
    private let page = 5

    var body: some View {
        let shipped = board.shipped
        let first = cursor / page * page
        let shown = Array(shipped.indices.dropFirst(first).prefix(page))
        CalmPanel(title: "Shipped", note: note) {
            if shipped.isEmpty {
                Text("Nothing merged in this \(DashboardWords.period(board.days)).")
                    .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            } else {
                VStack(spacing: 6) {
                    ForEach(shown, id: \.self) { index in
                        card(shipped[index], isCursor: index == cursor)
                            .hint(model.hintLabel(for: .row(.dashboard, index)))
                            .contentShape(Rectangle())
                            .tap { model.clickRow(.dashboard, index) }
                            // A double-click reads the PR, as ↩ does here.
                            .simultaneousGesture(TapGesture(count: 2).onEnded {
                                model.clickRow(.dashboard, index, open: true)
                            })
                            .rightClickMenu { model.rightClickRow(.dashboard, index) } _: {
                                model.rowMenu(.dashboard, index)
                            }
                    }
                }
                HStack(spacing: 6) {
                    if shipped.count > page {
                        Text("\(shipped.count - shown.count) more ·").foregroundStyle(Theme.fg2)
                    }
                    KeyCap(text: model.keyText(for: "row.next", in: "dashboard"))
                    KeyCap(text: model.keyText(for: "row.prev", in: "dashboard"))
                    Text("through them,").foregroundStyle(Theme.fg2)
                    KeyCap(text: model.keyText(for: "open.reader", in: "dashboard"))
                    Text("reads the PR").foregroundStyle(Theme.fg2)
                }
                .font(Theme.ui(12.5))
            }
        }
    }

    private var note: String {
        var parts = ["\(board.merged) merged"]
        if let fastest = board.fastest { parts.append("fastest \(DashboardWords.duration(fastest))") }
        if let median = board.medianToMerge {
            parts.append("median \(DashboardWords.duration(median)) from start to merge")
        }
        return parts.joined(separator: " · ")
    }

    private func card(_ item: Dashboard.Shipped, isCursor: Bool) -> some View {
        let repo = item.pull?.repo
        let edge = repo.map { $0.color.swatch } ?? Theme.fg3
        let details = [
            repo?.name, item.agent, item.took.map(DashboardWords.duration),
            DashboardWords.day(item.mergedAt, now: Clock.now),
            item.took != nil && item.took == board.fastest ? "fastest" : nil,
        ].compactMap(\.self).joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text(item.title).font(Theme.ui(13.5)).foregroundStyle(Theme.fg).lineLimit(1)
                if let number = item.number {
                    Text(verbatim: "#\(number)").font(Theme.ui(13.5)).foregroundStyle(Theme.fg4).fixedSize()
                }
            }
            Text(details).font(Theme.mono(11)).foregroundStyle(Theme.fg3).lineLimit(1)
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heedSelected(isCursor, radius: 8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.canvas.opacity(0.6)))
        .overlay(alignment: .leading) {
            Capsule().fill(edge).frame(width: 2.5).padding(.vertical, 8).padding(.leading, 5)
        }
    }
}

/// Personal bests since the log began, and how long you kept the agents waiting in the range.
private struct BestsPanel: View {
    let board: Dashboard

    var body: some View {
        CalmPanel(
            title: "Your best",
            note: board.since.map { "since " + $0.formatted(.dateTime.day().month()) } ?? ""
        ) {
            VStack(alignment: .leading, spacing: 14) {
                if board.bests.isEmpty, board.longestWait == nil {
                    Text("Bests show once something merged.").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                }
                ForEach(board.bests, id: \.kind.rawValue) { best in
                    row(icon(best.kind), title(best), best.detail + (best.current ? " · this one" : ""))
                }
                if let longest = board.longestWait {
                    row(
                        ("questionmark", Theme.ask),
                        longest <= 15 * 60 ? "No one waited long" :
                            "The longest wait: \(DashboardWords.duration(longest))",
                        longest <= 15 * 60
                            ? "every question answered within \(DashboardWords.duration(max(longest, 60))) this "
                            + DashboardWords.period(board.days)
                            : "your median answer was \(board.medianWait.map(DashboardWords.duration) ?? "–")"
                    )
                }
            }
        }
    }

    private func title(_ best: Dashboard.Best) -> String {
        switch best.kind {
        case .fastestMerge: "Fastest merge: \(best.value)"
        case .mostAtOnce: "Most at once: \(best.value)"
        case .longestStreak: "Longest streak: \(best.value)"
        case .mostInADay: "Busiest day: \(best.value)"
        }
    }

    private func icon(_ kind: Dashboard.Best.Kind) -> (String, Color) {
        switch kind {
        case .fastestMerge: ("bolt.fill", Theme.done)
        case .mostAtOnce: ("square.stack.3d.up.fill", Theme.busy)
        case .longestStreak: ("flame.fill", Theme.block)
        case .mostInADay: ("checkmark.seal.fill", Theme.done)
        }
    }

    private func row(_ icon: (String, Color), _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon.0).font(.system(size: 12, weight: .semibold)).foregroundStyle(icon.1)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 7).fill(Theme.bg3))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.ui(13.5, weight: .semibold)).foregroundStyle(Theme.fg)
                Text(detail).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).lineLimit(2)
            }
        }
    }
}

/// Goals that moved in the range (what came in for them), and what the goal closest to done still needs.
private struct GoalsPanel: View {
    @Environment(AppModel.self) private var model
    let moved: [DashboardGoals.Moved]
    let next: DashboardGoals.Next?
    let days: Int

    var body: some View {
        CalmPanel(title: "Goals that moved", note: "this \(DashboardWords.period(days))") {
            VStack(alignment: .leading, spacing: 12) {
                if moved.isEmpty {
                    Text("No goal moved in this \(DashboardWords.period(days)).")
                        .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                }
                ForEach(moved.prefix(4)) { goal in
                    HStack(spacing: 12) {
                        ScoreRing(score: goal.score, size: 32)
                        (Text(goal.title).foregroundColor(Theme.fg)
                            + Text(goal.done ? "  done" : "").foregroundColor(Theme.fg3))
                            .font(Theme.ui(13.5))
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(steps(goal)).font(Theme.mono(11.5)).foregroundStyle(Theme.fg2).lineLimit(1)
                    }
                }
            }
            if let next {
                HStack(alignment: .firstTextBaseline) {
                    Text("Next up").font(Theme.ui(14, weight: .semibold)).foregroundStyle(Theme.fg)
                    Spacer()
                    Text("from your goals").font(Theme.mono(11)).foregroundStyle(Theme.fg3)
                }
                .padding(.top, 6)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(next.title) still needs \(next.missing.prefix(2).joined(separator: " and ")).")
                        .font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                KeyHint("view.goals") {
                    Text("goes there").font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                }
            }
        }
    }

    private func steps(_ goal: DashboardGoals.Moved) -> String {
        var parts: [String] = []
        if goal.merged > 0 { parts.append("\(goal.merged) merged") }
        let rest = goal.steps - goal.merged
        if rest > 0 { parts.append("\(rest) step\(rest == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }
}
