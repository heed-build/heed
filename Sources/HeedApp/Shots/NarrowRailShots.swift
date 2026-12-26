import CoreGraphics
import HeedCore

/// The narrow right rail, the bar beside it and the pane and title buttons (`mise run shots` writes the docs' ones; the
/// `narrow/` ones are for the design review: `HEED_SHOTS_ONLY=narrow/ HEED_SHOTS=<dir> [HEED_SHOTS_APPEARANCE=light]`).
extension Shots {
    /// A window of `width` by `height` with the rail's world: the keys wait for the measured size, like a real window.
    private static func narrow(
        _ id: String, width: Double, height: Double = 640, variant: String = "base", keys: String = "",
        snap: DrawerSnap = .rest, crop: ShotRegion? = nil, padding: CGFloat = 0,
        more: (@MainActor (AppModel) -> Void)? = nil
    ) -> Shot {
        Shot(
            id: id, size: CGSize(width: width, height: height), keys: keys, crop: crop, cropPadding: padding,
            prepare: { model in
                model.windowMeasured(CGSize(width: width, height: height))
                model.seedNarrowRailFixture(variant)
                model.narrowRail.snap = snap
                more?(model)
            }
        )
    }

    static let narrowRail: [Shot] = {
        // The docs' (`docs/zen/index.md`).
        var out: [Shot] = [
            narrow("zen/rail-strip", width: 1000, keys: "zAj<CR>"),
            narrow("zen/rail-drawer", width: 560, snap: .card),
            narrow("zen/rail-handle", width: 560, crop: .inspector, padding: 4),
        ]
        // The strip, at rest and with a card open (the first is the Pull requests flyout by keys: zA, j, ↩).
        for width in [1000.0, 800] as [Double] {
            out.append(narrow("narrow/strip-\(Int(width))", width: width))
            out.append(narrow("narrow/strip-\(Int(width))-pulls", width: width, keys: "zAj<CR>"))
            out.append(narrow("narrow/strip-\(Int(width))-summary", width: width, keys: "zA<CR>"))
        }
        out.append(narrow("narrow/strip-800-ports", width: 800, keys: "zAjjj<CR>"))
        out.append(narrow("narrow/strip-800-loose", width: 800, keys: "zAjjjj<CR>"))
        // The drawer: rest, card, full, at each width.
        for width in [700.0, 560, 480, 400] as [Double] {
            for snap in [DrawerSnap.rest, .card, .full] {
                out.append(narrow("narrow/drawer-\(Int(width))-\(snap.rawValue)", width: width, snap: snap))
            }
        }
        // The handle in every state, at 560 (and 400 for the two-chip line): a crop of the drawer at rest.
        for (name, variant) in [
            ("base", "base"),
            ("asks", "asks"),
            ("many", "many"),
            ("error", "error"),
            ("empty", "empty"),
        ] {
            out.append(narrow("narrow/handle-\(name)-560", width: 560, variant: variant, crop: .inspector, padding: 4))
            out.append(narrow("narrow/handle-\(name)-400", width: 400, variant: variant, crop: .inspector, padding: 4))
        }
        out.append(narrow("narrow/handle-base-720", width: 720, crop: .inspector, padding: 4))
        out.append(narrow("narrow/handle-base-480", width: 480, crop: .inspector, padding: 4))
        // The drawer's content in its stress cases.
        out.append(narrow("narrow/drawer-480-many-card", width: 480, variant: "many", snap: .card))
        out.append(narrow("narrow/drawer-400-asks-card", width: 400, variant: "asks", snap: .card))
        out.append(narrow("narrow/drawer-560-error-card", width: 560, variant: "error", snap: .card))
        out.append(narrow("narrow/drawer-560-empty-card", width: 560, variant: "empty", snap: .card))
        // The next-up card with the review round's real data, at the four widths (`build-narrow-drawer` compares them
        // with the design's r10-D); the sheet; the diff overlay at narrow widths.
        for name in ["ask", "failing", "loose", "three", "ready", "idle"] {
            for width in [700.0, 560, 480, 400] as [Double] {
                out.append(narrow(
                    "narrow/next-\(name)-\(Int(width))", width: width, height: 720, variant: "next-\(name)", snap: .card
                ))
            }
        }
        for width in [700.0, 560, 480, 400] as [Double] {
            out.append(narrow(
                "narrow/next-sheet-\(Int(width))", width: width, height: 720, variant: "next-three", snap: .full
            ))
            out.append(narrow(
                "narrow/next-sheet82-\(Int(width))",
                width: width,
                height: 720,
                variant: "next-failing",
                snap: .full
            ))
            out.append(narrow(
                "narrow/next-diff-\(Int(width))",
                width: width,
                height: 720,
                variant: "next-failing",
                keys: "gd"
            ))
        }
        // The bar: beside a strip (the pair), beside the handle (none), and with no form on screen (the whole).
        for width in [1000.0, 800] as [Double] {
            out.append(narrow("narrow/bar-\(Int(width))", width: width, crop: .statusBar, padding: 6))
            out.append(narrow("narrow/bar-\(Int(width))-whole", width: width, keys: "zi", crop: .statusBar, padding: 6))
        }
        for width in [560.0, 400] as [Double] {
            out.append(narrow("narrow/bar-\(Int(width))", width: width, crop: .statusBar, padding: 6))
            out.append(narrow("narrow/bar-\(Int(width))-whole", width: width, keys: "zi", crop: .statusBar, padding: 6))
        }
        // Pane header: the plan button with the plan hidden, then open; the title bar's Zen button.
        out.append(narrow(
            "narrow/pane-plan-hidden",
            width: 1000,
            crop: .panes,
            padding: 0,
            more: { $0.seedFixturePlans() }
        ))
        out.append(narrow(
            "narrow/pane-plan-open", width: 1000, keys: "<C-w>p", crop: .panes, padding: 0,
            more: { $0.seedFixturePlans() }
        ))
        out.append(narrow("narrow/title-1000", width: 1000, crop: .titleBar, padding: 4))
        out.append(narrow("narrow/title-800", width: 800, crop: .titleBar, padding: 4))
        out.append(narrow("narrow/title-560", width: 560, crop: .titleBar, padding: 4))
        out.append(narrow("narrow/title-400", width: 400, crop: .titleBar, padding: 4))
        out.append(narrow("narrow/title-360", width: 360, crop: .titleBar, padding: 4))
        return out
    }()
}
