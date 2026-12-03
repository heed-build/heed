import Foundation

/// What the Settings sidebar marks: a quiet amber dot and a count on a page (and its group, while folded) that has
/// settings still worth deciding (the gaps Configure… lists) or values config.toml has that heed refused. Changed
/// settings are not marked here: a changed row says so itself, and Only modified lists the pages that hold one.
public struct SettingsMarks: Equatable, Sendable {
    private var gapCounts: [SettingsPage: Int] = [:]
    private var problemCounts: [SettingsPage: Int] = [:]

    public init() {}

    /// `gaps` are the entries `SettingsCatalog.gaps` returns (nothing already decided); `counts` carry the refused
    /// values per page.
    public init(gaps: [SettingsEntry], counts: SettingsCounts) {
        for entry in gaps {
            gapCounts[entry.page, default: 0] += 1
        }
        for page in SettingsPage.allCases {
            let refused = counts.problems(.page(page))
            if refused > 0 { problemCounts[page] = refused }
        }
    }

    public func gaps(_ page: SettingsPage) -> Int { gapCounts[page] ?? 0 }

    public func problems(_ page: SettingsPage) -> Int { problemCounts[page] ?? 0 }

    /// The number beside the dot: gaps and refused values together.
    public func count(_ page: SettingsPage) -> Int { gaps(page) + problems(page) }

    public func count(_ group: SettingsGroup) -> Int { group.pages.reduce(0) { $0 + count($1) } }

    /// Whether the page draws the dot: only where there is something to look at.
    public func showsDot(_ page: SettingsPage) -> Bool { count(page) > 0 }

    /// The dot turns red where config.toml has a value heed refused.
    public func isProblem(_ page: SettingsPage) -> Bool { problems(page) > 0 }
}

public extension SettingsPage {
    /// Where a setting is, as search and the status card say it: `Heed › General › Sessions`. The group, the page and
    /// the section, a part that repeats the one before it (`Agents › Agents`) said once.
    func path(section: String? = nil) -> [String] {
        [group.title, title, section ?? ""].reduce(into: [String]()) { parts, part in
            if !part.isEmpty, parts.last != part { parts.append(part) }
        }
    }
}
