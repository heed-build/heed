import Foundation
import HeedCore

/// The card a resting hover on a session row opens (board `tree-v3`). When it shows is `RowCardPolicy`'s; this feeds
/// it the pointer and the keys, runs its timer and reads the facts the card shows.
extension AppModel {
    /// Something modal is up, or HINT: no card.
    private var rowCardBlocked: Bool {
        view != .sessions || mode == .hint || overlay != nil || railModal != nil || railPopover != nil
            || confirmation != nil || sessionSelectActive || startWork != nil || filtering || reader != nil ||
            issueReader != nil
    }

    /// The pointer entered a session's row, or left them all (nil).
    func rowCardHover(_ id: String?) {
        rowCardPolicy.hover(id, at: Date())
        rowCardSync()
    }

    /// Any key: the card goes.
    func rowCardKey() {
        guard rowCardShown != nil || rowCardPolicy.resting != nil else { return }
        rowCardPolicy.key()
        rowCardSync()
    }

    /// `rowcard.show`: the card of the focused row, now.
    func toggleRowCard() {
        guard view == .sessions, let session = currentSession else { return say("no session here") }
        rowCardPolicy.toggle(session.id)
        rowCardSync()
    }

    private func rowCardSync() {
        rowCardTask?.cancel()
        rowCardTask = nil
        let shown = rowCardPolicy.tick(at: Date(), blocked: rowCardBlocked)
        if rowCardShown != shown { rowCardShown = shown }
        guard let wait = rowCardPolicy.wait(at: Date()) else { return }
        rowCardTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.rowCardSync()
        }
    }

    /// What the card shows for the session whose card is up.
    func rowCard() -> RowCard? {
        guard let id = rowCardShown, let session = sessions.first(where: { $0.id == id }) else { return nil }
        return RowCard.of(
            session, summary: session.isChat ? nil : railSummary(of: session).lead, pips: glancePips(of: session),
            now: Clock.now, command: permissionText(of: session)
        )
    }

    /// What the session's pending permission request would run: its command, else the first file, else the tool.
    private func permissionText(of session: Session) -> String? {
        guard session.state.state == .blocked,
              let ask = approvals.queue.asks.first(where: { $0.session == session.id && $0.channel != .helper })
        else { return nil }
        return ask.command ?? ask.paths.first ?? ask.tool
    }
}
