/// Settings' commands and key scope. `Commands.all` and `DefaultKeys.scoped` take them in; Settings is a view of the
/// main window (the cog in its title bar), which reads its keys from the `settings` scope while it shows, and every
/// key runs a command through `AppModel.perform` as any other does.
public enum SettingsKeys {
    public static let commands: [CommandSpec] = [
        .init(
            "settings.row",
            "Settings: the ring moves to the row below (1) or above (-1)",
            .move,
            arguments: "<1|-1>"
        ),
        .init(
            "settings.row.edge",
            "Settings: the ring moves to the first (first) or last (last) row",
            .move,
            arguments: "<first|last>"
        ),
        .init(
            "settings.change",
            "Settings: on the row with the ring, the next (1) or previous (-1) choice, or one step of a number",
            .selection, arguments: "<1|-1>"
        ),
        .init(
            "settings.toggle", "Settings: on the row with the ring, switch it, or take a choice's next option",
            .selection
        ),
        .init("settings.search", "Settings: type in the search field (FILTER); what it holds stays", .views),
        .init("settings.keys", "Settings: show the keys, or hide them again", .views),
        .init(
            "settings.close",
            "Settings: clear the search, or else close Settings and go back to the view you were in",
            .views
        ),
    ]

    public static let scopes = ["settings"]

    /// j k move between rows, h l change the choice or number, ⏎ and space toggle, / searches, F shows keys, ⎋ closes
    /// (or leaves the search), gg and G go to the ends.
    public static let scoped: [String: [(String, String)]] = [
        "settings": [
            ("j", "settings.row 1"), ("k", "settings.row -1"), ("gg", "settings.row.edge first"),
            ("G", "settings.row.edge last"), ("h", "settings.change -1"), ("l", "settings.change 1"),
            ("<CR>", "settings.toggle"), ("<Space>", "settings.toggle"), ("/", "settings.search"), (
                "<D-f>",
                "settings.search"
            ),
            ("F", "settings.keys"), ("<Esc>", "settings.close"),
        ],
    ]
}
