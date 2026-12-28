import AppKit
import Foundation
import HeedCore

/// The order sessions were used in: what ⌃Tab walks and the session pill lists (`SessionRecency`,
/// `RecencyCycle`). Used means shown in Sessions, so the current session is always first and the one ⌃Tab goes back
/// to is second.
extension AppModel {
    /// Keeps the order to the live sessions: the first time it is seeded from when you last touched each, after that
    /// closed sessions leave and new ones join behind.
    func followRecency() {
        var next = recency
        if next.order.isEmpty {
            next = SessionRecency(sessions: sessions)
        } else {
            next.reconcile(live: sessions.map(\.id))
        }
        if next != recency { recency = next }
    }

    /// The collapsed rail's order: when each session was created, newest first (`CollapsedSessionRail.ordered`).
    var railSessions: [Session] {
        CollapsedSessionRail.ordered(sessions, reverse: sessionsView.reverse && sessionsView.sort == .started)
    }

    /// The sessions in the order you used them, the current one first.
    var recentSessions: [Session] { recency.sorted(sessions) }

    // MARK: ⌃Tab

    /// ⌃Tab (`session.mru.next`) and ⌃⇧Tab (`session.mru.prev`): the first one starts a hold and shows the switcher,
    /// each one after steps through it. Nothing is selected until ⌃ is let go (`commitRecencyCycle`).
    func stepRecency(backward: Bool) {
        if mruCycle != nil {
            mruCycle?.step(backward: backward)
            return
        }
        if let current = currentSession?.id, recency.order.first != current { recency.touch(current) }
        guard let cycle = RecencyCycle(order: recency.order, backward: backward) else {
            flash = "no other session to go to"
            return
        }
        mruWasInsert = mode == .insert
        mruCycle = cycle
        // The hold ends when ⌃ is let go: if ⌃ is not down (a rebound key, a menu click), it is a plain tap.
        // (A snapshot has no keyboard, so it keeps the switcher open.)
        if !NSEvent.modifierFlags.contains(.control), !isFixture { commitRecencyCycle() }
    }

    /// ⌃ was let go: go to the session the walk stands on.
    func commitRecencyCycle() {
        guard let cycle = mruCycle else { return }
        mruCycle = nil
        guard let id = cycle.committed else { return }
        view = .sessions
        select(sessionID: id)
        // Keys that were going to a terminal keep going to one: the session's agent pane.
        if mruWasInsert { typeIntoAgent() } else { clickedOutsideTerminal() }
    }

    /// ⎋, or the app lost the keyboard: stay where you were.
    func cancelRecencyCycle() {
        mruCycle = nil
    }

    /// The sessions the switcher lists, in order, with the walk's place.
    var recencyCycleSessions: [Session] {
        guard let cycle = mruCycle else { return [] }
        let byID = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return cycle.order.compactMap { byID[$0] }
    }

    // MARK: The collapsed Sessions rail's flyout

    func hoverSessionTile(_ id: String, inside: Bool) {
        if inside { sessionRailFlyout.enterGlyph(id) } else { sessionRailFlyout.leaveGlyph(id) }
    }
}

extension AppModel {
    /// A key pressed while ⌃Tab is held: ⎋ cancels, ⌃Tab and ⌃⇧Tab walk on, and any other key lets the walk go and then
    /// does what it does. True when the key was the walk's own.
    func recencyKey(_ stroke: KeyStroke) -> Bool {
        guard mruCycle != nil else { return false }
        if stroke == .escape {
            cancelRecencyCycle()
            return true
        }
        if let keymap = engine.keymaps[mode], case let .command(line) = keymap.lookup([stroke]),
           line.hasPrefix("session.mru.")
        {
            return false
        }
        cancelRecencyCycle()
        return false
    }
}

extension AppModel {
    /// `HEED_SNAPSHOT_HOVER=<session id | strip kind>`: a shot with that flyout open, as if the pointer rested there.
    func snapshotHover(_ target: String) {
        if let kind = RailStripItem.Kind(rawValue: target) {
            narrowRail.flyout = kind
        } else if let session = sessions.first(where: { $0.id == target || $0.shortID == target }) {
            sessionRailFlyout.adopt(session.id)
        }
    }
}
