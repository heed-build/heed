import Foundation

/// How long ago, as a list's right column says it: `4m`, `3h`, `5d`, `3w`, `2mo`. No space, no "ago", one letter or
/// two: the shape every list in the app uses for an age (Browse's rows and its `updated 3m ago` line are this).
public enum AgeFormat {
    public static func compact(from date: Date, to now: Date) -> String {
        let seconds = max(now.timeIntervalSince(date), 0)
        let days = Int(seconds / 86400)
        if days < 1 {
            if seconds < 3600 { return "\(Int(seconds / 60))m" }
            return "\(Int(seconds / 3600))h"
        }
        if days < 14 { return "\(days)d" }
        if days < 60 { return "\(days / 7)w" }
        return "\(days / 30)mo"
    }
}
