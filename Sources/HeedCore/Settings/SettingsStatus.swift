import Foundation

/// The Settings window's status card: the mode pill, where you are, at most two hints and a position. Settings has
/// two modes of its own, NORMAL (the rows) and FILTER (the search field takes keys), and HINT while F shows the keys.
public enum SettingsStatus {
    public struct Card: Equatable, Sendable {
        public var pill: String
        public var crumb: String
        public var hints: [StatusHint]
        public var position: String
    }

    /// What the card says now. `typing`: the search field has the keyboard. `keysShown`: F revealed the keys.
    public static func card(
        page: SettingsPage, focus: SettingsRowFocus, query: String, typing: Bool, keysShown: Bool
    ) -> Card {
        let query = query.trimmingCharacters(in: .whitespaces)
        if typing {
            return Card(
                pill: "FILTER", crumb: query.isEmpty ? "Settings · search" : "Settings · search “\(query)”",
                hints: [StatusHint("↩", "open"), StatusHint("⎋", "clear")], position: focus.position
            )
        }
        var crumb = ["Settings"]
        if !query.isEmpty {
            crumb.append("search “\(query)”")
        } else {
            crumb.append(page.title)
        }
        if let row = focus.current { crumb.append(row.label) }
        if keysShown {
            return Card(
                pill: "HINT", crumb: crumb.joined(separator: " · "),
                hints: [StatusHint("F", "hide keys"), StatusHint("⎋", "close")], position: focus.position
            )
        }
        var hints: [StatusHint] = []
        if let hint = focus.current?.control.hint { hints.append(hint) }
        hints.append(StatusHint("/", "search"))
        if hints.count < StatusCard.maxHints { hints.append(StatusHint("F", "keys")) }
        return Card(
            pill: "NORMAL", crumb: crumb.joined(separator: " · "), hints: Array(hints.prefix(StatusCard.maxHints)),
            position: focus.position
        )
    }
}
