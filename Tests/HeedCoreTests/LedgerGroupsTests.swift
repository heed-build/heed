import Foundation
@testable import HeedCore
import Testing

struct LedgerGroupsTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    /// Thursday 3 December 2026, noon UTC.
    private let now = Date(timeIntervalSince1970: 1_796_299_200)

    private func entry(_ id: String, daysAgo: Double) -> LedgerEntry {
        let at = now.addingTimeInterval(-daysAgo * 86400)
        return LedgerEntry(id: id, title: id, startedAt: at.addingTimeInterval(-3600), endedAt: at, outcome: "merged")
    }

    @Test func groupsByWeekThenMonthKeepingTheOrder() {
        let entries = [
            entry("a", daysAgo: 0), entry("b", daysAgo: 2), entry("c", daysAgo: 4), entry("d", daysAgo: 10),
            entry("e", daysAgo: 40), entry("f", daysAgo: 45),
        ]
        let groups = LedgerGroups.groups(entries, now: now, calendar: calendar)
        #expect(groups.map(\.title) == ["This week", "Last week", "October 2026"])
        #expect(groups.map(\.indices) == [[0, 1], [2, 3], [4, 5]])
    }

    @Test func aWeekStartsOnTheCalendarsFirstWeekday() {
        // Thursday 3 Dec: Monday 30 Nov is this week, Sunday 29 Nov the last.
        #expect(LedgerGroups.groups([entry("mon", daysAgo: 3.0)], now: now, calendar: calendar).first?
            .title == "This week")
        #expect(LedgerGroups.groups([entry("sun", daysAgo: 4.0)], now: now, calendar: calendar).first?
            .title == "Last week")
    }

    @Test func rowsNameTheirDayShortly() {
        func word(_ days: Double) -> String { LedgerGroups.dayWord(
            now.addingTimeInterval(-days * 86400),
            now: now,
            calendar: calendar
        ) }
        #expect(word(0) == "today")
        #expect(word(1) == "yesterday")
        #expect(word(3) == "Mon")
        #expect(word(10) == "23 Nov")
        #expect(LedgerGroups.groups([], now: now, calendar: calendar).isEmpty)
    }
}
