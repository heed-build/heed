/// The right rail's popovers and popouts: the Summary's pills, the Ports popover, the timeline and the Pull requests
/// and Issues popout. `Commands.all` and `DefaultKeys.scoped` take them in.
public enum RailKeys {
    public static let commands: [CommandSpec] = [
        .init(
            "rail.pill",
            "the Summary's pills: open Why, Affects, How or the repos beside it; with none open, the first; again, the next",
            .views, arguments: "[why|affects|how|repos]"
        ),
        .init("rail.pill.prev", "a Summary popover: the pill before it", .selection),
        .init(
            "rail.ports",
            "the rail's Ports popover: each port's process, pid, status and age (again: close it)",
            .views
        ),
        .init("rail.port.down", "the Ports popover: the port below", .move),
        .init("rail.port.up", "the Ports popover: the port above", .move),
        .init("rail.port.open", "the Ports popover: open the port under the cursor in the default browser", .selection),
        .init("rail.port.copy", "the Ports popover: copy the address of the port under the cursor", .selection),
        .init(
            "rail.timeline",
            "the timeline: the session's spine of events and each version of its summary (again: close it)", .views
        ),
        .init("timeline.older", "the timeline: the version before the one shown", .move),
        .init("timeline.newer", "the timeline: the version after the one shown", .move),
        .init("timeline.down", "the timeline: the event below on the spine", .move),
        .init("timeline.up", "the timeline: the event above on the spine", .move),
        .init("timeline.tab", "the timeline: Summary, Commits, then PRs", .selection),
        .init("timeline.copy", "the timeline: copy the version shown as text", .selection),
        .init("rail.pulls", "the Pull requests popout: every PR the session tracks, grouped (again: close it)", .views),
        .init("rail.issues", "the Issues popout: every issue the session links, grouped (again: close it)", .views),
        .init("popout.down", "the Pull requests and Issues popout: the row below", .move),
        .init("popout.up", "the Pull requests and Issues popout: the row above", .move),
        .init("popout.open", "the Pull requests and Issues popout: open the row under the cursor", .selection),
        .init("popout.tab", "the Pull requests and Issues popout: the other tab", .selection),
        .init("popout.chip", "the Pull requests and Issues popout: the next state chip", .selection),
        .init("popout.filter", "the Pull requests and Issues popout: type a filter", .selection),
        .init(
            "rail.flyout",
            "the right rail when it is narrow: with the strip, move onto its glyphs (a kind opens that card's flyout; again: close it); with the drawer, open it at the next-up card (again: close it)",
            .views, arguments: "[summary|pulls|issues|ports|looseEnds]"
        ),
        .init("rail.flyout.down", "the narrow rail's strip: the glyph below, opening its flyout", .move),
        .init("rail.flyout.up", "the narrow rail's strip: the glyph above, opening its flyout", .move),
        .init(
            "rail.flyout.open",
            "the narrow rail's strip: open the glyph under the cursor (an action runs)",
            .selection
        ),
        .init(
            "rail.drawer.full",
            "the narrow rail's open drawer: grow the card to a sheet over the terminal, or back to the card",
            .views
        ),
        .init(
            "rail.drawer.next",
            "the narrow rail's open drawer: the next item on the card (a PR, a loose end, an ask)",
            .move
        ),
        .init("rail.drawer.prev", "the narrow rail's open drawer: the item before it on the card", .move),
        .init(
            "rail.drawer.act",
            "the narrow rail's open drawer: run the card's main action (Answer, Make it green, Tackle, Merge, Park)",
            .selection
        ),
    ]

    public static let scopes = ["railpill", "railports", "railtimeline", "railpopout", "railstrip", "raildrawer"]

    public static let scoped: [String: [(String, String)]] = [
        // A Summary popover: ⇥ or l the next pill, h the one before, ⎋ or the key again closes.
        "railpill": [
            ("<Tab>", "rail.pill"), ("l", "rail.pill"), ("h", "rail.pill.prev"), ("zy", "rail.pill"),
            ("<Esc>", "overlay.close"),
        ],
        "railports": [
            ("j", "rail.port.down"), ("k", "rail.port.up"), ("<Down>", "rail.port.down"), ("<Up>", "rail.port.up"),
            ("<CR>", "rail.port.open"), ("y", "rail.port.copy"), ("gx", "rail.ports"),
            ("<Esc>", "overlay.close"),
        ],
        // The timeline (gV): h l between versions, j k down the spine, ⇥ the tab, y copies.
        "railtimeline": [
            ("h", "timeline.older"), ("l", "timeline.newer"), ("<Left>", "timeline.older"),
            ("<Right>", "timeline.newer"), ("j", "timeline.down"), ("k", "timeline.up"), ("<Down>", "timeline.down"),
            ("<Up>", "timeline.up"), ("<Tab>", "timeline.tab"), ("y", "timeline.copy"), ("gV", "rail.timeline"),
            ("<Esc>", "overlay.close"),
        ],
        // The narrow rail's strip (zA): j k move between its glyphs and open each card, ↩ opens or runs, ⎋ closes.
        "railstrip": [
            ("j", "rail.flyout.down"), ("k", "rail.flyout.up"), ("<Down>", "rail.flyout.down"),
            ("<Up>", "rail.flyout.up"), ("<CR>", "rail.flyout.open"), ("zA", "rail.flyout"),
            ("<Esc>", "overlay.close"),
        ],
        // The narrow rail's open drawer (zA): l and h step the card, ↩ runs its main action, f grows it to a sheet over
        // the
        // terminal, ⎋ or zA closes it.
        "raildrawer": [
            ("l", "rail.drawer.next"), ("<Right>", "rail.drawer.next"), ("h", "rail.drawer.prev"),
            ("<Left>", "rail.drawer.prev"), ("<CR>", "rail.drawer.act"), ("f", "rail.drawer.full"), (
                "zA",
                "rail.flyout"
            ), ("<Esc>", "overlay.close"),
        ],
        // The popout (gQ, gi): j k move, ↩ opens, / filters, c the state chip, ⇥ the tab, r reads every PR again.
        "railpopout": [
            ("j", "popout.down"), ("k", "popout.up"), ("<Down>", "popout.down"), ("<Up>", "popout.up"),
            ("<CR>", "popout.open"), ("/", "popout.filter"), ("c", "popout.chip"), ("<Tab>", "popout.tab"),
            ("r", "refresh.pulls"), ("<Esc>", "overlay.close"),
        ],
    ]
}
