import Foundation
import HeedCore
import Observation

/// The narrow top's state: the popover under the title bar's session pill (`SessionPill`). The pointer's part is the
/// same `HoverFlyout` machine as the collapsed rails' (120 ms to open, 250 ms to close, a click pins it); the
/// keyboard's
/// part is `SessionPillPicker`, which only listens while the popover is pinned, so a popover the pointer happens to
/// rest on never takes a key from a terminal.
@MainActor
@Observable
final class SessionPillModel {
    static let flyoutID = "pill"

    let hover = HoverFlyoutModel()
    var picker = SessionPillPicker()

    init() {
        hover.onChange = { [weak self] id in if id == nil { self?.picker = SessionPillPicker() } }
    }

    var isOpen: Bool { hover.open == Self.flyoutID }
    /// Pinned (a click, or `/`): the popover owns the keys.
    var ownsKeys: Bool { isOpen && hover.pinned }
}

extension AppModel {
    /// The pill is on screen: the narrow form of the title bar, outside Zen's flat page and Mini's card.
    var sessionPillShown: Bool {
        !zen.quiet && zen.shape.size != .mini
            && SessionPill.form(size: zen.shape.size, width: zen.size.width) == .pill
    }

    /// The popover's rows now: the sessions in the order you used them, needs-you first, the filter applied.
    var sessionPillListing: SessionPill.Listing {
        SessionPill.listing(sessions: recentSessions, current: currentSession?.id, query: sessionPill.picker.query)
    }

    func hoverSessionPill(inside: Bool) {
        if inside {
            sessionPill.hover.enterGlyph(SessionPillModel.flyoutID)
        } else {
            sessionPill.hover.leaveGlyph(SessionPillModel.flyoutID)
        }
    }

    func clickSessionPill() { sessionPill.hover.click(SessionPillModel.flyoutID) }

    func closeSessionPill() {
        sessionPill.hover.dismiss()
        sessionPill.picker = SessionPillPicker()
    }

    /// `/` (`session.filter`) in the narrow form: there is no sidebar to filter, so the popover opens, pinned, to type.
    /// False when the window has the sidebar (the filter field is the answer there).
    func openSessionPillFilter() -> Bool {
        guard sessionPillShown, view == .sessions, !settingsShown else { return false }
        sessionPill.picker = SessionPillPicker(filtering: true)
        sessionPill.hover.adopt(SessionPillModel.flyoutID)
        return true
    }

    /// A row of the popover: go to that session and close.
    func chooseSessionFromPill(_ id: String) {
        closeSessionPill()
        if view != .sessions || settingsShown {
            if settingsShown { closeSettings() }
            view = .sessions
            select(sessionID: id)
            clickedOutsideTerminal()
        } else {
            clickSession(id)
        }
    }

    /// A view of the switcher at the top of the popover.
    func chooseViewFromPill(_ command: String) {
        closeSessionPill()
        perform(CommandInvocation(name: command))
    }

    /// A key while the popover is pinned. True when it was used: the popover takes every key until it closes.
    func sessionPillKey(_ stroke: KeyStroke) -> Bool {
        guard sessionPill.ownsKeys else { return false }
        guard sessionPillShown else {
            closeSessionPill()
            return false
        }
        let listing = sessionPillListing
        switch sessionPill.picker.handle(stroke, ids: listing.ids, start: SessionPill.startCursor(listing)) {
        case .handled: break
        case .close: closeSessionPill()
        case let .select(id): chooseSessionFromPill(id)
        }
        return true
    }
}
