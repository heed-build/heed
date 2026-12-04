/// The Helpers card and its side pane: the commands, and the scope the pane's keys live in while it has them.
/// `Commands.all` and `DefaultKeys.scoped` take them in. The pane's `x` dismisses where `x` closes the session in
/// NORMAL (the pane's own keys are laid over Sessions', as the offer line's used to be); its status line says so.
public enum HelperKeys {
    public static let commands: [CommandSpec] = [
        .init(
            "helpers.loose",
            "the loose-ends helper: a pane beside the terminal that reads what is left (follow-ups, open review "
                + "threads, red CI, saved work, loose ends nobody tackled) and works through each with you; again: "
                + "close it", .views
        ),
        .init(
            "helpers.never", "the Helpers card: never show this helper in this session", .selection,
            arguments: "<second-opinions|loose-ends>"
        ),
        .init(
            "helpers.back", "the Helpers card: show a helper you hid in this session again", .selection,
            arguments: "<second-opinions|loose-ends>"
        ),
        .init("helpers.menu", "the Helpers card: its menu (never here, show again)", .selection),
        .init("side.move", "the helper's pane: the loose end below (1) or above (-1)", .move, arguments: "<1|-1>"),
        .init("side.ask", "the helper's pane: ask the agent about the loose end under the cursor", .selection),
        .init(
            "side.issue",
            "the helper's pane: open an issue for the loose end under the cursor (the page opens on GitHub"
                + "; nothing is created until you send it)", .selection
        ),
        .init("side.dismiss", "the helper's pane: dismiss the loose end under the cursor", .selection),
        .init("side.undo", "the helper's pane: take the answer to the loose end under the cursor back", .selection),
        .init("side.type", "the helper's pane: type to the helper", .selection),
        .init(
            "side.go",
            "the helper's pane: when every loose end has an answer, review what the agent will read; in the review, "
                + "send it and close the pane (it closes by itself when nothing is for the agent)", .selection
        ),
        .init(
            "side.tick",
            "the helper's pane, in the review: leave the loose end under the cursor out of the message " +
                "(or put it back)",
            .selection
        ),
        .init("side.close", "the helper's pane: back from the review, then close the pane without sending", .selection),
    ]

    public static let scopes = ["sessionsside"]

    /// j k move, a asks the agent, n opens a new issue, x dismisses, u takes an answer back, i types to the helper,
    /// ↩ goes on (the review, then Send and close), ␣ ticks in the review, ⎋ goes back and closes.
    static let side: [(String, String)] = [
        ("j", "side.move 1"), ("k", "side.move -1"), ("<Down>", "side.move 1"), ("<Up>", "side.move -1"),
        ("a", "side.ask"), ("n", "side.issue"), ("x", "side.dismiss"), ("u", "side.undo"), ("i", "side.type"),
        ("<CR>", "side.go"), ("<Space>", "side.tick"), ("<Esc>", "side.close"),
    ]

    public static let scoped: [String: [(String, String)]] = [
        "sessionsside": DefaultKeys.laid(side, over: DefaultKeys.sessions),
    ]
}
