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
