/// The macOS menu bar, for the mouse: every command heed has, under File, Session, View, PR, Go, Window and Help, each
/// with its key drawn beside it as text (as the right-click menus do). It registers no key equivalents of its own:
/// heed's keys are sequences the mode engine reads, and a menu that claimed `o` or `gd` would take them from terminals.
///
/// Built from plain facts about where you are, like the right-click menus, and from those menus themselves: an item a
/// session's or a PR's right-click menu offers is enabled, checked and targeted here exactly as it is there, so the two
/// can not disagree on what can run now. Everything else is enabled by the view or overlay it acts in.
public enum MenuBar {
    /// Where you are when the menu bar opens.
    public struct Facts: Sendable {
        /// The selected session, as its right-click menu sees it; nil with none.
        public var session: ContextMenus.SessionFacts?
        /// The PR in front: the one open in the diff or the reader, or the PRs or Watch row under the cursor.
        public var pull: ContextMenus.PullFacts?
        /// The view you are on (`sessions`, `history`…).
        public var view = "sessions"
        /// What keys read now: the view's name, or `diff`, `pr` or `issue` while an overlay or the reader is open.
        public var scope = "sessions"
        /// The pinned sessions' titles, in `pin.jump` order.
        public var pinned: [String] = []
        /// The selected session's tabs, and the panes in its open tab.
        public var tabs = 0
        public var panes = 0
        public var zoomed = false
        /// The session has a plan, and whether its pane is open.
        public var hasPlan = false
        public var planShown = false
        /// The view has a filter typed.
        public var filtered = false
        public var sidebarShown = true
        public var sidebarTitles = false
        public var sessionRowsDense = false
        public var inspectorShown = true
        /// Zen: the window is docked, pinned, and its chrome quiet; the terminal's text step.
        public var zenDocked = false
        public var windowPinned = false
        public var zenQuiet = false
        /// The tutor is running (its steps can be gone back, skipped or left).
        public var tutor = false
        /// Hunch: a checkpoint is downloading; the configured one is downloaded.
        public var hunchDownloading = false
        public var hunchReady = false

        public init() {}
    }

    public struct Menu: Equatable, Sendable {
        public let title: String
        public let entries: [MenuEntry]

        public init(_ title: String, _ entries: [MenuEntry]) {
            self.title = title
            self.entries = entries
        }

        /// Its items, those in submenus too.
        public var items: [MenuItem] {
            entries.flatMap { entry -> [MenuItem] in
                switch entry {
                case let .item(item): [item]
                case let .submenu(_, items): items
                case .header, .separator: []
                }
            }
        }
    }

    /// The docs, for Help's last item (a link, not a command).
    public static let docsURL = "https://heed.build/getting-started/"

    /// Commands the menu bar leaves out, and why. Every other command is in some menu (a test holds it to that).
    public static let unlisted: [String: String] = [
        "sessions.menu": "a click on the Group, Sort or View button under the filter, or `:sessions.menu sort`",
        "session.go": "typed on the `:` line (`:go ka`); F then the id does the same",
        "diff.scope": "a click on the Changes modal's scope bar; Next scope and Previous scope are the menu's",
        "diff.back": "the Files control above a file's diff in a narrow window; ⎋ does the same",
        "diff.source": "a click on a line of the Changes modal's scope menu; Next source is the menu's",
        "diff.threads": "the comment glyph on a pull request card, and go on a PR row; the menu has Next review thread",
        "diff.note.edit": "the Edit button on a note's card in the Changes modal",
        "diff.note.remove": "the Remove button on a note's card in the Changes modal",
        "notes.add": "the buttons and switches of How we work, and their keys in it",
        "notes.edit": "the buttons and switches of How we work, and their keys in it",
        "notes.toggle": "the buttons and switches of How we work, and their keys in it",
        "notes.addnow": "the buttons and switches of How we work, and their keys in it",
        "notes.remove": "the buttons and switches of How we work, and their keys in it",
        "notes.more": "the buttons and switches of How we work, and their keys in it",
        "notes.fewer": "the buttons and switches of How we work, and their keys in it",
        "notes.auto": "the buttons and switches of How we work, and their keys in it",
        "notes.card.ok": "the buttons and switches of How we work, and their keys in it",
        "notes.card.edit": "the buttons and switches of How we work, and their keys in it",
        "notes.card.undo": "the buttons and switches of How we work, and their keys in it",
        "notes.card.dismiss": "the buttons and switches of How we work, and their keys in it",
        "undoes.ok": "the glyph buttons of the Undoes a decision call-out in the right rail, and their keys",
        "undoes.restore": "the glyph buttons of the Undoes a decision call-out in the right rail, and their keys",
        "undoes.replace": "the glyph buttons of the Undoes a decision call-out in the right rail, and their keys",
        "undoes.notrelated": "the glyph buttons of the Undoes a decision call-out in the right rail, and their keys",
        "undoes.open": "the glyph buttons of the Undoes a decision call-out in the right rail, and their keys",
        "undoes.dismiss": "the glyph buttons of the Undoes a decision call-out in the right rail, and their keys",
        "notes.sheet.done": "the buttons and switches of How we work, and their keys in it",
        "notes.sheet.edit": "the buttons and switches of How we work, and their keys in it",
        "notes.sheet.every": "the buttons and switches of How we work, and their keys in it",
        "notes.sheet.claude": "the buttons and switches of How we work, and their keys in it",
        "notes.sheet.repos": "the buttons and switches of How we work, and their keys in it",
        "notes.sheet.repo": "the buttons and switches of How we work, and their keys in it",
        "notes.sheet.remove": "the buttons and switches of How we work, and their keys in it",
        "browse.reader.down": "scrolling Browse's reader: the mouse scrolls it",
        "browse.reader.up": "scrolling Browse's reader: the mouse scrolls it",
        "browse.read": "the card's read button in Browse's reader, and its key in Browse",
        "browse.fix": "the Fix button in Browse's reader, and its key in Browse",
        "browse.implement": "the Implement button in Browse's reader, and its key in Browse",
        "browse.chat": "the Chat button in Browse's reader, and its key in Browse",
        "browse.review": "the Review button in Browse's reader, and its key in Browse",
        "browse.tell": "the line under the buttons in Browse's reader, and its key in Browse",
        "browse.agents": "the “N with an agent” toggle at the right of Browse's count, and its key in Browse",
        "browse.from.sessions": "the “N from sessions” toggle at the right of Browse's count, and its key in Browse",
        "browse.from.goals": "the “N in goals” toggle at the right of Browse's count, and its key in Browse",
        "browse.run.close": "the run's Close button in Browse's reader, and esc in Browse",
        "browse.run.keep": "the run's Keep as a session button in Browse's reader, and its key in Browse",
        "browse.run.steer": "the run's steer line in Browse's reader, and its key in Browse",
        "browse.run.review.post": "the drafted review's Post button in Browse's reader: a review is public, so it has no menu item",
        "browse.run.review.edit": "the drafted review's Edit button in Browse's reader",
        "browse.run.review.discard": "the drafted review's Discard button in Browse's reader",
        "browse.clone.go": "the clone card's first button in Browse's reader, and ↩ on it",
        "browse.clone.only": "the clone card's Just clone button in Browse's reader",
        "browse.clone.folder": "the clone card's change link in Browse's reader",
        "asks.leave": "a click on a session goes back to it, as ⎋ does",
        "asks.none": "a key that does nothing while an ask is chosen",
        "helper.watch": "the helper line at the foot of the session's panes, and the helper's row under the session",
        "helper.takeover": "the session's helper line, and each row of its list, has Take it over",
        "notices.log": "the status card's counts open it by click",
        "notices.filter": "the message log's own tabs take clicks",
        "notices.copy": "the message log's Copy all",
        "notices.clear": "the message log's Clear",
        "notices.dismiss": "a click on the status card's message, or ⎋",
        "notices.details": "the Details link on the status card's failure",
        "notices.row": "a click on an entry of the message log",
        "notices.toggle": "a click on an entry of the message log",
        "notices.fix": "the Fix and retry all button of a failure in the message log",
        "notices.retry": "the Retry button of a failure in the message log",
        "notices.diagnose": "the Copy diagnostics button of a failure in the message log",
        "notices.shell": "the shell button of an item under a failure in the message log",
        "notices.items": "the items link of a failure in the message log",
        "worktree.menu": "the status card's worktree button opens it by click",
        "worktree.sync": "the status card's sync button opens the worktree menu by click",
        "worktree.reveal": "a row of the worktree menu",
        "worktree.copy": "a row of the worktree menu",
        "worktree.shell": "a row of the worktree menu",
        "worktree.editor": "a row of the worktree menu",
        "worktree.update": "a row of the worktree menu, behind a confirmation",
        "worktree.push": "a row of the worktree menu, behind a confirmation",
        "worktree.row": "a menu's own row moving: its rows take clicks",
        "worktree.run": "a click on the menu's row does it",
        "helper.menu.next": "a menu's own row moving: its rows take clicks",
        "helper.menu.prev": "a menu's own row moving: its rows take clicks",
        "helper.menu.pick": "a click on the menu's row does it",
        "helper.menu.close": "a click outside, or the menu's Close",
        "helper.dismiss": "the ✕ on the session's helper line",
        "helper.steer": "the helper's steer box, a click away in its split",
        "helper.pause": "the helper's split has Pause",
        "helper.stop": "the helper's split has Stop",
        "helper.zoom": "the helper's split has Zoom",
        "helper.close": "the helper's split: ⎋ or Hide it on the session's helper line",
        "helper.allow": "the permission card in the helper's split has Allow",
        "helper.allow.always": "the permission card in the helper's split has Always",
        "helper.deny": "the permission card in the helper's split has Deny",
        "helper.push": "the helper's close-out has Push and reply",
        "helper.push.only": "the helper's close-out has Push only",
        "helper.throwaway": "the helper's close-out has Throw away",
        "helper.diff": "the helper's close-out has See the diff",
        "helper.tile.next": "moving between Now's helper tiles: the mouse clicks a tile",
        "helper.tile.prev": "moving between Now's helper tiles: the mouse clicks a tile",
        "approvals.next": "the approvals modal's own keys (gy), and its buttons",
        "approvals.prev": "the approvals modal's own keys (gy), and its buttons",
        "approvals.allow": "the approvals modal's own keys (gy), and its buttons",
        "approvals.deny": "the approvals modal's own keys (gy), and its buttons",
        "approvals.deny.reason": "the approvals modal's own keys (gy), and its buttons",
        "approvals.always": "the approvals modal's own keys (gy), and its buttons",
        "approvals.allow.all": "the approvals modal's own keys (gy), and its buttons",
        "approvals.deny.all": "the approvals modal's own keys (gy), and its buttons",
        "approvals.allow.read": "the approvals modal's own keys (gy), and its buttons",
        "approvals.session": "the approvals modal's own keys (gy), and its buttons",
        "inspector.tackle": "the inspector's loose ends run it from their own right-click menu",
        "inspector.resolve": "the inspector's loose ends run it from their own right-click menu",
        "inspector.copy": "the inspector's worktree line runs it from its right-click menu (a click copies too)",
        "row.next": "moving the cursor: the mouse clicks rows and scrolls",
        "row.prev": "moving the cursor: the mouse clicks rows and scrolls",
        "row.first": "moving the cursor: the mouse clicks rows and scrolls",
        "row.last": "moving the cursor: the mouse clicks rows and scrolls",
        "lead.jump": "the header's N need you chip runs it: a click, and the card is the way",
        "rail.agent": "the rail's agent tiles: a click shows or hides one agent's parts",
        "rail.fold": "the rail's section headers: a click folds or opens one",
        "board.pick": "a click on a part in the rail or on the Board highlights it; h l j k move there",
        "lead.updates": "the Lead page's header: a click on card or prose picks how updates read",
        "item.expand": "a click on a plan item on the Plan page opens it in place",
        "item.edit": "an open plan item's Change button runs it: a click, and the description is typed over",
        "worker.open": "a click on a Working-on row opens the part's worker beside the rail; a click again closes it",
        "toolchain.trust": "the getting-ready card's own keys and buttons, in the session's pane",
        "toolchain.start": "the getting-ready card's own keys and buttons, in the session's pane",
        "toolchain.skip": "the getting-ready card's own keys and buttons, in the session's pane",
        "toolchain.retry": "the getting-ready card's own keys and buttons, in the session's pane",
        "toolchain.runanyway": "the getting-ready card's own keys and buttons, in the session's pane",
        "toolchain.output": "the getting-ready card's own keys and buttons, in the session's pane",
        "toolchain.dismiss": "the getting-ready card's own keys and buttons, in the session's pane",
        "toolchain.folder": "the getting-ready card's own keys and buttons, in the session's pane",
        "toolchain.cancel": "the getting-ready card's own keys and buttons, in the session's pane",
        "goal.promote.go": "the Make it a goal popover's own keys (gP), and its buttons",
        "agent.resume.dismiss": "the banner's own Dismiss and its key (gq); the banner is the menu's reason to exist",
        "goal.promote.skip": "the Make it a goal popover's own keys (gP) while it waits for a handoff, and its button",
        "goal.promote.dismiss": "the Make it a goal popover's own keys (gP), and its ✕",
        "row.halfpage.down": "moving the cursor: the mouse clicks rows and scrolls",
        "browse.open": "↩ on a row: the row's own key, which the mouse does by clicking it",
        "row.halfpage.up": "moving the cursor: the mouse clicks rows and scrolls",
        "group.next": "moving the cursor: the mouse clicks rows and scrolls",
        "group.prev": "moving the cursor: the mouse clicks rows and scrolls",
        "select.toggle": "picks the row under the cursor; the menu bar has no row of its own",
        "view": "each view has its own item (view.sessions, view.browse…)",
        "overlay.close": "⎋ closes what is open",
        "mode.normal": "⎋, or a click outside the terminal, leaves INSERT",
        "command.submit": "a key of the command line itself",
        "command.complete": "a key of the command line itself",
        "command.complete.prev": "a key of the command line itself",
        "pilot.reviewers.trust": "the suggestion's trust hint under a PR's merge rules in Now",
        "pilot.reviewers.dismiss": "the suggestion's dismiss hint under a PR's merge rules in Now",
        "pilot.green.settings": "the quick settings on the PR card's Make it green caret",
        "pilot.merge.settings": "the quick settings on the PR card's Get it merged caret",
        "feedback.mode": "pilot.green's former name; PR has Get it green",
        "feedback.watch": "pilot.watch's former name; PR has Watch",
        "app.quit": "the app menu's Quit Heed (⌘Q)",
        "settings.open": "the app menu's Settings… (⌘,), and the cog at the right of the title bar",
        "settings.advanced": "Settings' Show advanced switch, at the foot of its tree",
        "settings.modified": "Settings' Only modified switch, at the foot of its tree",
        "settings.find": "Settings' search field, at the top of its tree (⌘F there)",
        "settings.configure": "the app menu's Configure…, under Settings…, and the button at the top of Settings' tree",
        "update.check": "the app menu's Check for Updates…",
        "app.activate": "brings the window forward, which clicking the menu bar has already done",
        "swarm.host": "the new swarm form's Where chips, which only that form shows",
        "view.history": "view.insights' former name; View has Insights",
        // Recall's own keys act on its page; its sidebar, buttons and chips take a click.
        "recall.ask": "Recall's ask box: a click on it",
        "recall.chip": "the follow-up chips under an answer: a click",
        "recall.follow": "a follow-up or a suggested question: a click",
        "recall.page.next": "Recall's sidebar: a click on a page",
        "recall.page.prev": "Recall's sidebar: a click on a page",
        "recall.page": "Recall's sidebar: a click on a page",
        "recall.org.next": "Recall's org switcher: a click on the org",
        "recall.org.prev": "Recall's org switcher: a click on the org",
        "recall.only": "the Only <org> switch in Recall's ask box",
        "recall.scope": "the component token in Recall's ask box, and Ask about this on a component's page",
        "recall.scope.clear": "the component token's ×",
        "recall.component": "a component's name in Recall: a click",
        "recall.open": "a row in Recall: a click",
        "recall.back": "Recall's ⎋",
        "recall.another": "Another, on Remember when",
        "recall.outdated": "Outdated or wrong? on a decision or an answer",
        "recall.rename": "Rename or merge, on a component's page",
        "recall.merge": "Rename or merge, on a component's page",
        "recall.end.dropped": "Not needed, on a loose end",
        "recall.session": "Open session, on a loose end or a decision",
        "recall.notes": "How you work's link to the repo's How we work tab",
        "view.watch": "view.autopilot's former name; View has Autopilot",
        "autopilot.move": "moving Autopilot's cursor: the mouse clicks a card or a cell",
        "view.dashboard": "where Insights opens: View › Insights",
        "log.see": "a jump from a failure (Browse's \"See the call\"), or typed",
        "view.timeline": "the timeline is History with every event: In Insights has History: every event",
        "history.timeline": "the timeline's former key; In Insights has History: every event",
        // The new-goal wizard's own keys act on the stage that shows: its buttons and the status bar's hints offer
        // them.
        "wizard.leave": "the wizard's ⎋; the chevron flow's stages are clickable",
        "wizard.next": "the prompt's Continue and Start anyway buttons, and Getting it done's Get it done",
        "wizard.keep": "the prompt's Keep planning button",
        "wizard.step": "a click on a reached stage in the chevron flow",
        "wizard.row": "moving the wizard's cursor: the mouse clicks a plan item or a done-when line",
        "wizard.pick": "a click on the planner's option, or on a replacement",
        "wizard.answer": "a click in the planner's input",
        "wizard.expand": "a click on a plan item",
        "wizard.raw": "the Read the full plan button",
        "wizard.invite": "the Invite button beside Reviewers",
        "wizard.invite.pick": "a click on a reviewer in the picker",
        "wizard.add": "the Add a line button",
        "wizard.edit": "a click on a done-when line",
        "wizard.remove": "the line's remove button",
        "wizard.use": "the Use button beside the replacements",
        "wizard.handoff.edit": "the Plan stage's own key (e), and the handoff card's hint",
        "wizard.define": "the Define it button on a line nothing checks",
        "go.row": "moving Getting it done's cursor: the mouse drags a slider",
        "go.pick": "a click on a slider's notch",
        "go.step": "a drag on a slider, or the GitHub switch",
        "go.part": "a click on a part of the board",
        "go.pin": "a click on an agent who could do the selected part",
        "go.unpin": "the selected part's unpin",
        "go.tracker": "the tracker repo field",
        "go.sub": "the sub-issues choice under Track on GitHub",
        "go.lead": "the lead suggestion's Take it",
        "go.start": "the Get it done button",
        "go.save": "the launch bar's Save for later",
        "tldr.copy": "the TL;DR's Copy as markdown",
        "tldr.act": "the TL;DR's first open point's action, and the button for it",
        "goals.group": "the list's Group cell",
        "goals.sort": "the list's Sort cell",
        "goals.show": "the list's Filter cell",
        "goals.rows": "the list's quiet and dense cell",
        "goals.fold": "a click on a group's header in the list",
        // The goal's page acts on the part under the board's cursor: its fold-out's buttons, the board's clicks, and
        // the status bar's hints offer them.
        "page.move": "moving the goal's page's cursor: a click on a part",
        "page.fold": "a click on a part of the goal's page",
        "page.steer": "the fold-out's Steer button",
        "page.pick": "a click on your next step's option",
        "page.answer": "your next step's answer button",
        // Settings' own keys, while it shows in the main window: every row, field and switch takes a click.
        "settings.row": "Settings' keys: a click on a row",
        "settings.row.edge": "Settings' keys: a click on a row",
        "settings.change": "Settings' keys: a click on the row's control",
        "settings.toggle": "Settings' keys: a click on the row's switch",
        "settings.search": "Settings' search field, across the top of the view, or ⌘F there",
        "settings.keys": "F in Settings",
        "settings.close": "the cog in the title bar, which goes back to the view you were in",
        // Settings › Personas lives in Settings, whose own page, rows, buttons and switches offer these.
        "personas.open": "Settings › Personas in Settings' tree",
        "personas.move": "a click on a persona, or on a proposal",
        "personas.toggle": "the switch on each persona's row",
        "personas.try": "the Try it on a PR button",
        "personas.edit": "the Edit button",
        "personas.share": "the Share button",
        "personas.join": "the switches under Joins",
        "personas.add": "the Add a persona button",
        "personas.pick": "a click on a proposal",
        "personas.read": "Add a persona reads on its own as it opens",
        "personas.repo": "a click on a repo under Look at",
        "personas.describe": "a click in the Or describe one field",
        "personas.overlap": "the overlap's sharpen and keep both buttons",
        "personas.drafted": "the Add as drafted button",
        "personas.define": "the Define with an agent button",
        "personas.answer": "a click in the defining conversation's answer field",
        "personas.option": "a click on the agent's option",
        "personas.next": "the Next button",
        "personas.save": "the Save persona button",
        "personas.sessions": "the Library and In sessions tabs at the top of Settings › Personas",
        "personas.signal": "a click on a milestone in Settings › Personas › In sessions",
        "personas.signal.toggle": "the switch on each milestone in Settings › Personas › In sessions",
        "helpers.loose": "the Loose ends row's Tackle button in the Helpers card",
        "helpers.never": "the Helpers card's menu: Never here",
        "helpers.back": "the Helpers card's menu: Show it again",
        "helpers.menu": "the ⋯ in the Helpers card",
        "side.move": "a click on a loose end in the helper's pane",
        "side.ask": "the Ask the agent button under a loose end",
        "side.issue": "the Open an issue button under a loose end",
        "side.dismiss": "the Dismiss button under a loose end",
        "side.undo": "a click on a loose end's answer takes it back",
        "side.type": "a click in the helper's field",
        "side.go": "the pane's Review what to send, Send and close and Close buttons",
        "side.tick": "the tick beside each loose end in the review",
        "side.close": "the pane's close button and Back to the talk",
        "panel.notnow": "the Second opinions row of the Helpers card is not offering a look now",
        "panel.never": "the Helpers card's menu has Never here for Second opinions",
        "panel.open": "a click on a persona in the panel's popover (gL) reads its full reasoning",
        "panel.send": "the panel's popover (gL) has Send this one and Send all",
        "panel.talk": "the panel's popover (gL) has Talk to one",
        "panel.say": "a click in the chat's field, talking to one persona",
        "panel.dismiss": "the panel's popover (gL) has Dismiss",
        "panel.close": "a click outside the panel's popover, or gL again",
        "panel.row": "a click on a persona in the panel's popover",
        "panel.pr": "a held PR's popover (gL) has Let it open, Send the concern first and Hold the PR",
        "personas.close": "the Close button",
    ]

    /// An item whose command needs words the menu cannot know (`pr.track <url>`): it opens the command line with the
    /// command typed instead of running it.
    public static func asks(_ item: MenuItem) -> Bool {
        guard item.command.arguments.isEmpty, let arguments = Commands.spec(item.command.name)?.arguments else {
            return false
        }
        return arguments.hasPrefix("<")
    }

    public static func menus(_ facts: Facts) -> [Menu] {
        let builder = Builder(facts)
        return [
            builder.file(), builder.session(), builder.view(), builder.pr(), builder.go(), builder.window(),
            builder.help(),
        ]
    }

    private struct Builder {
        let facts: Facts
        /// What the right-click menus of the selected session and of the PR in front offer, their submenus too.
        let sessionOffers: [MenuItem]
        let pullOffers: [MenuItem]

        init(_ facts: Facts) {
            self.facts = facts
            sessionOffers = facts.session.map { Menu("", ContextMenus.session($0)).items } ?? []
            pullOffers = facts.pull.map { Menu("", ContextMenus.pull($0)).items } ?? []
        }

        var hasSession: Bool { facts.session != nil }
        var hasRepo: Bool { facts.session.map { !$0.chat } ?? false }
        var sessionTarget: CommandTarget? { facts.session.map { .session($0.id) } }
        var pullTarget: CommandTarget? { facts.pull.map { .pull($0.ref) } ?? sessionTarget }
        /// The PR in front is open, or the session has an open PR.
        var openPull: Bool { facts.pull.map(\.open) ?? (hasRepo && (facts.session?.openPulls ?? 0) > 0) }
        var anyPull: Bool { facts.pull != nil || hasRepo && (facts.session?.pulls ?? 0) > 0 }
        var historyViews: Set<String> { [
            "history",
            "ledger",
            "dashboard",
            "mindmap",
            "standup",
            "telemetry",
            "audit",
            "log",
        ] }

        func item(
            _ title: String, _ name: String, _ arguments: [String] = [], enabled: Bool = true, checked: Bool = false,
            target: CommandTarget? = nil
        ) -> MenuEntry {
            .item(MenuItem(
                title, CommandInvocation(name: name, arguments: arguments, target: target), enabled: enabled,
                checked: checked
            ))
        }

        /// As the session's right-click menu has it; otherwise on the session, enabled when `otherwise` says so.
        func session(_ title: String, _ name: String, otherwise: Bool = false, checked: Bool? = nil) -> MenuEntry {
            offered(title, name, in: sessionOffers, target: sessionTarget, otherwise: otherwise, checked: checked)
        }

        /// As the session's right-click menu has it, title included: a greyed item says why in its text.
        func offeredTitle(_ title: String, _ name: String) -> MenuEntry {
            guard let offer = sessionOffers.first(where: { $0.command.name == name }) else {
                return item(title, name, enabled: false, target: sessionTarget)
            }
            return .item(offer)
        }

        /// As the right-click menu of the PR in front has it, or else the session's (which acts on all its PRs).
        func pull(_ title: String, _ name: String, otherwise: Bool = false) -> MenuEntry {
            offered(title, name, in: pullOffers + sessionOffers, target: pullTarget, otherwise: otherwise)
        }

        private func offered(
            _ title: String, _ name: String, in offers: [MenuItem], target: CommandTarget?, otherwise: Bool,
            checked: Bool? = nil
        ) -> MenuEntry {
            if let offer = offers.first(where: { $0.command.name == name && $0.command.arguments.isEmpty }) {
                return .item(MenuItem(title, offer.command, enabled: offer.enabled, checked: checked ?? offer.checked))
            }
            return item(title, name, enabled: otherwise, checked: checked ?? false, target: target)
        }

        /// Items for one view or overlay: enabled only there, acting on its cursor as the keys do.
        func scoped(_ title: String, _ items: [(String, String)], in scopes: Set<String>) -> MenuEntry {
            let here = scopes.contains(facts.scope) || scopes.contains(facts.view)
            return .submenu(title, items.map { MenuItem($0.0, CommandInvocation(name: $0.1), enabled: here) })
        }

        /// `scoped`, for commands with arguments (`swarm.task.move 1`).
        func scopedInvocations(_ title: String, _ items: [(String, String)], in scopes: Set<String>) -> MenuEntry {
            let here = scopes.contains(facts.scope)
            return .submenu(title, items.map { MenuItem($0.0, CommandInvocation(parsing: $0.1), enabled: here) })
        }

        func file() -> Menu {
            Menu("File", [
                item("Start work…", "work.start"),
                item("Start work in the floating panel…", "work.start.panel"),
                item("New chat…", "chat.new"),
                .separator,
                item("Import a worktree…", "session.import"),
                item("Import a worktree by path…", "session.import.path"),
                item("Import an agent session…", "session.import.agent"),
                item("Add or clone a repo…", "repo.add"),
                item("Show the repo in Finder", "repo.reveal"),
                .separator,
                item("Resume where you left off…", "resume"),
                item("While you were away…", "summary"),
                .separator,
                item("Sync GitHub now", "github.sync"),
                item("Refresh every tracked PR and issue", "refresh.pulls"),
                item("Rescan the repo roots", "repo.scan"),
                item("Clean up worktrees…", "cleanup.run"),
                item("Cleanup settings…", "cleanup.rules"),
                .separator,
                item("Edit config.toml", "config.edit"),
                item("Find git and gh again", "tools.detect"),
            ])
        }

        func session() -> Menu {
            let agents = facts.session?.handoffAgents ?? []
            let handoff: MenuEntry = agents.isEmpty
                ? item("Hand off to…", "agent.switch", enabled: false, target: sessionTarget)
                : .submenu("Hand off to…", ContextMenus.handoffItems(agents, target: sessionTarget ?? .session("")))
            return Menu("Session", [
                session("Type into its agent", "session.agent"),
                offeredTitle("Resume its agent", "agent.resume"),
                offeredTitle("Copy resume command", "agent.resume.copy"),
                offeredTitle("Start its agent fresh", "agent.fresh"),
                session("Restart to reconnect", "session.reconnect"),
                item("Type into the focused pane", "mode.insert", enabled: facts.panes > 0),
                .separator,
                session("Pin", "session.pin", checked: facts.session?.pinned ?? false),
                session("Park", "session.park", checked: facts.session?.parked ?? false),
                session("Rename…", "session.rename"),
                session("Let heed name it", "session.autoname"),
                session("Next kind", "session.kind"),
                session("Trace", "session.trace"),
                session(
                    facts.session?.chat == true ? "New chat from its prompt" : "Start again from its prompt",
                    "work.again"
                ),
                handoff,
                session("Hand over to…", "session.handover"),
                item(
                    "Preview handover brief…",
                    "session.handover.preview",
                    enabled: facts.session?.canHandover ?? false,
                    target: sessionTarget
                ),
                session("Copy handover brief", "session.handover.copy"),
                session("Promote to work…", "chat.promote"),
                .separator,
                session("Go to its goal", "goal.jump"),
                session("Put on a goal…", "goal.attach"),
                session("Take off its goal", "goal.detach"),
                session("New goal from this session…", "goal.new"),
                session("Make it a goal…", "goal.promote"),
                session("Find its goal", "goal.attach.find"),
                .separator,
                session("Ask the panel…", "panel.ask"),
                .separator,
                item("Run a task…", "task.run", enabled: hasSession, target: sessionTarget),
                item("Run a task in a terminal tab…", "task.run.tab", enabled: hasSession, target: sessionTarget),
                item("Run the last task again", "task.rerun", enabled: hasSession, target: sessionTarget),
                item("Stop the running task", "task.stop", enabled: hasSession, target: sessionTarget),
                item("Show the Runs card", "task.show", enabled: hasSession, target: sessionTarget),
                item("Read its tasks again", "task.refresh", enabled: hasSession, target: sessionTarget),
                .separator,
                item("Link an issue…", "issue.add", enabled: hasRepo, target: sessionTarget),
                item("Take an issue off…", "issue.remove", enabled: hasRepo, target: sessionTarget),
                .separator,
                session(hasRepo ? "Close, keep worktree" : "Close", "session.close"),
                session("Delete with worktrees…", "session.delete"),
                .separator,
                item("Stop every agent", "agents.stop"),
            ])
        }

        func view() -> Menu {
            func view(_ title: String, _ name: String, _ view: String) -> MenuEntry {
                item(title, name, checked: facts.view == view)
            }
            return Menu("View", [
                view("Sessions", "view.sessions", "sessions"),
                view("Browse", "view.browse", "browse"),
                item("Repos (Browse, All checkouts)", "sessions.repos.open"),
                item("All worktrees (Browse, All checkouts)", "sessions.worktrees.open"),
                view("Goals", "view.goals", "goals"),
                view("Recall", "view.recall", "recall"),
                view("Pull requests", "view.prs", "prs"),
                view("Autopilot", "view.autopilot", "autopilotrepo"),
                view("Where it is on", "autopilot.where", "where"),
                view("What heed can do", "autopilot.cando", "autopilot"),
                view("Running now", "autopilot.now", "watch"),
                view("Stalled", "autopilot.stalled", "watch"),
                view("Done this week", "autopilot.done", "done"),
                view("Worktrees (Browse's second tab)", "browse.tab", "repos"),
                view("How we work (Browse's fourth tab)", "notes.open", "notes"),
                view("Insights", "view.insights", "dashboard"),
                view("History", "history.list", "history"),
                view("Ledger", "view.ledger", "ledger"),
                view("Mindmap", "view.mindmap", "mindmap"),
                view("Standup", "view.standup", "standup"),
                view("OpenTelemetry", "history.telemetry", "telemetry"),
                view("Audit", "history.audit", "audit"),
                view("Calls (the call log)", "view.log", "log"),
                item("Hosts", "host.open"),
                .separator,
                item("Filter…", "session.filter"),
                item("Clear the filter", "filter.clear", enabled: facts.filtered),
                item("Only one host…", "host.filter"),
                item("Where heed looks on a host…", "host.roots"),
                .separator,
                item("Sidebar", "sidebar.toggle", checked: facts.sidebarShown),
                item("Left rail", "rail.toggle"),
                item("Session titles in the sidebar", "sidebar.titles", checked: facts.sidebarTitles),
                item("Group sessions: next", "sessions.group"),
                item("Sort sessions: next", "sessions.sort"),
                item("Dense rows", "sessions.rows", checked: facts.sessionRowsDense),
                item("Reverse the sort", "sessions.reverse"),
                item("Fold or open the group", "sessions.fold"),
                item("Close what is done…", "sessions.close.ready"),
                item("Inspector", "inspector.toggle", checked: facts.inspectorShown),
                item("Narrow right rail: flyout or drawer", "rail.flyout"),
                .separator,
                item("Zen (dock to the right edge)", "zen.toggle", checked: facts.zenDocked),
                item("Quiet", "zen.quiet", checked: facts.zenQuiet),
                item("Zen field: auto, dark, light", "zen.appearance"),
                item("Pin above other windows", "window.pin", checked: facts.windowPinned),
                item("Terminal text larger", "terminal.larger"),
                item("Terminal text smaller", "terminal.smaller"),
                item("Terminal text: default size", "terminal.reset"),
                .separator,
                item("Timeline", "rail.timeline"),
                item("Pull requests…", "rail.pulls"),
                item("Issues…", "rail.issues"),
                item("Ports", "rail.ports"),
                item("The session's card", "rowcard.show"),
                item("The session's PRs at a glance", "glance.pulls"),
                item("The session's other repos", "glance.repos"),
                item("Summary pills", "rail.pill"),
                .separator,
                scoped("In the rail's popovers", [
                    ("Previous pill", "rail.pill.prev"), ("Next port", "rail.port.down"),
                    ("Previous port", "rail.port.up"), ("Open the port", "rail.port.open"),
                    ("Copy the port's address", "rail.port.copy"), ("Older version", "timeline.older"),
                    ("Newer version", "timeline.newer"), ("Next event", "timeline.down"),
                    ("Previous event", "timeline.up"), ("Next tab", "timeline.tab"),
                    ("Copy the version as text", "timeline.copy"), ("Next row", "popout.down"),
                    ("Previous row", "popout.up"), ("Open the row", "popout.open"), ("Other tab", "popout.tab"),
                    ("Next state chip", "popout.chip"), ("Filter…", "popout.filter"),
                ], in: ["railpill", "railports", "railtimeline", "railpopout"]),
                scoped("In a row's PR and repo popovers", [
                    ("Next row", "glance.down"), ("Previous row", "glance.up"), ("Open the row", "glance.open"),
                    ("Next state chip", "glance.chip"), ("Make it green or Get it merged", "glance.act"),
                    ("Open in Browse", "glance.browse"), ("Filter the repos…", "glance.filter"),
                ], in: ["glancepulls", "glancerepos"]),
                scoped("In the narrow right rail", [
                    ("Next glyph", "rail.flyout.down"), ("Previous glyph", "rail.flyout.up"),
                    ("Open the glyph", "rail.flyout.open"), ("Drawer over the terminal", "rail.drawer.full"),
                    ("Next up: next item", "rail.drawer.next"), ("Next up: previous item", "rail.drawer.prev"),
                    ("Next up: main action", "rail.drawer.act"),
                ], in: ["railstrip", "raildrawer"]),
                scopedInvocations("In the Group, Sort and Filter choices", [
                    ("Take the first choice", "sessions.menu.pick 1"), ("Take the second", "sessions.menu.pick 2"),
                    ("Take the third", "sessions.menu.pick 3"), ("Take the fourth", "sessions.menu.pick 4"),
                ], in: ["sessionsmenu"]),
                scoped("In the Runs card", [
                    ("Send its output to the agent", "taskrun.send"), ("Run again", "taskrun.again"),
                    ("Stop", "taskrun.stop"), ("Copy the output", "taskrun.copy"), ("Open full width", "taskrun.zoom"),
                    ("Next run", "taskrun.next"), ("Previous run", "taskrun.prev"), ("Close this tab", "taskrun.close"),
                    ("Close the finished", "taskrun.close.finished"), ("Close all", "taskrun.close.all"),
                    ("Back to the agent", "taskrun.leave"),
                ], in: ["sessionsruns"]),
                scoped("In Browse", [
                    ("For you", "browse.foryou"), ("Done with everything new", "browse.seen.all"),
                    ("Jump to an org or repo…", "browse.scope"), ("Next scope", "browse.scope.next"),
                    ("Previous scope", "browse.scope.prev"), ("Open or close the org", "browse.scope.toggle"),
                    ("Order the rail's repos", "browse.repos.order"), (
                        "Refresh the rail's counts",
                        "browse.repos.refresh"
                    ),
                    ("Next saved query", "browse.query.next"),
                    ("Previous saved query", "browse.query.prev"), ("Keep this query", "browse.query.save"),
                    ("Show older", "browse.older"), ("Refresh", "browse.refresh"), ("Sort", "browse.sort"),
                    ("Add a filter…", "browse.filter.add"), ("Remove the last filter", "browse.filter.remove"),
                    ("Rename this query…", "browse.query.rename"), ("Remove this query", "browse.query.delete"),
                    ("Move this query up", "browse.query.up"), ("Move this query down", "browse.query.down"),
                    ("Make a view of this org…", "browse.view.new"), ("Pick every item", "browse.select.all"),
                    ("Copy the link", "browse.copy.link"), ("Copy org/repo#number", "browse.copy.ref"),
                    ("Refresh this query's count", "browse.query.count"),
                    ("Open the org on GitHub", "browse.org.open"), ("Only my repos of the org", "browse.scope.own"),
                ], in: ["browse", "browsebulk"]),
                scoped("In Browse with items picked", [
                    ("One session for all the picks", "browse.bulk.session"),
                    ("One session per repo", "browse.bulk.each"), ("A goal from all", "browse.bulk.goal"),
                    ("Label all…", "browse.bulk.label"), ("Assign all to me", "browse.bulk.assign"),
                    ("Comment on all…", "browse.bulk.comment"), ("Close all as…", "browse.bulk.close"),
                ], in: ["browsebulk"]),
                scoped("In the issue reader or Browse", [
                    ("Start a session from it", "items.start"),
                ], in: ["issue", "browse", "browsebulk"]),
                scoped("In the issue reader", [("Add it to this session", "items.add")], in: ["issue"]),
                scoped("In Repos", [
                    ("Start work in this repo", "worktree.new"), ("Open or import", "select.open"),
                    ("Open a shell in it", "select.shell"), ("Show it in Finder", "select.reveal"),
                    ("Copy path", "select.copy"), ("Pin its session", "select.pin"), ("Remove…", "select.remove"),
                    ("Review the repo's setup…", "setup.review"), ("Approve the setup", "setup.approve"),
                    ("No setup, ever", "setup.never"), ("Edit the setup…", "setup.edit"),
                    ("Toolchain page", "repo.toolchain"),
                ], in: ["repos"]),
                scoped("In Insights", [
                    ("Reopen", "history.reopen"), ("Start again from its prompt", "history.again"),
                    ("Dashboard", "history.dashboard"), ("History", "history.list"), ("Ledger", "history.ledger"),
                    ("History: every event", "history.events"), ("History: next outcome", "history.outcome"),
                    ("History: sort", "history.sort"),
                    ("History: next kind", "timeline.kind"), ("History: next repo", "timeline.repo"),
                    ("History: where", "timeline.where"), ("History: removed worktrees", "timeline.gone"),
                    ("Dashboard: next range", "dashboard.range"), ("Ledger: summarize now", "ledger.summarize"),
                    ("Ledger: edit the summary", "ledger.edit"),
                    ("Ledger: older version", "ledger.version.older"),
                    ("Ledger: newer version", "ledger.version.newer"),
                    (
                        "Mindmap",
                        "history.mindmap"
                    ),
                    ("Standup", "history.standup"), ("Audit", "history.audit"), ("Calls", "history.calls"),
                ], in: historyViews),
                scoped("In OpenTelemetry", [
                    ("Its session's trace", "telemetry.open"), ("Next range", "telemetry.range"),
                    ("Next agent", "telemetry.agent"), ("Next repo", "telemetry.repo"), (
                        "Next model",
                        "telemetry.model"
                    ),
                    ("Next kinds", "telemetry.kind"), ("Live", "telemetry.live"),
                    ("Stop forwarding through heed", "telemetry.proxy.off"), (
                        "Hide the banner",
                        "telemetry.banner.hide"
                    ),
                ], in: ["telemetry"]),
                scoped("In Audit", [
                    ("Grants, or the actions again", "audit.grants"), ("Revoke the grant…", "audit.revoke"),
                    ("Go to its session", "audit.session"), ("Export…", "audit.export"),
                ], in: ["audit"]),
                scoped("In a trace", [
                    ("Next turn", "trace.turn.next"), ("Previous turn", "trace.turn.prev"),
                    ("Next span", "trace.span.next"), ("Previous span", "trace.span.prev"),
                ], in: ["trace"]),
                scoped("In Autopilot", [
                    ("Turn on here", "autopilot.on"), ("Ask me first", "autopilot.ask"), ("Turn off", "autopilot.off"),
                    ("Turn on everywhere", "autopilot.everywhere"), ("Open", "autopilot.open"),
                    ("Its settings", "autopilot.settings"), ("Done: next capability", "autopilot.what"),
                    ("Done: next repo", "autopilot.repo"),
                ], in: ["autopilot", "autopilotrepo", "where", "watch", "done"]),
                scoped("In the Mindmap", [
                    ("In", "mindmap.in"), ("Out", "mindmap.out"), ("Less depth", "mindmap.less"),
                    ("More depth", "mindmap.more"), ("Next org", "mindmap.org.next"), (
                        "Previous org",
                        "mindmap.org.prev"
                    ),
                    ("Keep where heed put it", "mindmap.accept"), ("Move…", "mindmap.move"), (
                        "Join into…",
                        "mindmap.join"
                    ),
                    ("Group with the next", "mindmap.nest"), ("Lift out", "mindmap.lift"), (
                        "Rename…",
                        "mindmap.rename"
                    ),
                    ("Drop proposed decisions", "mindmap.decline"), ("Follow-up done", "mindmap.done"), (
                        "Pin the decision",
                        "mindmap.pin"
                    ),
                    ("Name campaigns now", "mindmap.name"), ("Ledger entry", "mindmap.open"),
                    ("Start a session here…", "mindmap.session"), ("Next link", "mindmap.link.next"),
                    ("Previous link", "mindmap.link.prev"), ("Make a goal of it", "mindmap.goal"),
                ], in: ["mindmap"]),
                scoped("In the Standup", [
                    ("Copy the answer", "standup.copy"), ("Copy the report", "standup.copy.all"),
                    ("Next question", "standup.question"), ("Next org", "standup.org.next"),
                    ("Previous org", "standup.org.prev"), ("Write a report now", "standup.run"),
                ], in: ["standup"]),
                scoped("In Goals", [
                    ("New goal…", "goal.new"), ("Walk it through the wizard", "goal.wizard"), ("TL;DR", "goal.tldr"),
                    ("The goal's page", "goal.overview"), ("The lead", "goal.lead"), ("Board", "goal.board"),
                    ("Plan", "goal.swarm"), ("Type to the lead", "lead.say"), ("Change the pace", "lead.pace"),
                    ("Next steps: hide or show", "goal.guide"),
                    ("GOAL.md and versions", "goal.doc"), ("Edit GOAL.md", "goal.edit"),
                    ("Restore a version…", "goal.restore"), ("Archive or bring back", "goal.archive"),
                    ("Delete an archived goal…", "goal.delete"),
                    ("Discard this goal (in the wizard)…", "wizard.discard"),
                    ("Open", "goal.open"), ("Goals or what is on one", "goal.focus"),
                    ("Take off the goal", "goal.detach"),
                    ("Sharpen the goal…", "goal.sharpen"), ("Plan its items now", "goal.plan"),
                    ("Unassigned", "goal.unassigned"), ("How work finds its goal: show or hide", "goal.unassigned.how"),
                    ("Undo heed's last attachment", "goal.attach.undo"),
                    ("Re-check", "review.recheck"),
                    ("Spawn a reviewer", "reviewer.spawn"), ("Take the reviewer off", "reviewer.remove"),
                    ("Pin a quality bar…", "goal.bar"), ("These bars are right", "goal.bars.accept"), (
                        "Not done yet",
                        "goal.reopen"
                    ),
                    ("Personas", "goal.personas"),
                    ("Evaluations", "goal.evaluations"),
                    ("Mirror to GitHub, or stop", "goal.mirror"), ("Tracker repo…", "goal.tracker"),
                    ("Sync its GitHub issues now", "goal.mirror.sync"), ("Open it on GitHub", "goal.mirror.open"),
                    ("Yes to a change on GitHub", "goal.mirror.yes"), ("No to a change on GitHub", "goal.mirror.no"),
                    ("Add an item source…", "goal.source.add"), ("Yes to the proposed source", "goal.source.accept"),
                    ("No to the proposed source", "goal.source.dismiss"), ("Sync its sources now", "goal.source.sync"),
                    ("Change a source's query…", "goal.source.edit"), ("A source's done rule…", "goal.source.rule"),
                    ("Take a source off…", "goal.source.remove"),
                    ("New swarm…", "swarm.new"), (
                        "Start the work…",
                        "swarm.start"
                    ),
                    ("Pause or resume the run", "swarm.pause"), ("Stop the run", "swarm.stop"),
                    ("Restart the lead", "lead.restart"),
                    ("The finished goal's summary", "goal.summary"), ("Retry a stalled part", "swarm.task.retry"),
                    ("Filter the rail", "rail.filter"),
                    ("Follow-up swarm…", "swarm.followup"), ("End-of-build summary again", "swarm.summary"),
                ], in: ["goals"]),
                scopedInvocations("In a goal's plan", [
                    ("Approve the plan", "swarm.approve"), ("Yes to the change waiting", "swarm.accept"),
                    ("No to the change waiting", "swarm.reject"),
                    ("Edit the task…", "swarm.task.edit"), ("Add a task…", "swarm.task.add"),
                    ("Move the task down", "swarm.task.move 1"), ("Move the task up", "swarm.task.move -1"),
                    ("Drop the task", "swarm.task.drop"), ("Re-plan with feedback…", "swarm.replan"),
                    ("Message an agent…", "swarm.send"),
                    ("Steering log by who decided", "swarm.log.who"), ("Between question and answer", "swarm.log.jump"),
                    ("The version's whole diff", "swarm.diff"),
                    ("Restore the version", "swarm.restore"), ("Pause or resume the task", "swarm.task.pause"),
                    ("Hand the task to another agent…", "swarm.task.swap"), ("Run the task on…", "swarm.task.host"),
                    ("The task's worker", "swarm.task.open"),
                    ("The plan in merge order", "swarm.order"), ("Move the task's stacked PR on", "swarm.land"),
                    ("Follow-up swarm…", "swarm.followup"), ("Delete a repeat rule…", "swarm.rule.delete"),
                    ("When a worker is stuck…", "swarm.stuck"), ("Get it merged for its PRs…", "swarm.merge"),
                ], in: ["goalplan"]),
                scopedInvocations("On the Lead page", [
                    ("Add a task…", "swarm.task.add"), ("Change the pace", "lead.pace"),
                    ("Pause or resume", "swarm.pause"), ("Type to the lead", "lead.say"),
                    ("Answer with the first option", "swarm.answer.option 1"), ("Follow-up swarm…", "swarm.followup"),
                ], in: ["goallead"]),
                scopedInvocations("A swarm's question", [
                    ("Answer it…", "swarm.answer"), ("Answer with the first option", "swarm.answer.option 1"),
                    ("Ask the controller", "swarm.controller"), ("Same answer for similar questions", "swarm.similar"),
                    ("Overrule the answer…", "swarm.overrule"),
                ], in: ["goalplan", "goallead", "swarmask"]),
                scoped("In Personas", [
                    ("Spawn as a session…", "persona.session"), ("Spawn as a chat…", "persona.chat"),
                    ("Spawn as a reviewer", "persona.reviewer"), ("Edit its file", "persona.edit"),
                    ("Share to the library", "persona.share"), ("Use one from the library…", "persona.use"),
                    ("Work out who is needed now", "persona.derive"),
                ], in: ["goalpersonas"]),
                scopedInvocations("In Evaluations", [
                    ("Start a session to fix it", "eval.fix"), ("Accept the friction", "eval.accept"),
                    ("Walk again", "eval.rewalk"), ("Next lens", "eval.lens 1"), ("Lens before", "eval.lens -1"),
                ], in: ["goalevals"]),
                scoped("In GOAL.md", [
                    ("Accept the first change", "goal.proposal.accept"),
                    ("Say no to the first change", "goal.proposal.reject"),
                    ("Reword the first change…", "goal.proposal.edit"), ("Undo heed's last change", "goal.undo"),
                ], in: ["goaldoc"]),
                scoped("In Unassigned", [
                    ("Yes, on that goal", "goal.ask.yes"), ("No, not that goal", "goal.ask.no"),
                    ("On another goal…", "goal.ask.move"), ("Ignore things like this", "goal.ask.ignore"),
                ], in: ["unassigned", "asks"]),
                scoped("In the call log", [
                    ("Next kind", "log.kind"), ("Only failed", "log.failed"), ("Only slow", "log.slow"),
                    ("Only GitHub writes", "log.writes"), ("Only this caller", "log.caller"),
                    ("Next caller", "log.callers"), ("Only this agent", "log.agent"), ("Copy the command", "log.copy"),
                ], in: ["log"]),
            ])
        }

        func pr() -> Menu {
            let pulls = facts.session?.pulls ?? 0
            return Menu("PR", [
                pull("Open the PR or issue", "overlay.item", otherwise: true),
                session("Diff", "overlay.diff", checked: facts.scope == "diff"),
                pull("Go to its session", "pr.session"),
                .separator,
                pull("Open in browser", "open.browser", otherwise: true),
                pull("Open repo on GitHub", "open.repo", otherwise: true),
                item("Open one of its links…", "links.pick", enabled: (facts.session?.links ?? 0) > 0),
                item("Read it", "open.reader"),
                .separator,
                item("Track a PR…", "pr.track", enabled: hasRepo),
                pull("Stop tracking", "pr.untrack", otherwise: hasRepo && pulls > 0),
                .separator,
                pull("What will heed do?", "pilot.why", otherwise: anyPull),
                pull("Watch", "pilot.watch", otherwise: openPull),
                pull("Get it green", "pilot.green", otherwise: openPull),
                pull("Make it green now", "pilot.green.now", otherwise: openPull),
                pull("Get it merged", "pilot.merge", otherwise: openPull),
                item("Merge now…", "pilot.merge.now", enabled: openPull, target: pullTarget),
                pull("Pause", "pilot.pause", otherwise: openPull),
                pull("One more round", "pilot.retry"),
                pull("Ask Copilot", "pilot.copilot", otherwise: openPull),
                pull(
                    "Ask reviewers",
                    "pilot.reviewers",
                    otherwise: openPull && facts.pull == nil
                        && facts.session?.pilot.reviewers == true
                ),
                pull("Go to its run", "pilot.run"),
                pull("Stop run", "pilot.run.stop"),
                .separator,
                pull("Run its merge queue now", "merge.run", otherwise: anyPull),
                pull("Show its merge queue", "merge.queue", otherwise: anyPull),
                item("Set up get it merged…", "pilot.merge.setup", enabled: anyPull, target: pullTarget),
                item(
                    "Set up merging and green for a repo…",
                    "repo.setup",
                    target: facts.pull.map { .repo($0.ref.repo) }
                ),
                .separator,
                scoped("In the reader", [("Start a session from this PR", "feedback.session")], in: ["pr"]),
                scoped("In the diff", [
                    ("Next hunk", "diff.hunk.next"), ("Previous hunk", "diff.hunk.prev"),
                    ("Next file", "diff.file.next"), ("Previous file", "diff.file.prev"),
                    ("Next scope", "diff.scope.next"), ("Previous scope", "diff.scope.prev"),
                    ("One commit", "diff.commit"), ("Unified or split", "diff.split"),
                    ("Next source", "diff.source.next"), ("Previous source", "diff.source.prev"),
                    ("Worktree or pull request…", "diff.source.menu"),
                    ("Next review thread", "diff.thread.next"), ("Previous review thread", "diff.thread.prev"),
                    ("Pick the thread for the agent", "diff.thread.pick"), ("Skip the thread", "diff.thread.skip"),
                    ("Note on this line…", "diff.ask"), ("Send the notes and threads to the agent", "diff.send"),
                    ("Ask the agent now…", "diff.ask.now"),
                    ("Copy path:line", "diff.copy"), ("Open in the editor", "diff.edit"),
                ], in: ["diff"]),
            ])
        }

        func go() -> Menu {
            let pins = facts.pinned.enumerated().map { index, title in
                MenuItem("\(index + 1)  \(title)", CommandInvocation(name: "pin.jump", arguments: ["\(index + 1)"]))
            }
            return Menu("Go", [
                item("Next session needing you", "session.attention"),
                item("Asks that are not sessions", "asks.focus"),
                item("What agents ask permission for", "approvals.open"),
                item("Previous session", "session.back"),
                item("Back", "jump.back"),
                item("Session named…", "session.open"),
                pins.isEmpty ? item("Pinned sessions", "pin.jump", enabled: false) : .submenu("Pinned sessions", pins),
                .separator,
                item("Jump to anything", "mode.hint"),
                item("Jump and type", "hint.insert"),
                item("Select rows", "mode.visual"),
                item("Command line", "mode.command"),
            ])
        }

        func window() -> Menu {
            let tabs = (0 ..< min(facts.tabs, 9)).map {
                MenuItem("Tab \($0 + 1)", CommandInvocation(name: "tab.go", arguments: ["\($0 + 1)"]))
            }
            let panes = facts.panes > 0
            let split = facts.panes > 1
            return Menu("Window", [
                item("Split right", "pane.split.right", enabled: panes),
                item("Split below", "pane.split.below", enabled: panes),
                item("Zoom pane", "pane.zoom", enabled: split, checked: facts.zoomed),
                item("Close pane", "pane.close", enabled: panes),
                item("Plan", "pane.plan", enabled: facts.hasPlan, checked: facts.planShown),
                item("Pane left", "pane.left", enabled: split),
                item("Pane right", "pane.right", enabled: split),
                item("Pane above", "pane.up", enabled: split),
                item("Pane below", "pane.down", enabled: split),
                .separator,
                item("Wider", "pane.wider", enabled: split),
                item("Narrower", "pane.narrower", enabled: split),
                item("Taller", "pane.taller", enabled: split),
                item("Shorter", "pane.shorter", enabled: split),
                item("Equal sizes", "pane.equalize", enabled: split),
                .separator,
                item("New tab", "tab.new", enabled: hasSession),
                item("Next tab", "tab.next", enabled: facts.tabs > 1),
                item("Previous tab", "tab.prev", enabled: facts.tabs > 1),
                item("Move tab left", "tab.move.left", enabled: facts.tabs > 1),
                item("Move tab right", "tab.move.right", enabled: facts.tabs > 1),
                tabs.isEmpty ? item("Go to tab", "tab.go", enabled: false) : .submenu("Go to tab", tabs),
                item("Close tab", "tab.close", enabled: facts.tabs > 0),
                .separator,
                item("Last used session", "session.mru.next"),
                item("Older used session", "session.mru.prev"),
            ])
        }

        func help() -> Menu {
            Menu("Help", [
                item("Keys & states", "overlay.help"),
                item("Heed Tutor", "tutor"),
                item("Previous tutor step", "tutor.back", enabled: facts.tutor),
                item("Skip this step", "tutor.skip", enabled: facts.tutor),
                item("Leave the tutor", "tutor.exit", enabled: facts.tutor),
                item("Hide the tutor reminder", "tutor.hide"),
                .separator,
                item("What's New in Heed", "whatsnew.show"),
                item("Hide the settings reminder", "nudges.hide"),
                item("Getting started checks", "welcome"),
                item("Set up model calls & decisions", "inference.setup"),
                item("Hide the setup reminder", "inference.hide"),
                .separator,
                item("Download Hunch's model", "hunch.download", enabled: !facts.hunchReady),
                item("Stop Hunch's download", "hunch.cancel", enabled: facts.hunchDownloading),
                item("Retrain Hunch from my corrections", "hunch.retrain", enabled: facts.hunchReady),
                item("Reset Hunch to its checkpoint's head", "hunch.reset", enabled: facts.hunchReady),
                item("Read this agent's screen with Hunch", "hunch.screen", enabled: facts.hunchReady),
                item("Delete Hunch's model", "hunch.delete", enabled: facts.hunchReady || facts.hunchDownloading),
            ])
        }
    }
}
