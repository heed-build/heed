import CoreGraphics
import Foundation
import HeedCore

/// The fit check for narrow windows (`HEED_SHOTS_ONLY=fit/`): every narrow state at 360, 400, 480, 560 and 720, with
/// the panes folding as they do in the app, and each shot fails when a named region (the islands, the bars, the strip
/// of tabs) reaches past the window. `HEED_SHOTS_ONLY=fit/ HEED_SHOTS=<dir> .build/debug/HeedApp` prints `OVERFLOW`
/// lines for what does not fit; the design review's before/after shots are `fit/sheet-*` and `fit/two-pane-*`.
extension Shots {
    private static func fit(
        _ id: String, width: Double, height: Double = 700, variant: String = "next-three", keys: String = "",
        snap: DrawerSnap = .rest, one tab: Bool = false, more: (@MainActor (AppModel) -> Void)? = nil
    ) -> Shot {
        Shot(
            id: id, size: CGSize(width: width, height: height), keys: keys,
            prepare: { model in
                model.windowMeasured(CGSize(width: width, height: height))
                model.seedNarrowRailFixture(variant)
                model.narrowRail.snap = snap
                if tab { model.updateLayout { $0.tabs = Array($0.tabs.prefix(1)) } }
                ShotPeek.folds = true
                more?(model)
            },
            audit: true
        )
    }

    static let narrowFit: [Shot] = {
        guard ProcessInfo.processInfo.environment["HEED_SHOTS_ONLY"]?.hasPrefix("fit/") == true else { return [] }
        var out: [Shot] = []
        for width in [360.0, 400, 480, 560, 720] {
            let n = Int(width)
            out.append(fit("fit/rest-\(n)", width: width))
            out.append(fit("fit/card-\(n)", width: width, snap: .card))
            out.append(fit("fit/sheet-\(n)", width: width, snap: .full))
            out.append(fit("fit/sheet-one-tab-\(n)", width: width, snap: .full, one: true))
            out.append(fit("fit/two-pane-\(n)", width: width, one: true))
            out.append(fit("fit/strip-\(n)", width: width))
            out.append(fit("fit/zen-\(n)", width: width, keys: "zQ"))
            out.append(fit("fit/diff-\(n)", width: width, keys: "gd"))
            out.append(fit("fit/plan-\(n)", width: width, keys: "<C-w>p", more: { $0.seedFixturePlans() }))
            out.append(fit("fit/pill-\(n)", width: width, more: { model in
                model.replaceFixture(with: Fixtures.withSessions(model.currentDomain, count: 15))
                model.select(sessionID: "s1")
                model.sessionPill.hover.adopt(SessionPillModel.flyoutID)
            }))
            out.append(fit("fit/helper-\(n)", width: width, more: { model in
                model.openLooseEndsPane(model.currentSession!, items: Fixtures.sideLooseEnds())
            }))
        }
        // The diff overlay below 900: the list of files, one file, and back to the list (the cursor on that file).
        for width in [360.0, 400, 480, 560, 720, 880, 1000] {
            let n = Int(width)
            out.append(fit("fit/diff-list-\(n)", width: width, variant: "next-failing", keys: "gd"))
            out.append(fit("fit/diff-file-\(n)", width: width, variant: "next-failing", keys: "gdj<CR>"))
            out.append(fit("fit/diff-back-\(n)", width: width, variant: "next-failing", keys: "gdj<CR><Esc>"))
        }
        for width in [760.0, 800, 1000] {
            out.append(fit("fit/strip-\(Int(width))", width: width))
        }
        return out
    }()
}
