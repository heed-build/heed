import CoreGraphics
import HeedCore

/// The narrow top (the session pill and its popover), for the design review and the docs:
/// `HEED_SHOTS_ONLY=pill/ HEED_SHOTS=<dir> [HEED_SHOTS_APPEARANCE=light]`. The popover is opened by state (as a click
/// or
/// the hover would), so the shot needs no pointer.
extension Shots {
    private static func pill(
        _ id: String, width: Double, height: Double = 620, crop: ShotRegion? = nil, padding: CGFloat = 0,
        variant: String = "base", more: (@MainActor (AppModel) -> Void)? = nil
    ) -> Shot {
        Shot(
            id: id, size: CGSize(width: width, height: height), crop: crop, cropPadding: padding,
            prepare: { model in
                model.windowMeasured(CGSize(width: width, height: height))
                model.seedNarrowRailFixture(variant)
                more?(model)
            }
        )
    }

    /// The session in the pill asks, with its own few words.
    private static func asking(_ model: AppModel) {
        guard var session = model.currentSession else { return }
        session.state = ObservedState(.asking, reason: "asked a question")
        session.activity = ""
        model.commit(.sessionUpserted(session))
    }

    static let sessionPill: [Shot] = {
        var out: [Shot] = []
        for width in [720.0, 560, 480, 400] {
            let name = Int(width)
            // Resting: the session works on its own, nobody else needs you.
            out.append(pill("pill/idle-\(name)", width: width, more: { model in
                model.replaceFixture(with: Fixtures.withNobodyElseAsking(model.currentDomain))
                model.select(sessionID: "s1")
            }))
            // This session asks: its own state, not a badge.
            out.append(pill("pill/asking-\(name)", width: width, more: { model in
                model.replaceFixture(with: Fixtures.withNobodyElseAsking(model.currentDomain))
                model.select(sessionID: "s1")
                asking(model)
            }))
            // Fifteen sessions, the popover open: needs-you first, the current row sunken, seven rows and the rest.
            out.append(pill("pill/list-\(name)", width: width, variant: "base", more: { model in
                model.replaceFixture(with: Fixtures.withSessions(model.currentDomain, count: 15))
                model.select(sessionID: "s1")
                model.sessionPill.hover.adopt(SessionPillModel.flyoutID)
            }))
            // One session only: no chevron, the popover holds only the views.
            out.append(pill("pill/one-\(name)", width: width, more: { model in
                model.replaceFixture(with: Fixtures.withOnlyOneSession(model.currentDomain))
                model.select(sessionID: "s1")
            }))
            out.append(pill("pill/one-open-\(name)", width: width, more: { model in
                model.replaceFixture(with: Fixtures.withOnlyOneSession(model.currentDomain))
                model.select(sessionID: "s1")
                model.sessionPill.hover.adopt(SessionPillModel.flyoutID)
            }))
            // A second session starts asking while the list is closed: the badge says two.
            out.append(pill("pill/second-\(name)", width: width, variant: "asks", more: { model in
                model.select(sessionID: "s1")
            }))
        }
        // The docs: the pill with its popover at 560, fifteen sessions.
        out.append(pill("zen/session-pill", width: 560, height: 560, more: { model in
            model.replaceFixture(with: Fixtures.withSessions(model.currentDomain, count: 15))
            model.select(sessionID: "s1")
            model.sessionPill.hover.adopt(SessionPillModel.flyoutID)
        }))
        // Typing: the list narrowed to the sessions a word names.
        out.append(pill("pill/filter-560", width: 560, more: { model in
            model.replaceFixture(with: Fixtures.withSessions(model.currentDomain, count: 15))
            model.select(sessionID: "s1")
            model.sessionPill.picker = SessionPillPicker(filtering: true)
            var picker = model.sessionPill.picker
            for letter in "the" {
                _ = picker.handle(KeyStroke(String(letter)), ids: [], start: nil)
            }
            model.sessionPill.picker = picker
            model.sessionPill.hover.adopt(SessionPillModel.flyoutID)
        }))
        // Another view: the pill names it, and the popover marks it.
        out.append(pill("pill/browse-480", width: 480, more: { model in
            model.perform(CommandInvocation(name: "view.browse"))
        }))
        return out
    }()
}
