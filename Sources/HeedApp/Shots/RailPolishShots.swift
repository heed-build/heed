import CoreGraphics
import Foundation
import HeedCore

/// The collapsed rails' hover flyouts, the collapsed Sessions rail in creation order and ⌃Tab's switcher, for the
/// design
/// review: `HEED_SHOTS_ONLY=polish/ HEED_SHOTS=<dir> [HEED_SHOTS_APPEARANCE=light]`. A flyout the pointer opened looks
/// the same as one a key opened, so these set it directly.
extension Shots {
    private static func polish(
        _ id: String, width: Double, height: Double = 700, variant: String = "base", keys: String = "",
        crop: ShotRegion? = nil, padding: CGFloat = 0, more: (@MainActor (AppModel) -> Void)? = nil
    ) -> Shot {
        Shot(
            id: id, size: CGSize(width: width, height: height), keys: keys, crop: crop, cropPadding: padding,
            prepare: { model in
                model.windowMeasured(CGSize(width: width, height: height))
                model.seedNarrowRailFixture(variant)
                more?(model)
            }
        )
    }

    static let railPolish: [Shot] = {
        var out: [Shot] = []
        // The right strip: a glyph's flyout by the pointer resting on it.
        for width in [1000.0, 800] as [Double] {
            out.append(polish(
                "polish/strip-\(Int(width))-hover-pulls",
                width: width,
                more: { $0.snapshotHover("pulls") }
            ))
            out.append(polish(
                "polish/strip-\(Int(width))-hover-summary",
                width: width,
                more: { $0.snapshotHover("summary") }
            ))
        }
        // The collapsed Sessions rail with thirteen sessions, at rest and with the pointer on a session that asks.
        out.append(polish("polish/rail-13", width: 1000, height: 820, variant: "thirteen", keys: "zs"))
        out.append(polish(
            "polish/rail-13-hover", width: 1000, height: 820, variant: "thirteen",
            more: { model in
                model.toggleSidebar()
                if let asking = model.sessions.first(where: { $0.state.state == .asking }) {
                    model.snapshotHover(asking.id)
                }
            }
        ))
        out.append(polish("polish/rail-13-short", width: 1000, height: 520, variant: "thirteen", keys: "zs"))
        // ⌃Tab held: the walk stands on the third session of the order.
        out.append(polish("polish/switcher", width: 1000, height: 700, variant: "thirteen", keys: "<C-Tab><C-Tab>"))
        // The Sort by menu grouped by repo (Recent, Name, Created), and the collapsed rail with a session created just
        // now
        // on top: the order is by creation, so choosing a session never moves a tile.
        out.append(polish(
            "polish/sort-created-menu", width: 1000, height: 700, variant: "thirteen",
            keys: typed(":sessions.group repo") + "<CR>" + typed(":sessions.sort created") + "<CR>"
                + typed(":sessions.menu sort") + "<CR>",
            crop: .sidebar
        ))
        out.append(polish(
            "polish/sort-created-rail", width: 1000, height: 820, variant: "thirteen", keys: "zs",
            more: { model in
                guard var fresh = model.sessions.first else { return }
                fresh.id = "zz-fresh"
                fresh.title = "Fresh session"
                fresh.branch = "fresh"
                fresh.createdAt = Date()
                fresh.lastTouched = nil
                model.commit(.sessionUpserted(fresh))
            }
        ))
        // The bare strip with a flyout open, and the collapsed rail: the 44 pt strip's glyphs share one size.
        out.append(polish(
            "polish/strip-bare-flyout", width: 1000, height: 700, variant: "thirteen",
            more: { $0.snapshotHover("pulls") }
        ))
        out.append(polish("polish/switcher-insert", width: 800, height: 600, variant: "base", keys: "<C-Tab>"))
        return out
    }()
}
