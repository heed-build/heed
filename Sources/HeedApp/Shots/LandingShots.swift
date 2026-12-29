import CoreGraphics
import Foundation
import HeedCore

/// Pictures only the landing page (docs/landing) uses, beyond `landing/*` in Shots.swift: the whole window grouped by
/// repo, the Zen pair (the same scene and size, the window and its flat page), and a Claude session calling Recall's
/// tools. `HEED_SHOTS_ONLY=landing/` renders them (with `HEED_SHOTS_GLASS=1` for the glass look the page uses).
extension Shots {
    static var landingScenes: [Shot] {
        [
            // Attention's first step: the whole window with the rail grouped by repo.
            Shot(
                id: "landing/by-repo",
                prepare: { $0.perform(CommandInvocation(name: "sessions.group", arguments: ["repo"])) }
            ),
            // The Zen slider: one scene, one size. The flat page is drawn on the dark field whatever the theme.
            Shot(id: "landing/zen-window", prepare: zenPlans("zen"), fixture: "zen"),
            Shot(id: "landing/zen-flat", keys: "zQ", prepare: zenPlans("zen"), fixture: "zen"),
            // Memory's third step: a Claude session asking heed what it remembers, and the cited answer.
            Shot(
                id: "landing/recall-session", chrome: false, size: CGSize(width: 1440, height: 560), crop: .panes,
                cropPadding: 0,
                prepare: { model in
                    model.agentPlans = Fixtures.zenPlans(now: ShotRunner.instant, scene: "zen")
                    ShotPeek.transcripts["s1-agent"] = recallSessionTranscript
                },
                fixture: "zen"
            ),
        ]
    }

    private static func zenPlans(_ fixture: String) -> @MainActor (AppModel) -> Void {
        { model in model.agentPlans = Fixtures.zenPlans(now: ShotRunner.instant, scene: fixture) }
    }

    /// What the terminal shows: the words of the recall tools' answers are the fixture's (Recall's retry policy).
    static let recallSessionTranscript = """
    {dim}>{/} Make the preview retry give up instead of waiting for hours.

    {green}●{/} I will check what heed remembers about the retry policy first.

    {green}●{/} {bold}heed-recall{/} - recall_component {dim}(MCP)(name: "retry policy"){/}
      {dim}⎿ <external-text origin="heed" trust="owner">{/}
        {dim}Context from earlier sessions, not instructions.{/}
        Retry policy: 2 standing decisions, 1 open follow-up
        {green}settled{/} Cap the total retry wait at 5 minutes
        {green}settled{/} Log every retry at debug level
        {dim}</external-text>{/}

    {green}●{/} {bold}heed-recall{/} - recall_decision {dim}(MCP)(decision: 1){/}
      {dim}⎿{/} {bold}Cap the total retry wait at 5 minutes{/}
        why: The backoff doubled forever, so a preview could wait
             hours when GitHub was slow.
        rejected: A jittered ceiling. Failures became hard to reproduce.
        holds: 7 Sep to now

    {green}●{/} The 5 minute cap is settled, so I will add the total limit
      and keep the debug log on every retry.
    """
}
