/// The Recall view's commands and its key scope. `Commands.all` and `DefaultKeys.scoped` take them in; `gr` opens the
/// view (`view.recall`).
public enum RecallKeys {
    public static let commands: [CommandSpec] = [
        .init("view.recall", "Recall: ask your history, and browse what heed remembered, one org at a time", .views),
        .init("recall.ask", "Recall: type a question (↩ asks, ⎋ leaves the box)", .selection),
        .init("recall.chip", "Recall: ask the answer's follow-up question n", .selection, arguments: "<n>"),
        .init("recall.follow", "Recall: ask a question as typed", .selection, arguments: "<question>"),
        .init("recall.page.next", "Recall: the next page of the sidebar", .move),
        .init("recall.page.prev", "Recall: the previous page of the sidebar", .move),
        .init(
            "recall.page", "Recall: go to a page of the sidebar", .views,
            arguments: "<ask|browse|components|decisions|gotchas|neverTackled|revisit|changed|howYouWork>"
        ),
        .init("recall.org.next", "Recall: the next org (its memory, and only its own, unless Only is off)", .move),
        .init("recall.org.prev", "Recall: the previous org", .move),
        .init(
            "recall.only", "Recall: Only this org, on or off. On, nothing from other orgs is searched; off, their "
                + "public facts are added and labelled", .selection
        ),
        .init(
            "recall.scope", "Recall: make the questions about the component in front (again: about everything)",
            .selection
        ),
        .init("recall.scope.clear", "Recall: ask about everything, not one component", .selection),
        .init("recall.component", "Recall: open a component's page", .views, arguments: "<name>"),
        .init("recall.open", "Recall: open the component or decision in front", .selection),
        .init("recall.back", "Recall: close the box, the page or the confirmation, or leave Recall", .selection),
        .init("recall.another", "Recall: another \"Remember when\"", .selection),
        .init(
            "recall.outdated", "Recall: Outdated or wrong? Remove the decision in front from memory (press again)",
            .selection
        ),
        .init(
            "recall.rename",
            "Recall: rename the component on its page (the old name stays as an alias)",
            .selection,
            arguments: "<name>"
        ),
        .init("recall.merge", "Recall: merge the component on its page into another", .selection, arguments: "<name>"),
        .init("recall.end.dropped", "Recall: a loose end that was not needed: let it go", .selection),
        .init("recall.session", "Recall: open the session behind what is in front", .selection),
        .init("recall.notes", "Recall: How you work: open the repo's How we work tab", .views),
    ]

    public static let scopes = ["recall"]

    /// i asks, ↩ opens, ⎋ goes back; ]s [s the sidebar's pages; ]o [o the org; O is Only this org; c scopes the
    /// questions to the component, x clears it; X is Outdated or wrong (twice); r renames and m merges a component;
    /// a is another Remember when; s opens the session, d lets a loose end go; w is the repo's How we work tab; 1 2 3
    /// ask a follow-up.
    public static let scoped: [String: [(String, String)]] = [
        "recall": [
            ("i", "recall.ask"), ("<CR>", "recall.open"), ("<Esc>", "recall.back"), ("]s", "recall.page.next"),
            ("[s", "recall.page.prev"), ("]o", "recall.org.next"), ("[o", "recall.org.prev"), ("O", "recall.only"),
            ("c", "recall.scope"), ("x", "recall.scope.clear"), ("X", "recall.outdated"), ("r", "recall.rename"),
            ("m", "recall.merge"), ("a", "recall.another"), ("s", "recall.session"), ("d", "recall.end.dropped"),
            ("w", "recall.notes"),
        ] + (1 ... 3).map { ("\($0)", "recall.chip \($0)") },
    ]
}
