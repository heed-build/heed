import CoreGraphics
import HeedCore

/// The title bar's slot in every view and the status bar in each mode, for the design review
/// (`HEED_SHOTS_ONLY=toolbar/ HEED_SHOTS=<dir> [HEED_SHOTS_APPEARANCE=light]`, 2x): the `toolbar/slot-<view>-<width>`
/// crops of the title bar, the `toolbar/bar-<width>-<mode>` crops of the status bar, and the Run in each state at
/// the narrow widths, where it has folded into the `⋯`.
extension Shots {
    private static func toolbarShot(
        _ id: String, width: Double, view: String? = nil, keys: String = "", crop: ShotRegion,
        more: (@MainActor (AppModel) -> Void)? = nil
    ) -> Shot {
        Shot(
            id: id, size: CGSize(width: width, height: 720), keys: keys, crop: crop, cropPadding: 0,
            prepare: { model in
                model.windowMeasured(CGSize(width: width, height: 720))
                if let view { model.perform(CommandInvocation(name: view)) }
                more?(model)
            }
        )
    }

    static let toolbar: [Shot] = {
        var out: [Shot] = []
        let views: [(String, String?)] = [
            ("sessions", "view.sessions"), ("browse", "view.browse"), ("goals", "view.goals"),
            ("recall", "view.recall"), ("insights", "view.insights"), ("settings", "settings.open"),
        ]
        for width in [1440.0, 1000, 720, 560] as [Double] {
            for (name, command) in views {
                out.append(toolbarShot(
                    "toolbar/slot-\(name)-\(Int(width))", width: width, view: command, crop: .titleBar,
                    more: name == "sessions" ? withRunControl(.failed) : nil
                ))
            }
        }
        // Run's states at the widths where the word has gone and where the slot has folded into the ⋯.
        for width in [1440.0, 720, 560, 480, 400] as [Double] {
            for (name, state) in [("idle", RunControlShot.idle), ("running", .running), ("failed", .failed)] {
                out.append(toolbarShot(
                    "toolbar/run-\(name)-\(Int(width))", width: width, crop: .titleBar, more: withRunControl(state)
                ))
            }
        }
        for width in [1440.0, 900] as [Double] {
            for (name, keys) in [("normal", ""), ("insert", "i"), ("command", ":")] {
                out.append(toolbarShot(
                    "toolbar/bar-\(Int(width))-\(name)", width: width, keys: keys, crop: .statusBar
                ))
            }
        }
        return out
    }()
}
