/// The status card's messages and its worktree menu: the commands, and the scopes their popovers' keys live in.
/// `Commands.all` and `DefaultKeys.scoped` take them in.
public enum StatusKeys {
    public static let commands: [CommandSpec] = [
        .init(
            "notices.log",
            "the message log: everything the status card said this session, with its source and age (again: close it)",
            .views
        ),
        .init("notices.filter", "the message log: all, errors only or warnings only", .selection),
        .init("notices.copy", "the message log: copy every message", .selection),
        .init("notices.clear", "the message log: clear it, and the counts on the status card", .selection),
        .init("notices.dismiss", "take the status card's message off it (an error stays until you do)", .selection),
        .init(
            "notices.details",
            "the message log, open on the newest failure: what happened, why, the command, its output, what to do",
            .views
        ),
        .init("notices.row", "the message log: the entry below (1) or above (-1)", .move, arguments: "<1|-1>"),
        .init("notices.toggle", "the message log: open or fold the entry under the cursor", .selection),
        .init("notices.fix", "the message log: make the fix the entry names, then run it again", .selection),
        .init("notices.retry", "the message log: run the failed work again", .selection),
        .init(
            "notices.diagnose",
            "the message log: copy the entry's diagnostics (what ran, its output, the items)",
            .selection
        ),
        .init("notices.shell", "the message log: open a shell in the entry's first item", .selection),
        .init("notices.items", "the message log: show every item under the entry, or the first few", .selection),
        .init(
            "worktree.menu",
            "the status card's worktree menu: reveal, copy the path, a shell, the editor, update, push",
            .views
        ),
        .init(
            "worktree.sync",
            "the status card's sync button: the worktree menu, on update or push (ahead, behind, changed files)",
            .views
        ),
        .init("worktree.reveal", "show the session's worktree in Finder", .selection),
        .init("worktree.copy", "copy the session's worktree path", .selection),
        .init("worktree.shell", "open a shell in the session's worktree, in a new tab", .selection),
        .init("worktree.editor", "open the session's worktree in your editor", .selection),
        .init(
            "worktree.update",
            "fast-forward the session's worktree to its upstream (asks first; a branch that has diverged is left alone)",
            .selection
        ),
        .init(
            "worktree.push", "push the session's own branch to its remote, never forced (asks first)", .selection
        ),
        .init("worktree.row", "the worktree menu: the entry below (1) or above (-1)", .move, arguments: "<1|-1>"),
        .init("worktree.run", "the worktree menu: run the entry under the cursor", .selection),
    ]

    public static let scopes = ["statuslog", "statusworktree"]

    public static let scoped: [String: [(String, String)]] = [
        // The message log (gm): ⇥ cycles All, Errors, Warnings; y copies every message, x clears; ⎋ or gm closes. j k
        // move
        // over the entries and ↩ opens one; on a failure f fixes and retries, r retries, c copies its diagnostics, s
        // opens a
        // shell in its first item, t shows all its items.
        "statuslog": [
            ("<Tab>", "notices.filter"), ("y", "notices.copy"), ("x", "notices.clear"), ("gm", "notices.log"),
            ("<Esc>", "notices.log"), ("j", "notices.row 1"), ("k", "notices.row -1"), ("<Down>", "notices.row 1"),
            ("<Up>", "notices.row -1"), ("<CR>", "notices.toggle"), ("f", "notices.fix"), ("r", "notices.retry"),
            ("c", "notices.diagnose"), ("s", "notices.shell"), ("t", "notices.items"),
        ],
        // The worktree menu (gp): j k move, ↩ runs the entry, or its own letter does.
        "statusworktree": [
            ("j", "worktree.row 1"), ("k", "worktree.row -1"), ("<Down>", "worktree.row 1"),
            ("<Up>", "worktree.row -1"), ("<CR>", "worktree.run"), ("r", "worktree.reveal"), ("y", "worktree.copy"),
            ("s", "worktree.shell"), ("e", "worktree.editor"), ("U", "worktree.update"), ("P", "worktree.push"),
            ("gp", "worktree.menu"), ("gz", "worktree.sync"), ("<Esc>", "worktree.menu"),
        ],
    ]
}
