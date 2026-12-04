/// The menu a Group, Sort or View button opens under the sessions filter. A click opens it; the number keys pick a
/// choice while it is open, `r` turns the sort round, ⎋ closes it. `Commands.all` and `DefaultKeys.scoped` take it in.
public enum SessionsMenuKeys {
    public static let commands: [CommandSpec] = [
        .init(
            "sessions.menu", "open the Group, Sort or View choices under the sessions filter (again: close them)",
            .views, arguments: "<group|sort|view>"
        ),
        .init("sessions.menu.pick", "the open choices: take the numbered one", .selection, arguments: "<1-4>"),
        .init("sessions.reverse", "turn the sessions' sort order round", .views),
    ]

    public static let scoped: [String: [(String, String)]] = [
        "sessionsmenu": [
            ("1", "sessions.menu.pick 1"), ("2", "sessions.menu.pick 2"), ("3", "sessions.menu.pick 3"),
            ("4", "sessions.menu.pick 4"), ("r", "sessions.reverse"), ("<Esc>", "overlay.close"),
        ],
    ]
}
