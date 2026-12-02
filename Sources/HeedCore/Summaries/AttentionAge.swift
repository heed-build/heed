import Foundation

/// `max_age_days` (`[attention]`, `[browse]`): how old a GitHub item may be, by its last update. The cut-off goes to
/// GitHub too (the `updated:>=` qualifier of the searches, `since=` of the notifications) so fewer calls are spent. 0
/// is no cap.
public enum AttentionAge {
    public static let defaultDays = 60
    /// The most `max_age_days` takes (ten years).
    public static let maxDays = 3650

    /// The moment before which an item is too old, or nil when `days` is 0 (no cap).
    public static func cutoff(days: Int, now: Date) -> Date? {
        days > 0 ? now.addingTimeInterval(-TimeInterval(days) * 86400) : nil
    }

    /// `updated:>=2026-09-17` for a GitHub search (the cut-off's day, UTC), or nil when there is no cap.
    public static func qualifier(days: Int, now: Date) -> String? {
        cutoff(days: days, now: now).map { "updated:>=\(day($0))" }
    }

    /// `2026-09-17T10:00:00Z`, for the notifications' `since=`, or nil when there is no cap.
    public static func since(days: Int, now: Date) -> String? {
        cutoff(days: days, now: now)?.formatted(.iso8601)
    }

    static func day(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
