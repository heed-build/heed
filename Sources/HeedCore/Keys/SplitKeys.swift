/// The goal's page's commands and keys: the board's cursor, a part's fold-out, your next step. The wizard's own board
/// is
/// Getting it done (`WizardKeys`). `WizardKeys` takes the commands into `Commands.all`.
public enum SplitKeys {
    public static let commands: [CommandSpec] = [
        .init(
            "page.move",
            "the goal's page: h l the part before or after in time, j k the agent below or above (without a part: the "
                + "goals)", .move, arguments: "<h|j|k|l>"
        ),
        .init("page.fold", "the goal's page: fold the part out (again: in); without a part, open the goal", .selection),
        .init("page.steer", "the goal's page: steer the running part: its live helper or worker opens", .selection),
        .init("page.pick", "the goal's page: answer your next step with option n", .selection, arguments: "<n>"),
        .init("page.answer", "the goal's page: type an answer to your next step", .selection),
    ]

    public static let scopes: [String] = []

    /// The goal's page's keys, laid over Goals' list (the page is the goal's overview): h l j k move over the board
    /// once a part is under the cursor (without one, h l j k ⎋ do what they do anyway), ↩ folds a part out, s steers
    /// it, i answers your next step.
    public static let page: [(String, String)] = [
        ("h", "page.move h"), ("l", "page.move l"), ("j", "page.move j"), ("k", "page.move k"),
        ("<CR>", "page.fold"), ("<Esc>", "page.fold in"), ("s", "page.steer"), ("i", "page.answer"),
    ]

    public static let scoped: [String: [(String, String)]] = [:]
}
