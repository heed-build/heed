import Foundation

/// The ledger's list pattern (design/calm, "List views"): the entries, newest first, under group headers by week, and
/// the short word a row shows for its date.
public enum LedgerGroups {
    public struct Group: Equatable, Sendable {
        /// `This week`, `Last week`, then the month (`November 2026`).
        public let title: String
        /// Positions in the list that was grouped.
        public let indices: [Int]
    }

    /// `entries` (already ordered newest first) as consecutive groups.
    public static func groups(_ entries: [LedgerEntry], now: Date, calendar: Calendar = .current) -> [Group] {
        var out: [(title: String, indices: [Int])] = []
        for (index, entry) in entries.enumerated() {
            let title = title(for: entry.updatedAt, now: now, calendar: calendar)
            if out.last?.title == title {
                out[out.count - 1].indices.append(index)
            } else {
                out.append((title, [index]))
            }
        }
        return out.map { Group(title: $0.title, indices: $0.indices) }
    }

    static func title(for date: Date, now: Date, calendar: Calendar) -> String {
        let weeks = calendar.dateComponents(
            [.weekOfYear], from: calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date,
            to: calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        ).weekOfYear ?? 0
        if weeks <= 0 { return "This week" }
        if weeks == 1 { return "Last week" }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "LLLL yyyy"
        return formatter.string(from: date)
    }

    /// `today`, `yesterday`, a weekday inside the last week (`Mon`), else `12 Oct`.
    public static func dayWord(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: date),
            to: calendar.startOfDay(for: now)
        ).day ?? 0
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        switch days {
        case ...0: return "today"
        case 1: return "yesterday"
        case 2 ... 6:
            formatter.dateFormat = "EEE"
            return formatter.string(from: date)
        default:
            formatter.dateFormat = "d MMM"
            return formatter.string(from: date)
        }
    }
}
