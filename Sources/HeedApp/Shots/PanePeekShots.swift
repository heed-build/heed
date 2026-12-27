import CoreGraphics
import HeedCore

/// Split panes in a narrow window (`PanePresentation`): stacked one above the other when the window is tall enough,
/// otherwise the focused pane fills the area and the others are a strip each.
/// `HEED_SHOTS_ONLY=narrow/panes HEED_SHOTS=<dir> [HEED_SHOTS_APPEARANCE=light]`, 2x, for the design review;
/// `sessions/panes-folded` is the docs'.
extension Shots {
    /// One tab of a claude pane and a zsh pane (the fake world's first session), as the photos show it.
    private static func panes(
        _ id: String, width: Double, height: Double = 640, session: String = "s1", focus: String? = nil,
        output: [String] = [], third: Bool = false, crop: ShotRegion? = nil
    ) -> Shot {
        Shot(
            id: id, size: CGSize(width: width, height: height), crop: crop, cropPadding: 0,
            prepare: { model in
                model.windowMeasured(CGSize(width: width, height: height))
                model.select(sessionID: session)
                model.updateLayout { $0.tabs = Array($0.tabs.prefix(1)) }
                if third {
                    let directory = model.currentTab?.tree.panes.first?.directory ?? "/"
                    model.updateTab {
                        let agent = $0.focused
                        $0.split(.horizontal, with: PaneSpec(
                            id: "\(session)-tests", role: .task, title: "tests", directory: directory
                        ))
                        $0.focused = agent
                    }
                }
                if let focus { model.focusPane("\(session)-\(focus)") }
                ShotPeek.folds = true
                ShotPeek.output = Set(output.map { "\(session)-\($0)" })
            }
        )
    }

    static let panePeek: [Shot] = {
        var out: [Shot] = []
        for width in [900.0, 720, 560, 400] as [Double] {
            out.append(panes("narrow/panes-\(Int(width))", width: width, output: ["shell"]))
        }
        // A hidden pane that needs you, and one with new output, as design round 5 draws them.
        out.append(panes("narrow/panes-asks-560", width: 560, session: "s3", focus: "shell"))
        out.append(panes("narrow/panes-output-560", width: 560, focus: "agent", output: ["shell"]))
        out.append(panes("narrow/panes-three-560", width: 560, output: ["shell"], third: true))
        out.append(panes("narrow/panes-wide-1800", width: 1800, height: 760))
        out.append(panes("sessions/panes-folded", width: 560, output: ["shell"], crop: .center))
        // Tall enough: the panes stack, each full width, rather than fold to one and a strip.
        for width in [720.0, 560, 400] as [Double] {
            out.append(panes("narrow/panes-stack-\(Int(width))x900", width: width, height: 900, output: ["shell"]))
        }
        out.append(panes("narrow/panes-stack-400x520", width: 400, height: 520, output: ["shell"]))
        out.append(panes("narrow/panes-stack-three-560x900", width: 560, height: 900, third: true))
        // Too short for every pane to keep its rows: back to the focused pane and a strip each.
        out.append(panes("narrow/panes-stack-short-400x420", width: 400, height: 420, output: ["shell"]))
        return out
    }()
}
