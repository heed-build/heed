import Foundation

/// What the fixture panes show in screenshots (shot mode draws these instead of starting a shell), keyed by pane id.
/// Markup: `{dim}`, `{bold}`, `{green}`, `{blue}`, `{amber}`, `{red}`, `{violet}` start a style, `{/}` ends it.
public extension Fixtures {
    static let transcripts: [String: String] = [
        // The Run control's `test` in the picker's detail pane.
        "rc-test": """
        $ mise run test
        Build succeeded.
        Passed RedirectFileTests.FollowsOneHop
        Passed AnchorMapTests.SlugAware
        Passed 124 tests in 58 s
        """,
        // The Runs card's tabs on the anchors session: a test that is running, one that failed, two that passed.
        "run-test-live": """
        {dim}[test]{/} dotnet test --no-restore
        Build succeeded.
        {green}Passed{/} RedirectFileTests.FollowsOneHop
        {green}Passed{/} AnchorMapTests.SlugAware
        {dim}… 148 passed so far{/}
        """,
        "run-test-failed": """
        {red}Failed{/} RedirectFileTests.RenamedTwice
        {dim}Expected: /guide/moved · Actual: /guide/old{/}
        {red}Failed{/} RedirectFileTests.EmptyTarget

        Failed! - Failed: 2, Passed: 210, Skipped: 0
        """,
        "run-lint": """
        {dim}[lint]{/} dotnet format --verify-no-changes
        {green}Format verified.{/}
        """,
        "run-docs": """
        {dim}[docs]{/} make docs
        Built 212 pages in 4.1 s
        """,
        "s1-agent": """
        {bold}claude{/} {dim}· fix-anchors-redirects{/}

        {bold}>{/} Fix broken anchors in redirects.yml.
          Every target must hit a heading.

        {violet}●{/} Making anchor lookups slug-aware,
          then adding moved-page fixtures.

        {green}●{/} {bold}Update{/}(RedirectFile.cs)
          {dim}⎿ 4 additions, 2 removals{/}

        {green}●{/} {bold}Write{/}(moved-page.yml)
          {dim}⎿ Wrote 18 lines{/}

        {blue}●{/} {bold}Bash{/}(dotnet test)
          {dim}⎿ 212 passed, 0 failed so far{/}

        {amber}✻ Running tests… (14m · esc){/}
        """,
        "s1-shell": """
        {green}you@mac{/} {blue}fix-anchors{/} % git status -s
         M src/…/RedirectFile.cs
        ?? tests/redirects/moved-page.yml
        {green}you@mac{/} {blue}fix-anchors{/} % ▌
        """,
        "s1-tests": """
        {dim}dotnet watch ⌚ Started{/}
          Passed! Failed: 0, Passed: 212
        {dim}dotnet watch ⌚ Waiting for changes{/}
        """,
        "s2-agent": """
        {bold}>{/} Add a cross-link validator for
          assembled docs.

        {green}●{/} {bold}Write{/}(CrossLinks/Validator.cs)
          {dim}⎿ Wrote 96 lines{/}

        {amber}Bash command{/}
          dotnet publish -c Release
          src/docs-assembler

        {bold}Do you want to proceed?{/}
        {amber}❯ 1. Yes{/}
          2. Yes, don't ask again for this
          3. No, tell Claude what to do
        """,
        "s3-agent": """
        {bold}codex{/} {dim}· ingest-backpressure{/}

        Three questions before I change
        the stage:

          {violet}1.{/} Block producers when the buffer
             is full, or drop the oldest?
          {violet}2.{/} Is 10k events a good default?
          {violet}3.{/} Add a metric for time blocked?

        {dim}› answer, or press enter to let me choose{/}
        """,
        "s4-agent": """
        {bold}>{/} Arrowheads detach at small zoom.

        {green}●{/} {bold}Read{/}(Sequence/Arrow.cs)
        {green}●{/} {bold}Update{/}(Sequence/Arrow.cs)
          {dim}⎿ 7 additions, 3 removals{/}

        {amber}✻ Editing… (3m · esc to interrupt){/}
        """,
        "s5-agent": """
        {green}●{/} PR #412 is approved and checks
          pass. Nothing left to do.

        {dim}Total cost: $0.42 · 18 turns{/}
        """,
        "c1-agent": """
        {bold}claude{/} {dim}· chat · scratch{/}

        {bold}>{/} What cron line runs a job at nine
          on weekdays?

        {violet}●{/} {bold}0 9 * * 1-5{/} runs at 09:00,
          Monday to Friday.

          Cron uses the machine's timezone.
          Which timezone should it be in?

        {dim}› answer, or press enter to keep the local one{/}
        """,
        "c3-agent": """
        {bold}claude{/} {dim}· chat · receipts{/}

        {bold}>{/} Sort the PDFs in this folder into
          one folder per month.

        {green}●{/} {bold}Bash{/}(mkdir 2026-08 2026-09 2026-10)
        {blue}●{/} {bold}Bash{/}(mv … 2026-09/)
          {dim}⎿ 14 files moved{/}

        {amber}✻ Moving files… (1m · esc){/}
        """,
        "s6-agent": """
        {bold}opencode{/} {dim}· docs-nav-spike{/}

        {dim}idle · waiting for your next prompt{/}
        """,
    ]

    /// A pane without a transcript: a quiet prompt in its directory.
    static func prompt(for pane: PaneSpec) -> String {
        let folder = (pane.directory as NSString).lastPathComponent
        return "{green}you@mac{/} {blue}\(folder){/} % ▌"
    }
}
