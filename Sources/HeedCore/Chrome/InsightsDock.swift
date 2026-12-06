import Foundation

/// The actions docks of Insights and Recall (boards review3 sections 4, 6 and 7): what each page offers on the thing
/// under its cursor, as named commands on the keys the keymap gives them. The dock never invents a key; a button that
/// cannot run now is locked, with the reason for its tooltip, instead of leaving.
public enum InsightsDock {
    /// `pa · merged`: the object's id when it has one, then where it stands, in the dock's tab.
    public static func tab(id: String?, word: String, detail: String? = nil) -> DockTab {
        DockTab(text: [id, word].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · "), detail: detail)
    }

    // MARK: History

    /// Reopen, New from prompt (a chat starts a new chat), PR, and Every event: a 2 by 2. PR is locked on work with
    /// none; Every event reads Fold into work while the events are unfolded.
    public static func history(isChat: Bool, hasPR: Bool, everyEvent: Bool) -> [DockAction] {
        [
            DockAction("Reopen", glyph: "arrow.clockwise", command: "history.reopen"),
            DockAction(isChat ? "New chat" : "New from prompt", glyph: "plus", command: "history.again"),
            DockAction(
                "PR", glyph: "arrow.triangle.branch", command: "open.browser",
                locked: hasPR ? nil : "This work has no PR"
            ),
            events(everyEvent: everyEvent),
        ]
    }

    /// What an event of no session offers: the events, unfolded or folded.
    public static func event(everyEvent: Bool) -> [DockAction] { [events(everyEvent: everyEvent)] }

    private static func events(everyEvent: Bool) -> DockAction {
        DockAction(everyEvent ? "Fold into work" : "Every event", glyph: "list.bullet", command: "history.events")
    }

    // MARK: Ledger

    /// Write again, Edit, Reopen and Dashboard, a 2 by 2. Write again reads Writing… while one is being written; Reopen
    /// is
    /// locked once the session is no longer in History.
    public static func ledger(writing: Bool, reopenable: Bool) -> [DockAction] {
        [
            DockAction(writing ? "Writing…" : "Write again", glyph: "arrow.clockwise", command: "ledger.summarize"),
            DockAction("Edit", glyph: "pencil", command: "ledger.edit"),
            DockAction(
                "Reopen", glyph: "arrow.counterclockwise", command: "history.reopen",
                locked: reopenable ? nil : "This session is no longer in History"
            ),
            DockAction("Dashboard", glyph: "square.grid.2x2", command: "history.ledger"),
        ]
    }

    // MARK: Recall

    /// Open session and Outdated or wrong?, a row of two. Open session is locked on a fact that came from no session;
    /// Outdated or wrong? on anything but a decision of the org that is open (another org's public fact is not yours to
    /// remove).
    public static func recall(hasSession: Bool, correctable: Bool) -> [DockAction] {
        [
            DockAction(
                "Open session", glyph: "arrow.up.forward", command: "recall.session",
                locked: hasSession ? nil : "This fact came from no session"
            ),
            DockAction(
                "Outdated or wrong?", glyph: "questionmark.circle", command: "recall.outdated",
                locked: correctable ? nil : "Only a decision of this org can be corrected"
            ),
        ]
    }

    // MARK: The other pages

    /// A Mindmap node: Open (its ledger entry), Start work here and Make a goal, one row of three. Open is locked on a
    /// node with no entry; Make a goal on a piece of work, which is already one.
    public static func mindmap(hasEntry: Bool, isWork: Bool) -> [DockAction] {
        [
            DockAction(
                "Open", glyph: "arrow.up.forward", command: "mindmap.open",
                locked: hasEntry ? nil : "Only a piece of work has a ledger entry"
            ),
            DockAction("Start work here", glyph: "play", command: "mindmap.session"),
            DockAction(
                "Make a goal", glyph: "scope", command: "mindmap.goal",
                locked: isWork ? "A piece of work is not made a goal" : nil
            ),
        ]
    }

    /// A Standup report: copy the answer, copy the report, keep to one question, write one now. A 2 by 2.
    public static func standup() -> [DockAction] {
        [
            DockAction("Copy answer", glyph: "doc.on.doc", command: "standup.copy"),
            DockAction("Copy report", glyph: "doc.on.doc.fill", command: "standup.copy.all"),
            DockAction("One question", glyph: "questionmark.circle", command: "standup.question"),
            DockAction("Write now", glyph: "square.and.pencil", command: "standup.run"),
        ]
    }

    /// An Audit action: its session, the thing on GitHub and the grants, one row of three. Export has no key, so it
    /// stays a hint on the page. Each is locked when the action has none of it.
    public static func audit(hasSession: Bool, hasURL: Bool) -> [DockAction] {
        [
            DockAction(
                "Open session", glyph: "arrow.up.forward", command: "audit.session",
                locked: hasSession ? nil : "No session did this"
            ),
            DockAction(
                "On GitHub", glyph: "arrow.up.right.square", command: "open.browser",
                locked: hasURL ? nil : "This action has no page on GitHub"
            ),
            DockAction("Grants", glyph: "key", command: "audit.grants"),
        ]
    }

    /// An Audit grant: Actions switches back to the actions, and Revoke, when it can be taken back, is its own row
    /// under the hairline.
    public static func grant(canRevoke: Bool, failedBefore: Bool) -> [DockAction] {
        var out = [DockAction("Actions", glyph: "list.bullet", command: "audit.grants")]
        if canRevoke {
            out.append(DockAction(
                failedBefore ? "Try again" : "Revoke", glyph: "trash", command: "audit.revoke", destructive: true
            ))
        }
        return out
    }

    /// A call: copy its command, or keep to its caller's calls. A row of two.
    public static func call() -> [DockAction] {
        [
            DockAction("Copy command", glyph: "doc.on.doc", command: "log.copy"),
            DockAction("Only this caller", glyph: "person.crop.circle", command: "log.caller"),
        ]
    }
}
