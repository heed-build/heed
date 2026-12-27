import CoreGraphics
import Foundation
import HeedCore

/// Zen's flat page, as the docs show it (`zen/flat`), and, with `HEED_ZEN_BUILD=1`, the review sheet of the build:
/// each state of design round 4 at the widths the design draws, light and dark (`HEED_SHOTS_APPEARANCE=light`).
extension Shots {
    static var zen: [Shot] {
        var shots = [Shot(
            id: "zen/flat", size: CGSize(width: 1440, height: 760), keys: "zQ", prepare: plans("zen"), fixture: "zen"
        )]
        // The roomy ladder (design round 6, variant A): each fixture at the widths where the form changes, and INSERT.
        // `HEED_SHOTS_ONLY=zen/roomy-` renders them; they are for the review sheet, not the docs.
        if ProcessInfo.processInfo.environment["HEED_ZEN_ROOMY"] == "1" {
            let fixtures = ["zen", "zen-prs", "zen-asking", "zen-failing", "zen-plan", "zen-12"]
            for fixture in fixtures {
                for width in [2056, 1728, 1440, 1336, 1280, 1100] {
                    shots.append(Shot(
                        id: "zen/roomy-\(fixture)-\(width)", size: CGSize(width: width, height: 820),
                        keys: fixture == "zen-asking" ? "jzQ" : "zQ", prepare: plans(fixture), fixture: fixture
                    ))
                }
            }
            for width in [2056, 1440, 1100] {
                shots.append(Shot(
                    id: "zen/roomy-insert-\(width)", size: CGSize(width: width, height: 820), keys: "zQi",
                    prepare: plans("zen"), fixture: "zen"
                ))
            }
        }
        // The split and Run build (`HEED_SHOTS_ONLY=zen/splitrun-`): each width with one, two and three panes side by
        // side, the Run control's states, and the session list closed and open.
        if ProcessInfo.processInfo.environment["HEED_ZEN_SPLITRUN"] == "1" {
            for width in [2056, 1728, 1440] {
                for (panes, fixture) in [(1, "zen"), (2, "zen-split"), (3, "zen-split3")] {
                    shots.append(Shot(
                        id: "zen/splitrun-\(width)-\(panes)p", size: CGSize(width: width, height: 760), keys: "zQ",
                        prepare: plans(fixture), fixture: fixture
                    ))
                }
            }
            let runs: [(String, RunControlShot)] = [
                ("idle", .idle), ("running", .running), ("passed", .passed), ("failed", .failed), ("none", .none),
            ]
            for (name, state) in runs {
                shots.append(Shot(
                    id: "zen/splitrun-run-\(name)", size: CGSize(width: 1440, height: 760), keys: "zQ",
                    prepare: { model in
                        model.agentPlans = Fixtures.zenPlans(now: ShotRunner.instant, scene: "zen")
                        withRunControl(state)(model)
                    },
                    fixture: "zen"
                ))
            }
            for open in [false, true] {
                shots.append(Shot(
                    id: "zen/splitrun-sessions-\(open ? "open" : "closed")", size: CGSize(width: 1440, height: 760),
                    keys: "zQ",
                    prepare: { model in
                        model.agentPlans = Fixtures.zenPlans(now: ShotRunner.instant, scene: "zen-12")
                        if open { model.toggleRailFold(ZenSessionRail.expandKey) }
                    },
                    fixture: "zen-12"
                ))
            }
        }
        guard ProcessInfo.processInfo.environment["HEED_ZEN_BUILD"] == "1" else { return shots }
        let widths: [(Int, Int)] = [(1440, 760), (1100, 700), (900, 640), (800, 640), (720, 640)]
        for (width, height) in widths {
            shots.append(Shot(
                id: "zen/build-working-\(width)", size: CGSize(width: width, height: height), keys: "zQ",
                prepare: plans("zen"), fixture: "zen"
            ))
        }
        let states: [(String, String, String)] = [
            ("asking", "zen-asking", "jzQ"), ("failing", "zen-failing", "zQ"), ("plan", "zen-plan", "zQ"),
            ("sessions", "zen-12", "zQ"), ("pulls", "zen-prs", "zQ"), ("insert", "zen", "zQi"),
        ]
        for (name, fixture, keys) in states {
            shots.append(Shot(
                id: "zen/build-\(name)-1440", size: CGSize(width: 1440, height: 760), keys: keys,
                prepare: plans(fixture), fixture: fixture
            ))
        }
        // The context rail's closed PRs and issues, folded (as it opens) and then both open.
        shots.append(Shot(
            id: "zen/build-groups-folded-1440", size: CGSize(width: 1440, height: 760), keys: "zQ",
            prepare: plans("zen-prs"), fixture: "zen-prs"
        ))
        shots.append(Shot(
            id: "zen/build-groups-open-1440", size: CGSize(width: 1440, height: 760), keys: "zQ",
            prepare: { model in
                model.agentPlans = Fixtures.zenPlans(now: ShotRunner.instant, scene: "zen-prs")
                for group in ZenGroup.allCases {
                    model.toggleRailFold(group.foldKey(session: "s1"))
                }
            },
            fixture: "zen-prs"
        ))
        // Two panes in a tab: the split the owner saw jump, with the focus on the first pane and then on the second,
        // in Zen and in the classic window.
        for (name, keys) in [
            ("split-a", "zQ"), ("split-b", "zQ<C-w>l"), ("split-classic-a", ""), ("split-classic-b", "<C-w>l"),
        ] {
            shots.append(Shot(
                id: "zen/build-\(name)-1440", size: CGSize(width: 1440, height: 760), keys: keys,
                prepare: plans("zen-split"), fixture: "zen-split"
            ))
        }
        shots.append(Shot(
            id: "zen/build-insert-900", size: CGSize(width: 900, height: 640), keys: "zQi", prepare: plans("zen"),
            fixture: "zen"
        ))
        return shots
    }

    /// The nine-step plans of the fake world, for the shots (the app's fixture run seeds them itself).
    private static func plans(_ fixture: String) -> @MainActor (AppModel) -> Void {
        { model in model.agentPlans = Fixtures.zenPlans(now: ShotRunner.instant, scene: fixture) }
    }
}
