import Foundation
import HeedCore

/// VISUAL on the Sessions list (board `tree-v3b`). Which rows are picked is HeedCore's `SessionSelection`, by session
/// id; this reads it against the list on screen and runs Pin, Park and Close on all of them through the same
/// confirmations the keys use on one.
extension AppModel {
    /// VISUAL is on over the Sessions list, with nothing in front of it.
    var sessionSelectActive: Bool { mode == .visual && view == .sessions && overlay == nil && sessionSelection.isOn }

    /// What is picked, in the order of the list.
    var selectedSessionIDs: [String] {
        sessionSelection.ids(in: list.ordered.map(\.id), cursor: currentSession?.id)
    }

    var selectedSessions: [Session] {
        let picked = Set(selectedSessionIDs)
        return list.ordered.filter { picked.contains($0.id) }
    }

    /// `before`: the session the cursor was on before a click moved it to `id` (the cursor's, for space).
    func toggleSessionPick(_ id: String, cursorBefore before: String?) {
        sessionSelection.toggle(id, in: list.ordered.map(\.id), cursor: before)
    }

    /// `m` and the bar's Pin: pin them all, or unpin them all when every one is pinned.
    func pinSelectedSessions() {
        let targets = selectedSessions
        switch SessionSelection.pinChange(for: targets, pinnedCount: list.pins.count) {
        case .nothing:
            flash = "nothing selected"
        case let .noRoom(room):
            flash = "only \(room) pin\(room == 1 ? "" : "s") left of \(SessionGroup.maxPins)"
        case let .pin(ids), let .unpin(ids):
            let pin = !targets.allSatisfy(\.pinned)
            commit(targets.filter { ids.contains($0.id) }.map { session in
                var session = session
                session.pinned = pin
                return .sessionUpserted(session)
            })
            flash = "\(pin ? "pinned" : "unpinned") \(ids.count) session\(ids.count == 1 ? "" : "s")"
            leaveVisual()
        }
    }

    /// `zz` and the bar's Park: park them all, or bring them all back when every one is parked.
    func parkSelectedSessions() {
        let targets = selectedSessions
        guard !targets.isEmpty else { return flash = "nothing selected" }
        let park = !targets.allSatisfy(\.parked)
        commit(targets.map { session in
            var session = session
            session.parked = park
            return .sessionUpserted(session)
        })
        flash = "\(park ? "parked" : "unparked") \(targets.count) session\(targets.count == 1 ? "" : "s")"
        leaveVisual()
    }

    /// `x` and the bar's Close: one confirmation for all of them, the same words as for one. Cancelling keeps the
    /// selection.
    func confirmCloseSelectedSessions() {
        let targets = selectedSessions
        guard !targets.isEmpty else { return flash = "nothing selected" }
        let running = targets.count(where: { [.working, .blocked, .asking].contains($0.state.state) })
        let many = targets.count > 1
        var lines = many ? targets.prefix(8)
            .map(\.title) + (targets.count > 8 ? ["and \(targets.count - 8) more"] : []) : []
        lines.append(running > 0
            ? "\(running) \(running == 1 ? "agent is" : "agents are") running: \(running == 1 ? "it stops" : "they stop") with the panes"
            : "Their panes close")
        lines.append("The worktrees and folders stay; the sessions move to History, where R reopens them")
        ask(Confirmation(
            title: many ? "Close \(targets.count) sessions?" : "Close \(targets[0].title)?",
            lines: lines,
            accept: "Close"
        ) { [weak self] in
            guard let self else { return }
            for session in targets {
                closeSession(session.id)
            }
            if many { flash = "closed \(targets.count) sessions; worktrees kept · in history (gh)" }
            leaveVisual()
        })
    }
}
