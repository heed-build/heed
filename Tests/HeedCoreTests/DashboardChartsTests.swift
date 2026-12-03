import Foundation
@testable import HeedCore
import Testing

struct DashboardChartsTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// Noon on a fixed day, UTC.
    private let now = Date(timeIntervalSince1970: TimeInterval(1_800_000_000 - 1_800_000_000 % 86400 + 12 * 3600))

    private func daysAgo(_ days: Double, hour: Double = 0) -> Date {
        calendar.startOfDay(for: now).addingTimeInterval(-days * 86400 + hour * 3600)
    }

    private func event(
        _ at: Date, _ kind: EventKind, _ session: String? = nil, subject: String? = nil, state: AgentState? = nil
    ) -> LoggedEvent {
        LoggedEvent(
            at: at, kind: kind, session: session, subject: subject, payload: state.map { ["state": $0.rawValue] } ?? [:]
        )
    }

    @Test func pointsCoverTheRangeAndTheNewestIsWhole() {
        #expect(Dashboard.sparkBucket(days: 7) == 1 && Dashboard.sparkBucket(days: 28) == 1)
        #expect(Dashboard.sparkBucket(days: 84) == 7 && Dashboard.sparkBucket(days: 29) == 7)
        #expect(Dashboard.sparkBucket(days: 14) == 1)
        // 84 days in weeks: twelve points, each a whole week.
        let weekly = Dashboard.summed(Array(repeating: 1, count: 84), days: 84, size: 7)
        #expect(weekly.count == 12 && weekly.allSatisfy { $0 == 7 })
        // A range that is not whole weeks keeps its newest week whole and the oldest holds the rest.
        let odd = Dashboard.summed(Array(repeating: 1, count: 10), days: 10, size: 7)
        #expect(odd == [3, 7])
        #expect(Dashboard.summed([1, 2, 3], days: 3, size: 1) == [1, 2, 3])
    }

    @Test func eachTileGetsItsOwnLine() {
        let events = [
            event(daysAgo(0, hour: 9), .pullMerged, "a", subject: "acme/api#1"),
            event(daysAgo(0, hour: 10), .pullMerged, "b", subject: "acme/api#2"),
            event(daysAgo(2, hour: 9), .pullMerged, "c", subject: "acme/api#3"),
            event(daysAgo(2, hour: 9), .state, "c", state: .working),
            event(daysAgo(2, hour: 11), .state, "c", state: .idle),
            event(daysAgo(1, hour: 9), .questionAsked, "c"),
            event(daysAgo(1, hour: 9.5), .questionAnswered, "c"),
            event(daysAgo(1, hour: 14), .questionAsked, "c"),
            event(daysAgo(1, hour: 14.25), .questionAnswered, "c"),
        ]
        let board = Dashboard.build(
            events: events, sessions: [], closed: [], pulls: GitHubState(), days: 7, now: now, calendar: calendar
        )
        let sparks = board.sparks
        #expect(sparks.bucket == 1 && sparks.merged.count == 7)
        #expect(sparks.merged == [0, 0, 0, 0, 1, 0, 2])
        #expect(sparks.agentTime[4] == 2 * 3600 && sparks.agentTime[6] == 0)
        #expect(sparks.answered == [0, 0, 0, 0, 0, 2, 0])
        // The median of 30 and 15 minutes on the day they were asked; nothing the other days.
        #expect(sparks.wait[5] == 22.5 * 60 && sparks.wait[4] == nil && sparks.wait.count == 7)
        // No agent reported a cost: no line to draw.
        #expect(sparks.costPerMerge.allSatisfy { $0 == nil })
    }

    @Test func weeksAreSetAgainstTheSameWeeksBefore() {
        let today = calendar.startOfDay(for: now)
        let merges = [
            // This week (the last seven days), twice; the day it ends and six days back.
            daysAgo(0, hour: 8), daysAgo(6, hour: 8),
            // The week before it.
            daysAgo(7, hour: 8),
            // Twelve weeks back from this week: the same week of the period before.
            daysAgo(84, hour: 8), daysAgo(90, hour: 8),
            // Past both periods, and tomorrow: neither.
            daysAgo(200), daysAgo(-1, hour: 8),
        ]
        let weeks = Dashboard.weekly(merges: merges, today: today, calendar: calendar)
        #expect(weeks.count == Dashboard.chartWeeks)
        #expect(weeks.last?.end == today && weeks.last?.start == calendar.date(byAdding: .day, value: -6, to: today))
        #expect(weeks.last?.merged == 2 && weeks[10].merged == 1)
        #expect(weeks.last?.before == 2 && weeks[10].before == 0)
        #expect(weeks.map(\.merged).reduce(0, +) == 3 && weeks.map(\.before).reduce(0, +) == 2)
        // Oldest first, and each starts the day after the one before ends.
        for pair in zip(weeks, weeks.dropFirst()) {
            #expect(calendar.date(byAdding: .day, value: 1, to: pair.0.end) == pair.1.start)
        }
    }

    @Test func theBoardCarriesItsWeeksAndTheyAddUpToTheRange() {
        let events = (0 ..< 7).map { event(
            daysAgo(Double($0), hour: 9),
            .pullMerged,
            "s\($0)",
            subject: "acme/api#\($0)"
        ) }
        let board = Dashboard.build(
            events: events, sessions: [], closed: [], pulls: GitHubState(), days: 7, now: now, calendar: calendar
        )
        // Seven days of merges are the newest week, and the tile and the line's last point agree.
        #expect(board.weeks.last?.merged == board.merged && board.merged == 7)
    }

    @Test func aWeekSaysWhenAndHowMany() {
        let week = Dashboard.Week(
            start: daysAgo(6), end: daysAgo(0), merged: 12, before: 7
        )
        let text = week.text(calendar: calendar)
        #expect(text.hasSuffix("· 12 merged · 7 the same week before"))
        #expect(text.contains(" – "))
        let across = DashboardWords.dateRange(
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 28))!,
            calendar.date(from: DateComponents(year: 2026, month: 11, day: 3))!, calendar: calendar
        )
        #expect(across == "28 Oct – 3 Nov")
        let within = DashboardWords.dateRange(
            calendar.date(from: DateComponents(year: 2026, month: 11, day: 24))!,
            calendar.date(from: DateComponents(year: 2026, month: 11, day: 30))!, calendar: calendar
        )
        #expect(within == "24 – 30 Nov")
        #expect(Dashboard.weeksDescription([], calendar: calendar) == "No weeks to show.")
        #expect(Dashboard.weeksDescription([week], calendar: calendar).contains("1 weeks against the 1 before"))
    }

    @Test func theHeatMapIsAGridOfWeeksWithMondayAtTheTop() {
        let events = [
            event(daysAgo(0, hour: 9), .state, "a", state: .working),
            event(daysAgo(0, hour: 11), .state, "a", state: .idle),
            event(daysAgo(3, hour: 9), .state, "a", state: .working),
            event(daysAgo(3, hour: 10), .state, "a", state: .idle),
        ]
        let board = Dashboard.build(
            events: events, sessions: [], closed: [], pulls: GitHubState(), days: 7, now: now, calendar: calendar
        )
        let grid = board.heat(calendar: calendar)
        #expect(grid.allSatisfy { $0.count == 7 })
        #expect(grid.count == 12 && grid[0][0] != nil)
        let cells = grid.flatMap { $0 }.compactMap(\.self)
        #expect(cells.count == board.calendar.count)
        // Cells run in date order down each column and across weeks, and the last is today.
        #expect(cells.last?.date == calendar.startOfDay(for: now))
        #expect(zip(cells, cells.dropFirst()).allSatisfy { $0.date < $1.date })
        #expect(cells.last?.level == 4 && cells.last?.text.hasSuffix("· 2 h 0 m") == true)
        let quiet = cells.first { $0.seconds == 0 }
        #expect(quiet?.level == 0 && quiet?.text.hasSuffix("· no agent time") == true)
        let weekdays = grid.flatMap { $0 }.enumerated().compactMap { index, cell in
            cell.map { calendar.component(.weekday, from: $0.date) == (index % 7 + 1) % 7 + 1 }
        }
        #expect(weekdays.allSatisfy { $0 })
    }

    @Test func aChartAxisCountsInStepsAPersonWouldPick() {
        #expect(DashboardWords.ticks(upTo: 12) == [0, 5, 10, 15])
        #expect(DashboardWords.ticks(upTo: 0) == [0, 1])
        #expect(DashboardWords.ticks(upTo: 3) == [0, 1, 2, 3])
        #expect(DashboardWords.ticks(upTo: 40) == [0, 20, 40])
        #expect(DashboardWords.ticks(upTo: 130) == [0, 50, 100, 150])
    }

    @Test func eachBarSaysItsNumbersWhenPointedAt() {
        var score = Dashboard.AgentScore(agent: "opencode")
        score.ended = 4
        score.merged = 1
        score.abandoned = 3
        score.seconds = 8 * 3600
        score.estimated = true
        #expect(score.text == "opencode: 1 merged, 3 abandoned, of 4 that ended · about 8 h 0 m")
        score.ended = 0
        #expect(score.text.contains("none ended"))
        let share = Dashboard.Share(name: "markgraph", seconds: 7 * 3600, estimated: false)
        #expect(share.text == "markgraph: 7 h 0 m")
    }
}

struct DashboardWordsTests {
    @Test func aBarsFigureIsHoursFromAnHourAndMinutesBelow() {
        #expect(DashboardWords.short(34 * 3600) == "34 h" && DashboardWords.short(5400) == "2 h")
        #expect(DashboardWords.short(1500) == "25 m" && DashboardWords.short(0) == "0 m")
    }
}
