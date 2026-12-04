/// The two popovers a session's row opens from its second line: its open PRs and its other repos (boards
/// `row-pr-popovers` and `repos-pop-states`). `Commands.all` and `DefaultKeys.scoped` take them in. They are `zP` and
/// `zB` because `zp` and `zr` already pause and retry the pilot.
public enum GlanceKeys {
    public static let commands: [CommandSpec] = [
        .init(
            "glance.pulls",
            "the session's open PRs from its row: a row each with its checks and comments", .views
        ),
        .init(
            "glance.repos",
            "the session's other repos from its row: the prompt it was given and each repo's state (again: close it)",
            .views
        ),
        .init(
            "rowcard.show",
            "the focused session row's card: what it is doing, summary, prompt, repos and PRs", .views
        ),
        .init("glance.down", "a row's popover: the row below", .move),
        .init("glance.up", "a row's popover: the row above", .move),
        .init(
            "glance.open",
            "a row's popover: open the PR under the cursor, or the repo's checkout in Browse",
            .selection
        ),
        .init("glance.chip", "a row's popover: the next state chip", .selection),
        .init("glance.act", "the PRs popover: Make it green or Get it merged on the PR under the cursor", .selection),
        .init("glance.browse", "a row's popover: the PR's or the repo's page in Browse", .selection),
        .init("glance.filter", "the repos popover: type a filter", .selection),
    ]

    public static let scopes = ["glancepulls", "glancerepos"]

    public static let scoped: [String: [(String, String)]] = [
        // The PRs popover (zP): j k move, ↩ reads the PR, a acts on it, c the state chip, b Browse.
        "glancepulls": [
            ("j", "glance.down"), ("k", "glance.up"), ("<Down>", "glance.down"), ("<Up>", "glance.up"),
            ("<CR>", "glance.open"), ("a", "glance.act"), ("c", "glance.chip"), ("b", "glance.browse"),
            ("zP", "glance.pulls"), ("<Esc>", "overlay.close"),
        ],
        // The repos popover (zB): j k move, ↩ and b open the repo in Browse, c the state chip, / filters.
        "glancerepos": [
            ("j", "glance.down"), ("k", "glance.up"), ("<Down>", "glance.down"), ("<Up>", "glance.up"),
            ("<CR>", "glance.open"), ("c", "glance.chip"), ("b", "glance.browse"), ("/", "glance.filter"),
            ("zB", "glance.repos"), ("<Esc>", "overlay.close"),
        ],
    ]
}
