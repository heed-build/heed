import HeedCore
import SwiftUI

// The dashboard's graphs, drawn from what HeedCore worked out (`Dashboard.sparks`, `weeks`, `heat`). One hue for
// magnitude, thin lines, status colours only where a bar says a status, a legend for two series, and a readout of the
// values for every mark you point at. Each graph also says itself in words for VoiceOver.

extension Theme {
    /// The one hue magnitude is drawn in: a line, a bar's length, the heat map's steps.
    static let chart = Color(CalmPalette.chart)
    /// The earlier period's line, and the empty steps and tracks.
    static let chartQuiet = Color(CalmPalette.chartQuiet)
    static let track = Color(CalmPalette.track)

    /// The heat map's steps, faint to full: one hue, so the step is the magnitude.
    static func heat(_ level: Int) -> Color {
        switch level {
        case 0: track
        case 1: chart.opacity(CalmPalette.heatOpacities[0])
        case 2: chart.opacity(CalmPalette.heatOpacities[1])
        case 3: chart.opacity(CalmPalette.heatOpacities[2])
        default: chart
        }
    }
}

/// A calm section with a title, a quiet note, anything on the right (a legend) and its content.
struct CalmPanel<Trailing: View, Content: View>: View {
    let title: String
    var note = ""
    /// What a click on the note runs.
    var noteRuns: CommandInvocation?
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
                if !note.isEmpty {
                    Text(note).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1).clickRuns(noteRuns)
                }
                Spacer(minLength: 8)
                trailing
            }
            content
        }
        .padding(Theme.inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .section()
    }
}

extension CalmPanel where Trailing == EmptyView {
    init(title: String, note: String = "", noteRuns: CommandInvocation? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.noteRuns = noteRuns
        trailing = EmptyView()
        self.content = content()
    }
}

/// A bubble with the values of the mark under the pointer.
struct ChartTip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.ui(12, weight: .medium))
            .foregroundStyle(Theme.fg)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.raised2))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.hairline2))
            .shadow(color: Theme.shadow(0.35), radius: 6, y: 2)
            .allowsHitTesting(false)
    }
}

private struct HoverTip: ViewModifier {
    let text: String
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering = $0 }
            .overlay(alignment: .top) {
                if hovering { ChartTip(text: text).offset(y: -32).zIndex(10) }
            }
            .zIndex(hovering ? 10 : 0)
            .accessibilityLabel(text)
    }
}

extension View {
    /// What a mark says when you point at it.
    func hoverTip(_ text: String) -> some View { modifier(HoverTip(text: text)) }
}

/// A tile's line: scaled to its own highest point, 2 px, the newest point dotted. A point with nothing recorded
/// breaks the line; a line with one point is that dot.
struct SparkLine: View {
    let values: [Double?]
    var color = Theme.chart
    var summary = ""

    var body: some View {
        Canvas { context, size in
            let points = Self.points(values, in: size)
            var run: [CGPoint] = []
            func flush() {
                if run.count > 1 {
                    var path = Path()
                    path.addLines(run)
                    context.stroke(
                        path,
                        with: .color(color),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                    )
                }
                run = []
            }
            for point in points {
                if let point { run.append(point) } else { flush() }
            }
            flush()
            if let last = points.compactMap(\.self).last {
                context.fill(
                    Path(ellipseIn: CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6)), with: .color(color)
                )
            }
        }
        .frame(minWidth: 40, idealWidth: 150, maxWidth: 150, minHeight: 44, maxHeight: 44)
        .accessibilityLabel(summary)
    }

    /// Each value's place in `size`, nil where there is none; flat on the bottom edge when every value is zero.
    static func points(_ values: [Double?], in size: CGSize) -> [CGPoint?] {
        let most = max(values.compactMap(\.self).max() ?? 0, 0.0001)
        let step = values.count > 1 ? (size.width - 6) / CGFloat(values.count - 1) : 0
        return values.enumerated().map { index, value in
            value.map { CGPoint(
                x: 3 + CGFloat(index) * step,
                y: size.height - 3 - CGFloat($0 / most) * (size.height - 8)
            ) }
        }
    }
}

/// Merged per week: this period's line and the period before's, dashed, on one scale. Pointing at a week reads both.
struct WeeksChart: View {
    let weeks: [Dashboard.Week]
    @State private var hovered: Int?

    private let left: CGFloat = 30
    private let bottom: CGFloat = 22
    private let top: CGFloat = 26

    var body: some View {
        let most = weeks.map { max($0.merged, $0.before) }.max() ?? 0
        let ticks = DashboardWords.ticks(upTo: most)
        let ceiling = CGFloat(ticks.last ?? 1)
        GeometryReader { geometry in
            let plot = CGRect(
                x: left, y: top, width: max(geometry.size.width - left - 8, 1),
                height: max(geometry.size.height - top - bottom, 1)
            )
            let point = { (index: Int, value: Int) -> CGPoint in
                CGPoint(
                    x: plot.minX + (weeks.count > 1 ? plot.width * CGFloat(index) / CGFloat(weeks.count - 1) : 0),
                    y: plot.maxY - plot.height * CGFloat(value) / ceiling
                )
            }
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for tick in ticks {
                        let y = plot.maxY - plot.height * CGFloat(tick) / ceiling
                        var line = Path()
                        line.move(to: CGPoint(x: plot.minX, y: y))
                        line.addLine(to: CGPoint(x: plot.maxX, y: y))
                        context.stroke(line, with: .color(Theme.hairline2), lineWidth: 1)
                        context.draw(
                            Text("\(tick)").font(Theme.ui(11)).foregroundColor(Theme.fg4),
                            at: CGPoint(x: plot.minX - 8, y: y), anchor: .trailing
                        )
                    }
                    for index in Self.labelled(weeks.count) {
                        context.draw(
                            Text(DashboardWords.axisDay(weeks[index].start)).font(Theme.ui(11))
                                .foregroundColor(Theme.fg3),
                            at: CGPoint(x: point(index, 0).x, y: plot.maxY + 11),
                            anchor: index == 0 ? .leading : index == weeks.count - 1 ? .trailing : .center
                        )
                    }
                    var before = Path()
                    var now = Path()
                    for index in weeks.indices {
                        let earlier = point(index, weeks[index].before)
                        let current = point(index, weeks[index].merged)
                        if index == 0 {
                            before.move(to: earlier)
                            now.move(to: current)
                        } else {
                            before.addLine(to: earlier)
                            now.addLine(to: current)
                        }
                    }
                    context.stroke(
                        before,
                        with: .color(Theme.chartQuiet),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [5, 4])
                    )
                    context.stroke(
                        now,
                        with: .color(Theme.chart),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                    )
                    if let index = hovered {
                        var guide = Path()
                        guide.move(to: CGPoint(x: point(index, 0).x, y: plot.minY))
                        guide.addLine(to: CGPoint(x: point(index, 0).x, y: plot.maxY))
                        context.stroke(guide, with: .color(Theme.hairline2), lineWidth: 1)
                    }
                    for (index, week) in weeks.enumerated() where index == hovered || index == weeks.count - 1 {
                        for (value, color) in [(week.before, Theme.chartQuiet), (week.merged, Theme.chart)] {
                            let center = point(index, value)
                            let ring = Path(ellipseIn: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10))
                            context.fill(ring, with: .color(Theme.section))
                            context.fill(
                                Path(ellipseIn: CGRect(x: center.x - 3.5, y: center.y - 3.5, width: 7, height: 7)),
                                with: .color(color)
                            )
                        }
                    }
                }
                if let last = weeks.last, hovered == nil {
                    Text("\(last.merged) this week").font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
                        .fixedSize()
                        .position(x: point(weeks.count - 1, 0).x - 40, y: max(point(0, last.merged).y - 16, 10))
                        .allowsHitTesting(false)
                }
                if let index = hovered, weeks.indices.contains(index) {
                    let x = point(index, 0).x
                    ChartTip(text: weeks[index].text())
                        .position(x: min(max(x, 150), geometry.size.width - 150), y: 8)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case let .active(location):
                    guard weeks.count > 1, plot.width > 0 else { return }
                    let raw = (location.x - plot.minX) / plot.width * CGFloat(weeks.count - 1)
                    hovered = min(max(Int(raw.rounded()), 0), weeks.count - 1)
                case .ended: hovered = nil
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Dashboard.weeksDescription(weeks))
    }

    /// The first, the middle and the last week carry a date.
    static func labelled(_ count: Int) -> [Int] {
        count > 2 ? [0, (count - 1) / 2, count - 1] : Array(0 ..< count)
    }
}

/// Twelve weeks of agent time per day: a column per week, Monday at the top. Pointing at a day reads it.
struct HeatMap: View {
    let grid: [[Dashboard.HeatCell?]]
    private let gap: CGFloat = 4
    private let cell: CGFloat = 19

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .trailing, spacing: gap) {
                    ForEach(0 ..< 7, id: \.self) { row in
                        Text(["Mon", "", "Wed", "", "Fri", "", "Sun"][row])
                            .font(Theme.ui(11)).foregroundStyle(Theme.fg4).frame(width: 26, alignment: .trailing)
                            .frame(height: cell)
                    }
                }
                HStack(alignment: .top, spacing: gap) {
                    ForEach(grid.indices, id: \.self) { week in
                        VStack(spacing: gap) {
                            ForEach(0 ..< 7, id: \.self) { row in
                                if let day = grid[week][row] {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Theme.heat(day.level))
                                        .frame(width: cell, height: cell)
                                        .hoverTip(day.text)
                                } else {
                                    Color.clear.frame(width: cell, height: cell)
                                }
                            }
                        }
                    }
                }
            }
            HStack(spacing: 5) {
                Text("less").font(Theme.ui(11)).foregroundStyle(Theme.fg4)
                ForEach(0 ..< 5, id: \.self) { level in
                    RoundedRectangle(cornerRadius: 3).fill(Theme.heat(level)).frame(width: 13, height: 13)
                }
                Text("more").font(Theme.ui(11)).foregroundStyle(Theme.fg4)
            }
            .padding(.leading, 36)
        }
    }
}

/// A horizontal bar: a name, a track with the bar in it, and what it adds up to. `parts` are segments in their own
/// colour, in order, as fractions of the track (2 px apart); pointing at the row reads `tip`.
struct ChartBar: View {
    struct Part {
        let fraction: Double
        let color: Color
    }

    let name: String
    var mark: AnyView?
    let parts: [Part]
    var figure = ""
    var trailing = ""
    let tip: String
    var nameWidth: CGFloat = 96

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 7) {
                if let mark { mark }
                Text(name).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1)
            }
            .frame(width: nameWidth, alignment: .leading)
            GeometryReader { bar in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    HStack(spacing: 2) {
                        ForEach(parts.indices, id: \.self) { index in
                            Capsule().fill(parts[index].color)
                                .frame(width: max(
                                    parts[index].fraction > 0 ? 4 : 0,
                                    bar.size.width * parts[index].fraction
                                ))
                        }
                    }
                }
            }
            .frame(height: 7)
            if !figure.isEmpty {
                Text(figure).font(Theme.ui(12)).foregroundStyle(Theme.fg3).frame(width: 52, alignment: .trailing)
            }
            Text(trailing).font(Theme.ui(12)).foregroundStyle(Theme.fg3).frame(width: 52, alignment: .trailing)
        }
        .contentShape(Rectangle())
        .hoverTip(tip)
    }
}

/// A key to what a colour or line style means.
struct LegendItem: View {
    enum Style { case line, dashed, swatch }

    let text: String
    let color: Color
    var style = Style.swatch
    var glyph: String?

    var body: some View {
        HStack(spacing: 6) {
            switch style {
            case .line: Capsule().fill(color).frame(width: 14, height: 2)
            case .dashed:
                HStack(spacing: 2) { ForEach(0 ..< 3, id: \.self) { _ in
                    Capsule().fill(color).frame(width: 3, height: 2)
                } }
            case .swatch: Capsule().fill(color).frame(width: 14, height: 5)
            }
            Text((glyph.map { $0 + " " } ?? "") + text).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        }
    }
}
