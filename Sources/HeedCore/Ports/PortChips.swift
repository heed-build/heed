import Foundation

/// How the rail words a port: the chip in the dock and the lines of its popover. Pure. Board `rail-ports`.
public enum PortChips {
    /// The most chips the dock shows in a row before the rest fold into `+N`.
    public static let shown = 3

    /// `:5173 vite`: the port and what is behind it (the page title, else the process).
    public static func chip(_ entry: PortEntry) -> String {
        // A page title is someone else's words and can be long: a short one names the chip, else the process does.
        let title = entry.answer?.title?.display ?? ""
        let caption = !title.isEmpty && title.count <= 10 ? title : entry.processName ?? ""
        return caption.isEmpty ? entry.label : "\(entry.label) \(caption)"
    }

    /// `localhost:5173`.
    public static func address(_ entry: PortEntry) -> String { "localhost:\(entry.port)" }

    /// The chips of the dock and how many more there are.
    public static func split(_ entries: [PortEntry]) -> (shown: [PortEntry], more: Int) {
        (Array(entries.prefix(shown)), max(0, entries.count - shown))
    }

    /// `node · pid 48211 · Docs preview · 200`: process, pid and what answered, a part left out when unknown.
    public static func detail(_ entry: PortEntry) -> String {
        var parts: [String] = []
        if let name = entry.processName { parts.append(name) }
        if let pid = entry.pid { parts.append("pid \(pid)") }
        if entry.source == .printed { parts.append("printed by a terminal") }
        if let answer = entry.answer {
            if answer.kind == .page, let title = answer.title?.display, !title.isEmpty { parts.append(title) }
            parts.append(answer.kind == .page ? "\(answer.status)" : "no page · \(answer.status) on \(entry.path)")
        } else if !entry.speaksHTTP {
            parts.append("not HTTP")
        }
        return parts.joined(separator: " · ")
    }

    /// How long it has been up: `4 m`, `1 h`, `2 d`.
    public static func age(_ entry: PortEntry, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(entry.since))
        if seconds < 60 { return "now" }
        if seconds < 3600 { return "\(Int(seconds / 60)) m" }
        if seconds < 86400 { return "\(Int(seconds / 3600)) h" }
        return "\(Int(seconds / 86400)) d"
    }

    /// Whether Open does anything: a port that speaks HTTP (or has not been asked yet) has a page to open.
    public static func opens(_ entry: PortEntry) -> Bool { entry.speaksHTTP && entry.url != nil }
}
