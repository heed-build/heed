import Foundation
import HeedCore

/// Needs you's asks that are not sessions: a goal's proposals, heed's which-goal question, a swarm's question, a
/// colleague's change to a goal's issues. They sit at the top of Sessions' list; j and k go from one to the next and
/// on to the sessions, and the center shows the ask in place of a session's panes. The keys that answer them are
/// `asks` scope's, and `swarmask`'s over a swarm's question.
extension AppModel {
    /// Every ask, newest first: kept until something it reads changes (`Derived`), as the sidebar reads it on every
    /// redraw.
    var needsYouAsks: [NeedsYouAsk] {
        _ = asksGeneration
        return asksKept.value(now: Clock.now) { asksNow }
    }

    private var asksNow: [NeedsYouAsk] {
        let titles = Dictionary(goals.snapshot.goals.map { ($0.id, $0.title) }) { first, _ in first }
        return NeedsYouAsk.ordered(
            GoalAttention.proposals(GoalNotice.of(goals.snapshot))
                + GoalAttachAsks.items(goals.attach.asks, titles: titles).map(\.item) + goalAttentionItems
                + goalMirrorAsks
        )
    }

    /// The ask Sessions shows in place of a session, if one is chosen and still waits.
    var askSelected: NeedsYouAsk? {
        guard view == .sessions, let id = askFocus else { return nil }
        return needsYouAsks.first { $0.id == id }
    }

    /// What the status card and the help call the state of the keys: the mode, or FILTER, ASK and ZOOM, which are
    /// NORMAL's keys under a name (`ModeName`). Derived from what is on screen; no key or scope depends on it.
    var modeName: ModeName {
        // A dialog, overlay or confirmation over the window has its own keys and its own line: not ASK or ZOOM.
        let clear = !busy
        return ModeName(
            mode: mode, filtering: filtering, thread: reader != nil || issueReader != nil || railModal != nil,
            asking: clear && askSelected != nil,
            running: clear && runsFocused,
            paneZoomed: clear && view == .sessions && currentTab?.zoomed == true,
            typingNote: howWeWork.sheet?.typing == true || diffNote != nil,
            changes: overlay == .diff
        )
    }

    /// `asks.focus [text]`: the first ask whose title has the text; none given, the first ask, or (on one) the next,
    /// wrapping. Nothing waits: say so.
    func focusAsks(matching text: String = "") {
        view = .sessions
        let asks = needsYouAsks
        guard !asks.isEmpty else { return say("nothing else asks you") }
        if !text.isEmpty {
            guard let found = asks.first(where: { $0.title.localizedCaseInsensitiveContains(text) }) else {
                return say("no ask with \(text) in it")
            }
            askFocus = found.id
            return
        }
        let next = askFocus.flatMap { id in asks.firstIndex { $0.id == id } }.map { ($0 + 1) % asks.count } ?? 0
        askFocus = asks[next].id
    }

    /// A click on an ask's row.
    func clickAsk(_ id: String) {
        guard clicksReachLists else { return }
        clickedOutsideTerminal()
        view = .sessions
        askFocus = id
    }

    /// j and k in Sessions while the asks are above the sessions: from the last ask down to the first session, from the
    /// first session up to the last ask. True when the move was the asks'.
    func moveAsk(by delta: Int) -> Bool {
        let asks = needsYouAsks
        guard !asks.isEmpty else { return false }
        if let id = askFocus, let index = asks.firstIndex(where: { $0.id == id }) {
            let target = index + delta
            if target < 0 { return true }
            askFocus = target < asks.count ? asks[target].id : nil
            return true
        }
        guard delta < 0, cursor == 0 else { return false }
        askFocus = asks[asks.count - 1].id
        return true
    }

    /// A notification's Open: Sessions, on the ask.
    func showAsk(_ id: String) {
        view = .sessions
        askFocus = id
        activateHeed()
    }

    /// The swarm questions that wait for you, into `Notices` as one input: several at once come as one notification.
    /// What was there before heed's first sync is not news.
    func noteAsks() {
        guard !isFixture else { return }
        let settings = config.notifications
        let entries = settings.enabled ? needsYouAsks.compactMap(Notices.swarmQuestion) : []
        Notifier.shared.sync(.ask, entries, settings: settings, seen: !asksNotified, timing: Notices.askTiming)
        asksNotified = true
    }

    /// A colleague's change on GitHub waiting for an answer: one ask per goal.
    var goalMirrorAsks: [NeedsYouAsk] {
        goals.snapshot.goals.compactMap { goal in
            let state = goals.mirror(of: goal.id)
            guard state.on, let first = state.asks.first else { return nil }
            let asks = state.asks
            let title = goals.snapshot.item(first.item)?.title ?? first.item
            let what = first.kind == .done ? "closed on GitHub: done?" : "reopened on GitHub: not done?"
            return NeedsYouAsk(
                id: "goal:\(goal.id):mirror",
                title: "\(goal.title): \(title) \(what)" + (asks.count > 1 ? " (+\(asks.count - 1))" : ""),
                reason: .goalMirror, updatedAt: asks.map(\.at).max() ?? goal.updatedAt
            )
        }
    }
}
