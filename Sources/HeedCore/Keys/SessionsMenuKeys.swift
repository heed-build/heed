/// The menu a Group, Sort or View button opens under the sessions filter. A click opens it; the number keys pick a
/// choice while it is open, `r` turns the sort round, ⎋ closes it. `Commands.all` and `DefaultKeys.scoped` take it in.
public enum SessionsMenuKeys {
    public static let commands: [CommandSpec] = [
        .init(
            "sessions.menu",
            "open the Group, Sort, Filter or View choices in the bar at the foot of the Sessions rail (again: close them)",
            .views, arguments: "<group|sort|filter|view>"
        ),
        .init("sessions.menu.pick", "the open choices: take the numbered one", .selection, arguments: "<1-4>"),
        .init("sessions.reverse", "turn the sessions' sort order round", .views),
        .init(
            "sessions.repos.open",
            "open Browse on All checkouts, Issues & PRs: the repos button at the foot of the Sessions rail", .views
        ),
        .init(
            "sessions.worktrees.open",
            "open Browse on All checkouts, Worktrees: every worktree, grouped by repo (the worktrees button at the foot of the Sessions rail)",
            .views
        ),
    ]

    public static let scoped: [String: [(String, String)]] = [
        "sessionsmenu": [
            ("1", "sessions.menu.pick 1"), ("2", "sessions.menu.pick 2"), ("3", "sessions.menu.pick 3"),
            ("4", "sessions.menu.pick 4"), ("r", "sessions.reverse"), ("<Esc>", "overlay.close"),
        ],
    ]
}
