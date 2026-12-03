import Foundation

/// What the dashboard's graphs draw, worked out here so the views only draw: the line in each tile, merges per week
/// against the same weeks of the period before, the heat map's cells, the scale of a chart and the words each mark says
/// when you point at it.
public extension Dashboard {
    /// The weeks the line chart draws (this period's and, set against them, the same count before).
    static let chartWeeks = 12

    /// How many days one point of a tile's line stands for: a day up to four weeks, a week beyond.
    static func sparkBucket(days: Int) -> Int { days > 28 ? 7 : 1 }

    /// The line in each tile. `nil` is a point with nothing recorded (no answer that day): the line breaks there.
    struct Sparks: Equatable, Sendable {
        /// Days each point stands for.
        public var bucket = 1
        public var merged: [Double] = []
        public var agentTime: [Double] = []
        public var answered: [Double] = []
        /// The median wait per point.
        public var wait: [Double?] = []
        /// Reported cost over PRs merged, per point; nil where either is missing.
        public var costPerMerge: [Double?] = []
    }

    /// The point `day` of `days` falls in when each holds `size` days; the newest point is whole, the oldest holds
    /// what is left.
    internal static func bucketIndex(day: Int, days: Int, size: Int) -> Int {
        (day + (size - days % size) % size) / size
    }

    /// The count of points `days` make at `size` days each.
    internal static func bucketCount(days: Int, size: Int) -> Int { (days + size - 1) / size }

    /// Sums per-day values into points.
    internal static func summed(_ values: [Double], days: Int, size: Int) -> [Double] {
        var result = Array(repeating: 0.0, count: bucketCount(days: days, size: size))
        for (day, value) in values.enumerated() where day < days {
            result[bucketIndex(day: day, days: days, size: size)] += value
        }
        return result
    }

    /// The tiles' lines from the range's per-day figures and its answered waits (`day`: offset from `start`).
    internal static func sparks(of board: Dashboard, waits: [(day: Int, wait: TimeInterval)]) -> Sparks {
        let size = sparkBucket(days: board.days)
        let days = board.days
        var sparks = Sparks(bucket: size)
        sparks.merged = summed(board.mergedPerDay.map(Double.init), days: days, size: size)
        sparks.agentTime = summed(board.perDay, days: days, size: size)
        sparks.answered = summed(board.answeredPerDay.map(Double.init), days: days, size: size)
        let count = bucketCount(days: days, size: size)
        var grouped = Array(repeating: [TimeInterval](), count: count)
        for (day, wait) in waits where (0 ..< days).contains(day) {
            grouped[bucketIndex(day: day, days: days, size: size)].append(wait)
        }
        sparks.wait = grouped.map { median($0) }
        let cost = summed(board.costPerDay, days: days, size: size)
        sparks.costPerMerge = zip(cost, sparks.merged).map { cost, merged in
            cost > 0 && merged > 0 ? cost / merged : nil
        }
        return sparks
    }

    /// One week of the line chart: seven days ending on `end`, the PRs merged in them and in the same week of the
    /// period before.
    struct Week: Equatable, Sendable, Identifiable {
        public var start: Date
        public var end: Date
        public var merged: Int
        public var before: Int
        public var id: Date { start }

        /// `24 – 30 Nov`, `28 Oct – 3 Nov`.
        public func range(calendar: Calendar = .current) -> String {
            DashboardWords.dateRange(start, end, calendar: calendar)
        }

        /// What pointing at the week says.
        public func text(calendar: Calendar = .current) -> String {
            "\(range(calendar: calendar)) · \(merged) merged · \(before) the same week before"
        }
    }

    /// `weeks` weeks ending today, oldest first, each with its merges and those of the week `weeks` weeks earlier.
    static func weekly(merges: [Date], today: Date, weeks: Int = chartWeeks, calendar: Calendar) -> [Week] {
        let today = calendar.startOfDay(for: today)
        var now = Array(repeating: 0, count: weeks)
        var before = Array(repeating: 0, count: weeks)
        for merge in merges {
            let day = calendar.dateComponents([.day], from: calendar.startOfDay(for: merge), to: today).day ?? -1
            guard day >= 0 else { continue }
            let back = day / 7
            if back < weeks {
                now[weeks - 1 - back] += 1
            } else if back < 2 * weeks {
                before[2 * weeks - 1 - back] += 1
            }
        }
        return (0 ..< weeks).map { index in
            let end = calendar.date(byAdding: .day, value: -7 * (weeks - 1 - index), to: today) ?? today
            let start = calendar.date(byAdding: .day, value: -6, to: end) ?? end
            return Week(start: start, end: end, merged: now[index], before: before[index])
        }
    }

    /// The chart's words for someone who does not see it: every week, newest last.
    static func weeksDescription(_ weeks: [Week], calendar: Calendar = .current) -> String {
        guard !weeks.isEmpty else { return "No weeks to show." }
        return "PRs merged per week, \(weeks.count) weeks against the \(weeks.count) before. "
            + weeks.map { $0.text(calendar: calendar) }.joined(separator: ". ") + "."
    }

    /// A day in the heat map: when, how long agents worked, which of the five shades, and what pointing at it says.
    struct HeatCell: Equatable, Sendable {
        public var date: Date
        public var seconds: TimeInterval
        public var level: Int
        public var text: String
    }

    /// Twelve weeks of agent time as a grid: a column per week, Monday at the top. `columns[week][row]` is nil where
    /// the grid has no day (before the first one).
    func heat(calendar: Calendar = .current) -> [[HeatCell?]] {
        let lead = (calendar.component(.weekday, from: calendarStart) + 5) % 7
        let weeks = (lead + self.calendar.count + 6) / 7
        return (0 ..< weeks).map { week in
            (0 ..< 7).map { row -> HeatCell? in
                let index = week * 7 + row - lead
                guard self.calendar.indices.contains(index) else { return nil }
                let seconds = self.calendar[index]
                let date = calendar.date(byAdding: .day, value: index, to: calendarStart) ?? calendarStart
                return HeatCell(
                    date: date, seconds: seconds, level: level(seconds, in: self.calendar),
                    text: DashboardWords.longDay(date, calendar: calendar) + " · "
                        + (seconds > 0 ? DashboardWords.hours(seconds) : "no agent time")
                )
            }
        }
    }
}

public extension Dashboard.AgentScore {
    /// What pointing at an agent's bar says.
    var text: String {
        let ended = ended == 0 ? "none ended" : "\(merged) merged, \(abandoned) abandoned, of \(ended) that ended"
        return "\(agent): \(ended) · " + (estimated ? "about " : "") + DashboardWords.hours(seconds)
    }
}

public extension Dashboard.Share {
    /// What pointing at a repo's bar says.
    var text: String { "\(name): " + (estimated ? "about " : "") + DashboardWords.hours(seconds) }
}

public extension DashboardWords {
    /// `Tue 24 Nov`.
    static func longDay(_ date: Date, calendar: Calendar = .current) -> String {
        format(date, "EEE d MMM", calendar: calendar)
    }

    /// `24 – 30 Nov`, or `28 Oct – 3 Nov` across months.
    static func dateRange(_ start: Date, _ end: Date, calendar: Calendar = .current) -> String {
        let sameMonth = calendar.component(.month, from: start) == calendar.component(.month, from: end)
        if sameMonth { return format(start, "d", calendar: calendar) + " – " + format(end, "d MMM", calendar: calendar)
        }
        return format(start, "d MMM", calendar: calendar) + " – " + format(end, "d MMM", calendar: calendar)
    }

    /// `24 Nov`: an axis label.
    static func axisDay(_ date: Date, calendar: Calendar = .current) -> String {
        format(date, "d MMM", calendar: calendar)
    }

    private static func format(_ date: Date, _ pattern: String, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    /// The ticks of a count axis from 0 up past `most`: whole numbers a person would pick (0, 5, 10, 15), about
    /// `target` steps.
    static func ticks(upTo most: Int, target: Int = 3) -> [Int] {
        let top = max(most, 1)
        let raw = Double(top) / Double(max(target, 1))
        let magnitude = pow(10, floor(log10(raw)))
        let norm = raw / magnitude
        let step = max(1, Int((norm <= 1 ? 1 : norm <= 2 ? 2 : norm <= 5 ? 5 : 10) * magnitude))
        var ticks = [0]
        while let last = ticks.last, last < top {
            ticks.append(last + step)
        }
        return ticks
    }
}

public extension DashboardWords {
    /// A bar's figure: `34 h`, `12 m`.
    static func short(_ seconds: TimeInterval) -> String {
        seconds >= 3600 ? "\(Int((seconds / 3600).rounded())) h" : "\(Int(seconds / 60)) m"
    }
}
