import CoreGraphics
import HeedCore

/// Every flyout against its anchor, for the design review: `HEED_SHOTS_ONLY=anchor/ HEED_SHOTS=<dir>
/// [HEED_SHOTS_APPEARANCE=light]`. Set by state, as the pointer resting on the glyph would.
extension Shots {
    private static func anchored(
        _ id: String, width: Double, height: Double = 700, variant: String = "base",
        more: (@MainActor (AppModel) -> Void)? = nil
    ) -> Shot {
        Shot(
            id: id, size: CGSize(width: width, height: height),
            prepare: { model in
                model.windowMeasured(CGSize(width: width, height: height))
                model.seedNarrowRailFixture(variant)
                more?(model)
            }
        )
    }

    static let flyoutAnchor: [Shot] = {
        var out: [Shot] = []
        for width in [1000.0, 800] as [Double] {
            for kind in ["summary", "pulls", "ports"] {
                out.append(anchored(
                    "anchor/strip-\(Int(width))-\(kind)",
                    width: width,
                    more: { $0.snapshotHover(kind) }
                ))
            }
        }
        out.append(anchored("anchor/rail", width: 1000, height: 820, variant: "thirteen", more: { model in
            model.toggleSidebar()
            if let asking = model.sessions.first(where: { $0.state.state == .asking }) {
                model.snapshotHover(asking.id)
            }
        }))
        out.append(anchored("anchor/pill", width: 560, variant: "base", more: { model in
            model.replaceFixture(with: Fixtures.withSessions(model.currentDomain, count: 15))
            model.select(sessionID: "s1")
            model.sessionPill.hover.adopt(SessionPillModel.flyoutID)
        }))
        return out
    }()
}
