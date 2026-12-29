import HeedCore
import SwiftUI

/// Every screenshot in the docs, generated from the fake world by `mise run shots`. A shot's id is its path under
/// docs/images/shots; pages reference them as `../images/shots/<id>.png`.
@MainActor
enum Shots {
    static let all: [Shot] = landing + home + gettingStarted + concepts + sessions + chats + startWork + agents +
        pilot +
        hosts +
        github + browse + howWeWork + undoesDecision +
        worktrees
        + diff + history + goals + log + keyboard + outside + configuration + personaShots + settingsCrops +
        modelCards + toolchain + recall +
        elements + zen + landingScenes + narrowRail + railPolish + flyoutAnchor + sessionPill + toolbar + panePeek +
        narrowFit

    /// Types a sentence (spaces become <Space>).
    static func typed(_ text: String) -> String {
        text.replacingOccurrences(of: " ", with: "<Space>")
    }

    /// The first session in twelve repos, some with an open PR, some with files not committed (the repos popover for
    /// many).
    static func glanceManyRepos(_ model: AppModel) {
        guard var session = model.sessions.first(where: { $0.id == "s1" }) else { return }
        let names = [
            ("acme", "docs-website"), ("umbrella", "ingest"), ("globex", "markgraph"), ("initech", "editor-rules"),
            ("acme", "snapshots"), ("acme", "silk"), ("acme", "judy"), ("acme", "assembly-differ"),
            ("acme", "argh"), ("acme", "mermaider"), ("acme", "reel"),
        ]
        session.repos = [Repo(org: "acme", name: "docs-toolkit")] + names.map { Repo(org: $0.0, name: $0.1) }
        model.commit(.sessionUpserted(session))
    }

    static let firstRunReport = FirstRunReport(
        githubUser: "you",
        agents: [
            .init(name: "claude", path: "/Users/you/.local/bin/claude"),
            .init(name: "codex", path: "/opt/homebrew/bin/codex"),
            .init(name: "cursor", path: nil), .init(name: "pi", path: nil),
            .init(name: "opencode", path: "/opt/homebrew/bin/opencode"), .init(name: "gemini", path: nil),
        ],
        tools: ToolReport(
            shell: "/opt/homebrew/bin/fish", shellPath: ["/opt/homebrew/bin", "/usr/bin"],
            searchPath: ["/opt/homebrew/bin", "/usr/bin", "/bin"],
            tools: [
                ResolvedTool(
                    name: "git",
                    path: "/opt/homebrew/bin/git",
                    version: "git version 2.51.0",
                    source: .loginShell,
                    problem: nil
                ),
                ResolvedTool(
                    name: "gh",
                    path: "/opt/homebrew/bin/gh",
                    version: "gh version 2.96.0",
                    source: .loginShell,
                    problem: nil
                ),
            ]
        )
    )

    static let gettingStarted: [Shot] = [
        Shot(id: "getting-started/first-run", crop: .dialog, prepare: { $0.showFirstRun(report: firstRunReport) }),
        // A first launch with nothing yet: the sidebar's first steps, clickable.
        Shot(id: "getting-started/empty", size: CGSize(width: 1440, height: 760), crop: .sidebar, fixture: "empty"),
        // The tour on its fourth step: the banner, the spotlight on what needs you, the card, the TUTOR pill.
        Shot(id: "getting-started/tutor", prepare: { $0.beginTutor(lesson: "tour", step: 3) }),
        // The title bar's reminder, until the tour is done.
        Shot(id: "getting-started/tutor-reminder", crop: .titleBar, prepare: { $0.tutorReminderInShots = true }),
        // Every terminal of a session exited: delete it, close it, or keep it.
        Shot(id: "sessions/all-closed", crop: .confirm, prepare: { model in
            model.panesEnded(Set(model.currentTabs.flatMap(\.tree.panes).map(\.id)))
        }),
        Shot(
            id: "getting-started/tutor-picker",
            crop: .dialog,
            prepare: { $0.perform(CommandInvocation(name: "tutor")) }
        ),
        Shot(
            id: "getting-started/tutor-nudge", keys: "q", crop: .tutorCard,
            prepare: { $0.beginTutor(lesson: "tour", step: 0) }
        ),
        Shot(
            id: "getting-started/tutor-done", keys: "i<S-Esc>", crop: .tutorCard,
            prepare: { $0.beginTutor(lesson: "tour", step: 0) }
        ),
        Shot(
            id: "getting-started/tutor-finish", crop: .tutorCard,
            prepare: { $0.beginTutor(lesson: "sessions", step: 4, startedAt: ShotRunner.instant - 161) }
        ),
        Shot(
            id: "getting-started/first-session-1-start",
            keys: "o" + typed("Fix broken anchors in the redirect pages"),
            crop: .dialog
        ),
        Shot(id: "getting-started/first-session-2-working", crop: .panes, cropPadding: 0),
        Shot(id: "getting-started/first-session-3-blocked", keys: "j", highlight: [.sidebar, .panes]),
        Shot(id: "getting-started/first-session-4-insert", keys: "ji", crop: .panes, cropPadding: 0),
        Shot(id: "getting-started/first-session-5-feedback", keys: "go", highlight: [.diffBody]),
        Shot(id: "getting-started/first-session-6-history", keys: "ghH", crop: .historyList, cropPadding: 0),
    ]

    static let concepts: [Shot] = [
        Shot(id: "concepts/session", highlight: [.tabStrip, .panes, .inspector]),
        Shot(id: "concepts/session-inspector", crop: .inspector, cropPadding: 0),
        Shot(id: "concepts/session-panes", crop: .panes, cropPadding: 0),
        Shot(id: "concepts/states", size: CGSize(width: 1440, height: 640), crop: .sidebar),
        Shot(id: "concepts/worktrees", worktrees: .all, crop: .worktreeTable),
        Shot(id: "concepts/mode-normal", crop: .statusBar, cropPadding: 0),
        Shot(id: "concepts/mode-insert", keys: "i", crop: .statusBar, cropPadding: 0),
        Shot(id: "concepts/mode-visual", keys: "gsv", crop: .statusBar, cropPadding: 0),
        Shot(id: "concepts/mode-command", keys: ":", crop: .statusBar, cropPadding: 0),
        Shot(id: "concepts/mode-hint", keys: "f", crop: .statusBar, cropPadding: 0),
        Shot(id: "concepts/mode-filter", keys: "/anchors", crop: .statusBar, cropPadding: 0),
        Shot(
            id: "concepts/mode-ask", keys: typed(":asks.focus cached timings") + "<CR>", crop: .statusBar,
            cropPadding: 0, prepare: { $0.loadSteeringFixture() }
        ),
        Shot(
            id: "concepts/mode-run",
            keys: "<C-w>j",
            crop: .statusBar,
            cropPadding: 0,
            prepare: withRuns(failed: true)
        ),
        Shot(id: "concepts/mode-zoom", keys: "<C-w>z", crop: .statusBar, cropPadding: 0),
    ]

    /// The landing page (docs/landing/index.html). A shot of a whole window is the window as it is, with its traffic
    /// lights and rounded corners (`WindowChrome`), and the page adds no frame of its own; a shot of one part of it
    /// (`chrome: false`, cropped) is bare.
    static let landing: [Shot] = [
        Shot(id: "landing/main"),
        Shot(id: "landing/states", keys: "2j"),
        Shot(id: "landing/start-work", chrome: false, keys: "o" + typed("Fix broken anchors in the redirect pages")),
        Shot(
            id: "landing/agents", subject: .settings(.agents), size: CGSize(width: 1180, height: 720),
            prepare: { $0.applyConfig(source: "[agents.claude]\nmodel = \"opus\"\neffort = \"high\"\n") }
        ),
        Shot(id: "landing/keys", chrome: false, keys: "?"),
        Shot(id: "landing/prs", chrome: false, keys: ":prs<CR>"),
        Shot(id: "landing/green", chrome: false, keys: "gwN"),
        Shot(id: "landing/merged", chrome: false, keys: "gwN/anchors<CR>"),
        Shot(id: "landing/worktrees", chrome: false, keys: "4jvj", worktrees: .all),
        Shot(id: "landing/resume", chrome: false, prepare: { $0.showResumeForFixture() }),
        Shot(id: "landing/hosts", chrome: false, keys: "G"),
        Shot(id: "landing/diff", chrome: false, keys: "gd"),
        // The asking scratch chat, tall enough for the whole sidebar and its Chats group.
        Shot(
            id: "landing/chats", chrome: false, size: CGSize(width: 1440, height: 1240), keys: "4G",
            prepare: withChats
        ),
        Shot(id: "landing/history", chrome: false, keys: "ghL"),
        // A running goal: the lead's chat with a question waiting, and the rail of what is at work.
        Shot(id: "landing/goals", chrome: false, prepare: { $0.loadRunningGoalFixture(.running) }),
        // The same goal's Board: each agent a lane against time, the parts under it.
        Shot(id: "landing/swarms", chrome: false, prepare: { $0.loadRunningGoalFixture(.running, page: .board) }),
        // The new landing page (docs/landing/index.html): one real screenshot per act, each the fallback of a future
        // clip.
        // Recall's Ask page, the whole window: the memory act's picture.
        Shot(
            id: "landing/recall",
            prepare: { $0.showRecallForShot(.ask, question: "Why do retries stop at five minutes?") }
        ),
        // Autopilot's Done tab: what heed took off your hands.
        Shot(id: "landing/autopilot-done", chrome: false, keys: "gwD"),
        // The goal wizard's planner and reviewers, and the agent distribution of Getting it done.
        // Memory: the mindmap, a standup, the insights dashboard and OpenTelemetry.
        // Feature tiles: each shot is the element its tile names, not the window around it.
        // The caret's quick settings under Make it green: the level, where it applies, the rounds.
        Shot(
            id: "landing/t-hosts",
            chrome: false,
            crop: .dialog,
            prepare: { $0.perform(CommandInvocation(name: "host.open")) }
        ),
        Shot(id: "landing/t-tabs", chrome: false, crop: .tabStrip, cropPadding: 6),
        Shot(id: "landing/t-rail", chrome: false, crop: .inspector, cropPadding: 0),
        Shot(id: "landing/t-green", chrome: false, keys: "gwN/moved<CR>", crop: .pilotDetail, cropPadding: 0),
        Shot(id: "landing/t-helper", chrome: false, crop: .helperLine, prepare: { $0.loadHelperFixture() }),
        Shot(id: "landing/t-done", chrome: false, keys: "gwD", crop: .autopilotDone, cropPadding: 0),
        Shot(
            id: "landing/t-panel",
            chrome: false,
            crop: .wizardPlan,
            cropPadding: 0,
            prepare: { $0.loadWizardFixture(.plan) }
        ),
        Shot(id: "landing/t-standup", chrome: false, keys: "ghU", crop: .standupDetail, cropPadding: 0),
        Shot(id: "landing/t-costs", chrome: false, keys: "gh", crop: .dashboardTiles, cropPadding: 0),
        Shot(
            id: "landing/t-otel",
            chrome: false,
            size: CGSize(width: 1600, height: 1000),
            keys: "ghT",
            crop: .telemetryTiles,
            cropPadding: 0
        ),
        // What shipped with Recall and the toolchain: the notes heed adds, the getting-ready card, the Runs card.
        Shot(
            id: "landing/t-notes", chrome: false, crop: .notesCard, cropPadding: 6,
            prepare: { model in
                model.howWeWork.keep(NotesFixtures.docsToolkit)
                model.howWeWork.announce([NotesFixtures.justAdded], in: NotesFixtures.repo)
            }
        ),
        Shot(id: "landing/t-worktrees", chrome: false, worktrees: .all, crop: .cleanupBar, cropPadding: 6),
    ]

    /// The docs' home page.
    static let home: [Shot] = [
        Shot(id: "home/sessions"),
    ]

    /// What the message log holds in the status shots: two warnings, an error and two keys that were not bound, at the
    /// ages the design shows. `error` leaves the newest as the card's message; else the card is quiet.
    @MainActor static func statusHistory(_ model: AppModel, error: Bool) {
        let now = ShotRunner.instant
        model.post("x is not bound", severity: .info, source: "keys", at: now.addingTimeInterval(-3600))
        model.post("b is not bound", severity: .info, source: "keys", at: now.addingTimeInterval(-3500))
        model.post(
            "Could not read ~/.config/heed/hosts.toml: line 4",
            severity: .warn,
            source: "config",
            at: now.addingTimeInterval(-1860)
        )
        model.post(
            "mise config is not trusted for docs-builder",
            severity: .warn,
            source: "mise",
            at: now.addingTimeInterval(-540)
        )
        model.post(
            "GitHub sync failed · rate limited, trying again in 4 min",
            severity: .error,
            source: "github",
            at: now.addingTimeInterval(-120)
        )
        if !error {
            model.clearFlash()
            model.perform(CommandInvocation(name: "notices.dismiss"))
        }
    }

    /// A cleanup that skipped eleven worktrees for one reason, as the message log tells it.
    @MainActor static func cleanupFailure(_ model: AppModel) {
        let now = ShotRunner.instant
        model.post("b is not bound", severity: .info, source: "keys", at: now.addingTimeInterval(-3600))
        let repo = RepoRecord(repo: Repo(org: "docs-builder", name: "docs-builder"), path: "/work/docs-builder")
        let names = [
            "xunit-partitions/build-with-runna", "docs-site/redirect-checker", "ingest/backpressure",
            "docs-site/anchor-links", "markgraph/arrowheads", "editor-rules/spec-tests", "docs-toolkit/moved-pages",
            "ingest/dead-letters", "docs-site/search-index", "markgraph/sequence", "editor-rules/lint",
        ]
        let failures = names.enumerated().map { index, name in
            Sweep.Failure(
                subject: "/work/\(name)", reason: "its saved-work name clashes with another saved name",
                detail: "\(name): detail", command: "git update-ref refs/heed/archive/work-53441 HEAD",
                output: "exit 128 · error: cannot lock ref 'refs/heed/archive/work-53441': 'refs/heed/archive' exists",
                why: "git could not create the saved-work ref: a ref named refs/heed/archive is already in the way.",
                fix: .clearArchiveNameClash(repo: repo, ref: "refs/heed/archive"),
                shellPath: index == 0 ? "/work/\(name)" : nil
            )
        }
        if let diagnostic = Sweep.Report.make(done: "", failures: failures).diagnostic {
            model.post(diagnostic, severity: .warn, source: "cleanup", at: now.addingTimeInterval(-120))
        }
    }

    static let sessions: [Shot] = [
        Shot(id: "sessions/anatomy", highlight: [.sidebar, .center, .inspector]),
        Shot(id: "sessions/anatomy-title-bar", crop: .titleBar, cropPadding: 0),
        Shot(id: "sessions/anatomy-status-bar", crop: .statusBar, cropPadding: 0),
        // The bar at the three widths the design measured (1440, 1000, 720): what gives way as the window narrows.
        Shot(
            id: "sessions/status-bar-1440", size: CGSize(width: 1440, height: 720), crop: .statusBar, cropPadding: 0
        ),
        Shot(
            id: "sessions/status-bar-1000", size: CGSize(width: 1000, height: 720), crop: .statusBar, cropPadding: 0
        ),
        Shot(id: "sessions/status-bar-720", size: CGSize(width: 720, height: 720), crop: .statusBar, cropPadding: 0),
        // The status card's messages: info, warning, error, the counts they fold into, and a message waiting while HINT
        // owns the bar; then the log the counts open, and the worktree menu.
        // The update's dot at the end of the bar: waiting, installing (pulsing, drawn still), and failed.
        Shot(id: "sessions/status-update-available", crop: .statusBar, cropPadding: 0, prepare: { model in
            model.updateState = .fixture("available")
        }),
        Shot(id: "sessions/status-update-installing", crop: .statusBar, cropPadding: 0, prepare: { model in
            model.updateState = .fixture("installing")
        }),
        Shot(id: "sessions/status-update-failed", crop: .statusBar, cropPadding: 0, prepare: { model in
            model.updateState = .fixture("failed")
        }),
        Shot(id: "sessions/status-notice-info", keys: "b", crop: .statusBar, cropPadding: 0),
        Shot(id: "sessions/status-notice-warning", crop: .statusBar, cropPadding: 0, prepare: { model in
            model.post("mise config is not trusted", severity: .warn, source: "mise")
        }),
        Shot(id: "sessions/status-notice-error", crop: .statusBar, cropPadding: 0, prepare: { model in
            statusHistory(model, error: true)
        }),
        Shot(id: "sessions/status-counts", crop: .statusBar, cropPadding: 0, prepare: { model in
            statusHistory(model, error: false)
        }),
        Shot(id: "sessions/status-notice-waiting", keys: "F", crop: .statusBar, cropPadding: 0, prepare: { model in
            statusHistory(model, error: false)
            model.post("b is not bound", severity: .info, source: "keys")
        }),
        Shot(id: "sessions/status-log", keys: "gm", prepare: { model in statusHistory(model, error: false) }),
        Shot(
            id: "sessions/status-failure",
            crop: .statusBar,
            cropPadding: 0,
            prepare: { model in cleanupFailure(model) }
        ),
        Shot(id: "sessions/status-failure-log", keys: "gD", prepare: { model in cleanupFailure(model) }),
        Shot(id: "sessions/status-worktree-menu", keys: "gp"),
        Shot(id: "sessions/anatomy-inspector", crop: .inspector, cropPadding: 0),
        Shot(id: "sessions/anatomy-center", crop: .center, cropPadding: 0),
        Shot(id: "sessions/anatomy-sidebar", crop: .sidebar, cropPadding: 0),
        Shot(id: "sessions/sidebar", size: CGSize(width: 1440, height: 640), crop: .sidebar),
        // The rail's finished PRs: one calm line each, a hairline between, a scroll in a bounded island.
        Shot(
            id: "sessions/merged-pulls", size: CGSize(width: 1440, height: 1500), crop: .inspectorPR,
            prepare: { $0.loadMergedPullsFixture() }
        ),
        // The calm row, Dense: the same glyphs on one 28 pt line.
        Shot(
            id: "sessions/sidebar-dense", size: CGSize(width: 1440, height: 640),
            keys: typed(":sessions.rows dense") + "<CR>", crop: .sidebar
        ),
        Shot(id: "sessions/watching", size: CGSize(width: 1440, height: 1000), keys: "jjj", crop: .sidebar),
        Shot(id: "sessions/rail", size: CGSize(width: 1440, height: 640), keys: "zs", crop: .rail),
        // Can close: a session whose PR merged and that has nothing left open, at the bottom for X.
        Shot(id: "sessions/can-close", size: CGSize(width: 1440, height: 1100), crop: .sidebar, prepare: { model in
            model.commit(.sessionUpserted(Session(
                id: "s9", title: "Redirect checker: first pass", repos: [Repo(org: "acme", name: "docs-toolkit")],
                branch: "fix/redirect-checker", agent: "claude", state: ObservedState(.done),
                trackedPRs: [PullRef(repo: Repo(org: "acme", name: "docs-toolkit"), number: 2836)],
                lastActivity: ShotRunner.instant.addingTimeInterval(-7200)
            )))
        }),
        // The View menu's choices: by repo, and one line a row sorted by how long you have been away.
        Shot(
            id: "sessions/by-repo", size: CGSize(width: 1440, height: 1000),
            keys: typed(":sessions.group repo") + "<CR>", crop: .sidebar
        ),
        // By repo, Dense: the same headers on one short line, with the smaller tile and name.
        Shot(
            id: "sessions/by-repo-dense", size: CGSize(width: 1440, height: 1000),
            keys: typed(":sessions.group repo") + "<CR>" + typed(":sessions.rows dense") + "<CR>", crop: .sidebar
        ),
        // By repo with the groups that hold waiting sessions folded: the name takes their colour, with the mark and the
        // count beside the chevron.
        Shot(
            id: "sessions/by-repo-folded", size: CGSize(width: 1440, height: 1000),
            crop: .sidebar,
            prepare: { model in
                model.perform(CommandInvocation(name: "sessions.group", arguments: ["repo"]))
                for section in model.list.sections where section.needing > 0 {
                    model.toggleFold(section.id)
                }
            }
        ),
        // A folded group that hides a blocked session: the name is amber, with the hand beside the count.
        Shot(
            id: "sessions/by-repo-blocked", size: CGSize(width: 1440, height: 1000),
            keys: typed(":sessions.group repo") + "<CR>za", crop: .sidebar,
            prepare: { model in
                // An unpinned session of the first repo is blocked on a permission (a pinned one stays in Pinned).
                if var spike = model.list.everyone.first(where: { $0.title == "Docs nav spike" }) {
                    spike.state = ObservedState(.blocked)
                    model.commit(.sessionUpserted(spike))
                }
            }
        ),
        // HINT on the rail with one letter typed: the ids that match read in full with the typed letter faded, the rest
        // dim, and no relative row numbers.
        Shot(
            id: "sessions/by-repo-fmode", size: CGSize(width: 1440, height: 1000),
            keys: typed(":sessions.group repo") + "<CR>fp", crop: .sidebar
        ),
        Shot(
            id: "sessions/one-line", size: CGSize(width: 1440, height: 640),
            keys: typed(":sessions.sort idle") + "<CR>" + typed(":sessions.rows one") + "<CR>", crop: .sidebar
        ),
        // Select mode with its bar; a folded group's `› N`.
        Shot(id: "sessions/select-mode", size: CGSize(width: 1440, height: 640), keys: "vjj", crop: .sidebar),
        Shot(
            id: "sessions/folded", size: CGSize(width: 1440, height: 640),
            keys: typed(":sessions.rows dense") + "<CR>za", crop: .sidebar
        ),
        Shot(id: "sessions/moving", size: CGSize(width: 1440, height: 640), keys: "2j", crop: .sidebar),
        Shot(id: "sessions/attention", size: CGSize(width: 1440, height: 640), keys: "ga", crop: .sidebar),
        Shot(id: "sessions/insert-before", crop: .panes),
        Shot(id: "sessions/insert-after", keys: "i", crop: .panes),
        Shot(id: "sessions/split", keys: "<C-w>v", highlight: [.panes]),
        Shot(
            id: "sessions/plan",
            size: planShotSize,
            keys: "j<C-w>l<C-w>q<C-w>p",
            crop: .panes,
            cropPadding: 0,
            prepare: { $0.seedFixturePlans() }
        ),
        Shot(id: "sessions/tab-strip", crop: .tabStrip, cropPadding: 6),
        // One tab: no bar, the focused pane's header carries the controls. Every local fixture session has three tabs,
        // so this is the one on @devbox, which has just its agent (selecting it opens the folded group it sits in).
        Shot(id: "sessions/pane-header", crop: .paneHeader, cropPadding: 6, prepare: { $0.select(sessionID: "s7") }),
        // Helpers on the session's PRs: one line at the foot of its panes (nothing typed in). One helper: the line is
        // that run, and gW watches it under the panes. Three: the line counts them, what needs you first, and gW
        // lists them over it.
        Shot(id: "sessions/helper-line", crop: .helperLine, prepare: { $0.loadHelperFixture() }),
        Shot(id: "sessions/helper-lines", crop: .helperLine, prepare: { $0.loadHelperFixture(line: true) }),
        Shot(id: "sessions/helper-list", keys: "gW", crop: .center, prepare: { $0.loadHelperFixture(line: true) }),
        Shot(id: "sessions/helper-watch", keys: "gW", prepare: { $0.loadHelperFixture() }),
        Shot(id: "sessions/helper-row", size: CGSize(width: 1440, height: 640), crop: .sidebar, prepare: {
            $0.loadHelperFixture()
        }),
        // Round 2's rows: helpers stacked under a session (one-line children, the tree from the parent's state glyph),
        // the
        // status pills, and the other repos' tiles. Normal, condensed and a narrow rail.
        Shot(
            id: "sessions/rows-helpers", size: CGSize(width: 1440, height: 900), crop: .sidebar,
            prepare: { $0.loadRowsV2Fixture() }
        ),
        Shot(
            id: "sessions/rows-helpers-dense", size: CGSize(width: 1440, height: 900),
            keys: typed(":sessions.rows dense") + "<CR>", crop: .sidebar, prepare: { $0.loadRowsV2Fixture() }
        ),
        Shot(
            id: "sessions/rows-helpers-repo", size: CGSize(width: 1440, height: 900),
            keys: typed(":sessions.group repo") + "<CR>", crop: .sidebar, prepare: { $0.loadRowsV2Fixture() }
        ),
        Shot(
            id: "sessions/rows-helpers-repo-dense", size: CGSize(width: 1440, height: 900),
            keys: typed(":sessions.group repo") + "<CR>" + typed(":sessions.rows dense") + "<CR>", crop: .sidebar,
            prepare: { $0.loadRowsV2Fixture() }
        ),
        Shot(
            id: "sessions/rows-narrow", size: CGSize(width: 980, height: 900), crop: .sidebar,
            prepare: { $0.loadRowsV2Fixture() }
        ),
        // Launched with "Start empty", or the agent exited and the shell lives on: the banner over the panes offers to
        // pick its conversation up again, and the row says so.
        Shot(id: "sessions/resume-later", prepare: resumeLater),
        Shot(id: "sessions/resume-banner", crop: .resumeBanner, cropPadding: 0, prepare: resumeLater),
        // A pane an older heed started reports without a token: heed takes none of it, files the session under Working
        // instead of by its stale state, and the row and the strip over its panes say gk restarts it.
        Shot(id: "sessions/unheard", prepare: unheardPane),
        Shot(id: "sessions/unheard-banner", crop: .unheardBanner, cropPadding: 0, prepare: unheardPane),
        Shot(id: "sessions/make-it-a-goal", keys: "gP", crop: .promotion, cropPadding: 0, prepare: growingSession),
        // ↩ on it asks the agent for a handoff first and waits, with the agent's live state; s starts without it.
        Shot(id: "sessions/make-it-a-goal-waiting", crop: .promotion, cropPadding: 0, prepare: handoffWaiting),
        // Personas in sessions: the Helpers card's Second opinions row is the offer (no line at the panes' foot, no
        // stack on the rows); the verdict and its popover (gL), and a PR held for the panel with a concern.
        Shot(
            id: "sessions/personas-offer",
            size: CGSize(width: 1440, height: 1500),
            crop: .railDock,
            cropPadding: 6,
            prepare: { $0.loadSessionPanelFixture(.offer) }
        ),
        Shot(id: "sessions/personas-scene", prepare: { $0.loadSessionPanelFixture(.offer) }),
        // The Helpers card (boards side-review, sessions-personas), a session with seven PRs (sessions-many-prs), and
        // the loose-ends helper's pane beside the terminal (side-loose, side-send).
        Shot(
            id: "sessions/helpers-card",
            size: CGSize(width: 1440, height: 1500),
            crop: .railDock,
            cropPadding: 6,
            prepare: {
                $0.loadSideHelperFixture(.card, many: false)
            }
        ),
        Shot(
            id: "sessions/many-pulls",
            size: CGSize(width: 1440, height: 1500),
            crop: .inspector,
            cropPadding: 0,
            prepare: {
                $0.loadSideHelperFixture(.card)
            }
        ),
        // The compact rail with many PRs and issues, two ports and the docked footer (boards rail-compact and
        // rail-ports), a Summary pill's popover, the Ports popover, the timeline and the popout.
        Shot(
            id: "sessions/rail-compact", size: CGSize(width: 1440, height: 1500), crop: .inspector, cropPadding: 0,
            prepare: { $0.loadRailFixture() }
        ),
        // The Sessions dock (boards review4): closed with its chips, a chip open, and nothing to show.
        Shot(
            id: "sessions/dock", size: CGSize(width: 1440, height: 1500), crop: .railDock, cropPadding: 24,
            prepare: { $0.loadRailFixture() }
        ),
        Shot(
            id: "sessions/dock-ports", size: CGSize(width: 1440, height: 1500), crop: .railDock, cropPadding: 24,
            prepare: {
                $0.loadRailFixture()
                $0.sideHelper.dockOpen = "ports"
            }
        ),
        Shot(
            id: "sessions/dock-loose-ends", size: CGSize(width: 1440, height: 1500), crop: .railDock, cropPadding: 24,
            prepare: {
                $0.loadRailFixture()
                $0.sideHelper.dockOpen = "looseEnds"
            }
        ),
        Shot(
            id: "sessions/dock-empty", size: CGSize(width: 1440, height: 1500), crop: .railDock, cropPadding: 24,
            prepare: {
                $0.loadRailFixture()
                $0.sideHelper.looseEnds["s1"] = []
                $0.ports.showFixture([:])
            }
        ),
        Shot(
            id: "sessions/rail-affects", size: CGSize(width: 1440, height: 1000),
            keys: typed(":rail.pill affects") + "<CR>", prepare: { $0.loadRailFixture() }
        ),
        Shot(
            id: "sessions/rail-ports", size: CGSize(width: 1440, height: 1000), keys: "gx",
            prepare: { $0.loadRailFixture() }
        ),
        Shot(
            id: "sessions/rail-timeline", size: CGSize(width: 1440, height: 1000), keys: "gV",
            prepare: { $0.loadRailFixture(lists: false) }
        ),
        Shot(
            id: "sessions/rail-pulls", size: CGSize(width: 1440, height: 1000), keys: "gQ",
            prepare: { $0.loadRailFixture() }
        ),
        Shot(
            id: "sessions/rail-issues", size: CGSize(width: 1440, height: 1000), keys: "gi",
            prepare: { $0.loadRailFixture() }
        ),
        // A row's second line and its popovers (boards row-pr-states, row-pr-popovers, repos-pop-states and
        // prompt-cases): three PRs as pips, many as counts, the PR popover for a few and for many, the repos popover
        // small, large and with a prompt that starts with links.
        Shot(
            id: "sessions/row-prs-many", size: CGSize(width: 1440, height: 640), crop: .sidebar,
            prepare: { $0.loadRailFixture(lists: false) }
        ),
        Shot(id: "sessions/row-card", size: CGSize(width: 1440, height: 640), keys: "zI"),
        Shot(id: "sessions/prs-popover", size: CGSize(width: 1440, height: 640), keys: "zP"),
        Shot(
            id: "sessions/prs-popover-many", size: CGSize(width: 1440, height: 900), keys: "zP",
            prepare: { $0.loadRailFixture(lists: false) }
        ),
        Shot(id: "sessions/repos-popover", size: CGSize(width: 1440, height: 640), keys: "zB"),
        Shot(
            id: "sessions/repos-popover-many", size: CGSize(width: 1440, height: 900), keys: "zB",
            prepare: { model in
                model.loadRailFixture(lists: false)
                glanceManyRepos(model)
            }
        ),
        Shot(
            id: "sessions/prompt-chips", size: CGSize(width: 1440, height: 640), keys: "zB",
            prepare: { model in
                guard var session = model.sessions.first(where: { $0.id == "s1" }) else { return }
                session.prompt = "https://github.com/acme/docs-website/issues/88 https://github.com/acme/docs-toolkit/pull/2841 "
                    + "https://docs.example.com/guide/install/prerequisites?utm_source=newsletter "
                    + "fix the broken anchors and check the redirect map"
                model.commit(.sessionUpserted(session))
            }
        ),
        Shot(id: "sessions/helper-pane", size: CGSize(width: 1680, height: 1000), prepare: {
            $0.loadSideHelperFixture(.talk, many: false)
        }),
        Shot(id: "sessions/helper-pane-answered", size: CGSize(width: 1680, height: 1000), crop: .sidePane, prepare: {
            $0.loadSideHelperFixture(.answered, many: false)
        }),
        Shot(id: "sessions/helper-pane-review", size: CGSize(width: 1680, height: 1000), prepare: {
            $0.loadSideHelperFixture(.review, many: false)
        }),
        Shot(
            id: "sessions/personas-verdict",
            keys: "gL", crop: .panelPopover, cropPadding: 0,
            prepare: { $0.loadSessionPanelFixture(.verdict) }
        ),
        // ↩ reads the persona under the cursor in full, in place; j moves to the next (the first is the concern).
        Shot(
            id: "sessions/personas-reasoning",
            keys: "gLj<CR>", crop: .panelPopover, cropPadding: 0,
            prepare: { $0.loadSessionPanelFixture(.verdict) }
        ),
        Shot(
            id: "sessions/personas-pr",
            keys: "gL",
            crop: .panelPopover,
            cropPadding: 0,
            prepare: { $0.loadSessionPanelFixture(.pr) }
        ),
        Shot(id: "sessions/task-picker", keys: "!", crop: .picker, prepare: withDiscoveredTasks),
        // The title bar's Run control in each state, and the palette opening upward from it.
        Shot(id: "sessions/run-control-idle", crop: .toolbarSlot, cropPadding: 8, prepare: withRunControl(.idle)),
        Shot(id: "sessions/run-control-running", crop: .toolbarSlot, cropPadding: 8, prepare: withRunControl(.running)),
        Shot(id: "sessions/run-control-passed", crop: .toolbarSlot, cropPadding: 8, prepare: withRunControl(.passed)),
        Shot(id: "sessions/run-control-failed", crop: .toolbarSlot, cropPadding: 8, prepare: withRunControl(.failed)),
        Shot(id: "sessions/run-control-none", crop: .toolbarSlot, cropPadding: 8, prepare: withRunControl(.none)),
        Shot(
            id: "sessions/run-control-1190", size: CGSize(width: 1190, height: 720), crop: .titleBar, cropPadding: 0,
            prepare: withRunControl(.passed)
        ),
        Shot(
            id: "sessions/run-control-narrow", size: CGSize(width: 860, height: 720), crop: .titleBar,
            cropPadding: 0, prepare: withRunControl(.failed)
        ),
        Shot(id: "sessions/run-control-palette", keys: "!", prepare: withRunControl(.palette)),
        // A run opens the card under the agent's without taking the keys: the pill stays NORMAL.
        Shot(id: "sessions/runs-card", crop: .runsColumn, prepare: withRuns()),
        // ⌃w j onto the card: RUN, with its two keys on the status card.
        Shot(id: "sessions/runs-mode", keys: "<C-w>j", prepare: withRuns(failed: true)),
        Shot(id: "sessions/runs-keys", keys: "<C-w>jF", crop: .runsColumn, prepare: withRuns(failed: true)),
        Shot(id: "sessions/runs-menu", keys: "<C-w>j", prepare: withRuns(failed: true, menu: true)),
        // run_in = "background", the older way: only the page that documents it shows it.
        Shot(id: "sessions/run-tab", keys: "4j", crop: .center, prepare: { $0.loadBackgroundRunFixture() }),
        Shot(id: "sessions/run-reader", crop: .dialog, prepare: { $0.runReader = $0.runs.first { !$0.isRunning } }),
        Shot(id: "sessions/zoom", keys: "<C-w>z", highlight: [.panes]),
        // Tall enough for the anchors session's subagents, and its usage line and agent events under them.
        Shot(id: "sessions/inspector", size: CGSize(width: 1440, height: 1140), crop: .inspector, cropPadding: 0),
        // bump-spec-tests: its PR's card with the get it green run working on it.
        Shot(
            id: "sessions/run-card", keys: "4j", crop: .inspector, cropPadding: 0,
            prepare: { $0.loadBackgroundRunFixture() }
        ),
        Shot(id: "sessions/links-picker", keys: "gB", crop: .picker),
        Shot(id: "sessions/close-confirm", keys: "x", crop: .confirm),
        Shot(id: "sessions/delete-confirm", keys: "dd", crop: .confirm),
        Shot(id: "sessions/handoff-confirm", keys: typed(":agent.switch codex") + "<CR>", crop: .confirm),
        Shot(id: "sessions/resume", crop: .dialog, prepare: { $0.showResumeForFixture() }),
        // The session's agent ran out of its limit: the strip offers a handover; gE opens the picker; p reads the
        // brief.
        Shot(id: "sessions/handover-offer", crop: .resumeBanner, cropPadding: 0, prepare: ranOut),
        Shot(id: "sessions/handover-picker", keys: "gE", crop: .dialog, prepare: ranOut),
        Shot(id: "sessions/handover-preview", crop: .dialog, prepare: { handoverPreview($0) }),
        Shot(id: "sessions/away", keys: "gZ", crop: .dialog),
        Shot(id: "sessions/filter-typing", keys: "/docs", crop: .statusBar, cropPadding: 0),
        // The one control (design/calm, "Filter control"): at rest, a field being typed in, and its values.
        Shot(id: "sessions/filter-idle", size: CGSize(width: 1440, height: 640), crop: .sidebar),
        Shot(id: "sessions/filter-fields", size: CGSize(width: 1440, height: 640), keys: "/re", crop: .sidebar),
        Shot(id: "sessions/filter-values", size: CGSize(width: 1440, height: 640), keys: "/repo:", crop: .sidebar),
        Shot(id: "sessions/filter-kept", size: CGSize(width: 1440, height: 640), keys: "/docs<CR>", crop: .sidebar),
        // A facet typed as repo:docs-toolkit becomes a token beside the field, with the count of what is left.
        Shot(
            id: "sessions/filter-tokens", size: CGSize(width: 1440, height: 640), keys: "/repo:docs-toolkit<CR>",
            crop: .sidebar
        ),
    ]

    static let prompt = typed("Fix broken anchors in the redirect pages")

    /// A CI log, as pasted into Start work.
    static let ciLog = (1 ... 214).map { line in
        "2026-10-13T09:\(String(format: "%02d", line % 60)):00Z \(line % 9 == 0 ? "ERROR" : "INFO") step \(line)"
    }.joined(separator: "\n")

    /// The fake world's chats, added to `main`: in the sidebar's Chats group (one asking, in Needs you) and History.
    /// The anchors session (claude, docs-toolkit, three PRs, one merged, a second repo through them) taken off its
    /// goal, its agent naming the work it found and did not start: so it is growing into one.
    static func growingSession(_ model: AppModel) {
        var goals = model.goals.snapshot
        goals.links.removeAll { $0.target == "s1" }
        model.goals.apply(goals)
        guard var session = model.sessions.first(where: { $0.id == "s1" }) else { return }
        session.lastMessage = "The redirects are fixed, but the website vendors its own slug code, so its old links "
            + "still break. That's a change in docs-website, and the sample site should prove both."
        model.commit(.sessionUpserted(session))
        model.select(sessionID: session.id)
    }

    /// Every session's agent is running except the first's and the third's: they came back as plain shells.
    static func resumeLater(_ model: AppModel) {
        model.agentPresence.tracking = true
        let ids = model.sessions.map(\.id)
        for session in model.sessions {
            model.conversationChecks.set(session.id, exists: true)
            let panes = model.layouts[session.id]?.tabs.flatMap(\.tree.panes).map(\.id) ?? []
            if [ids.first, ids.dropFirst(2).first].contains(session.id) { continue }
            for pane in panes {
                model.agentPresence.started(pane)
            }
        }
        if let first = ids.first { model.select(sessionID: first) }
    }

    /// The first session's agent hit its usage limit.
    static func ranOut(_ model: AppModel) {
        guard var session = model.sessions.first(where: { $0.id == "s1" }) else { return }
        session.state = ObservedState(.limited, reason: "You've hit your session limit · resets 6:20pm")
        model.commit(.sessionUpserted(session))
        model.select(sessionID: session.id)
    }

    /// The brief of a handover from claude to codex, built from made-up facts, in the preview sheet.
    static func handoverPreview(_ model: AppModel) {
        var input = HandoverInput(
            from: "claude", to: "codex", title: "Fix broken anchors", task: "Fix broken anchors in the redirect pages"
        )
        input.branch = "fix/anchors"
        input.directory = "~/code/wt/docs-toolkit/fix-anchors"
        input.note = "Start with the failing test; leave the CSS alone."
        input.stall = LimitSignal(
            agent: "claude", kind: .usage, line: "You've hit your session limit · resets 6:20pm",
            resetsAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
        var transcript = TranscriptDigest(agent: "claude", path: "~/.claude/projects/-Users-me-fix-anchors/3f2a.jsonl")
        transcript.turns = [
            .init(.user, "Fix broken anchors in the redirect pages"),
            .init(.assistant, "I fixed the slug code in redirects.yml and added a test. One link check still fails."),
        ]
        transcript.recentTools = ["Edit docs/redirects.yml", "Bash mise run test"]
        transcript.toolTotals = [.init("Edit", 4), .init("Bash", 3)]
        transcript.filesTouched = ["docs/redirects.yml", "tests/anchors.test.ts"]
        input.transcript = transcript
        var git = GitFacts(branch: "fix/anchors")
        git.base = "origin/main"
        git.upstream = "origin/fix/anchors"
        git.ahead = 1
        git.changed = [" M docs/redirects.yml", " M tests/anchors.test.ts"]
        git.changedCount = 2
        git.diffStat = [" docs/redirects.yml | 6 +++---", " 2 files changed, 9 insertions(+), 3 deletions(-)"]
        git.commits = ["a1b2c3d Fix the slug code"]
        git.commitCount = 1
        input.git = git
        model.handoverPreview = AppModel.HandoverPreview(
            sessionID: "s1", agent: "codex", text: HandoverBrief.build(input).text
        )
    }

    /// An idle session whose agent pane sends hook messages without a token, as one an older heed started does.
    static func unheardPane(_ model: AppModel) {
        // Idle, so its stale state would file it under Parked; heed is not acting on its PR.
        guard let session = model.sessions.first(where: { $0.id == "s6" }),
              let layout = model.layouts[session.id], let (_, pane) = model.agentPane(in: layout) else { return }
        for kind in [HookMessage.Kind.state(.working, reason: nil), .state(.working, reason: "running tests")] {
            model.receive(HookMessage(session: session.id, pane: pane, kind: kind, agent: session.agent))
        }
        model.select(sessionID: session.id)
    }

    /// Make it a goal after ↩: the agent asked for its handoff, working, so the ask waits for it to be readable.
    static func handoffWaiting(_ model: AppModel) {
        growingSession(model)
        guard var session = model.sessions.first(where: { $0.id == "s1" }) else { return }
        session.state = ObservedState(.working)
        model.commit(.sessionUpserted(session))
        model.promoteToGoal(from: nil)
        var ask = HandoffAsk.begin(
            session: session.id, agent: session.agent, state: .working, hasAgentPane: true, host: nil, timeout: 180,
            now: Clock.now
        )
        ask?.delivered(.delivered(.claudeInbox))
        if let ask { model.promotionFlow?.ask(ask) }
    }

    static func withChats(_ model: AppModel) {
        var changes: [DomainChange] = Fixtures.chats.flatMap { session, layout in
            [DomainChange.sessionUpserted(session), .layoutChanged(session: session.id, layout)]
        }
        changes.append(.sessionClosed(Fixtures.closedChat))
        model.commit(changes)
    }

    static let chatPrompt = typed("Which shell one-liner counts lines per file type in a folder?")

    static let chats: [Shot] = [
        Shot(id: "sessions/chats-sidebar", size: CGSize(width: 1440, height: 1240), crop: .sidebar, prepare: withChats),
        // The scratch chat that is asking: no repo chip, its folder in the inspector. Tall enough for every session.
        Shot(id: "sessions/chats-session", size: CGSize(width: 1440, height: 1240), keys: "4G", prepare: withChats),
        Shot(id: "sessions/chats-new", keys: ":chat<Space>" + chatPrompt + "<CR>", crop: .dialog),
        Shot(id: "sessions/chats-new-folder", keys: ":chat<Space>" + chatPrompt + "<CR><Esc>jjl<Space>", crop: .dialog),
        Shot(
            id: "sessions/chats-from-start-work",
            keys: "o" + chatPrompt + "<Esc>j" + String(repeating: "l", count: 7),
            crop: .dialog
        ),
        Shot(id: "sessions/chats-history", keys: "ghH", prepare: withChats),
        // :promote on the asking scratch chat: its conversation goes to the new worktree's agent.
        Shot(id: "sessions/chats-promote", keys: "4G:promote<CR>", crop: .dialog, prepare: withChats),
        Shot(id: "sessions/chats-promote-codex", keys: "4G:promote<CR><Esc>jjjl", crop: .dialog, prepare: withChats),
        // The chat closed into History as promoted, naming the session it became.
        Shot(id: "sessions/chats-promoted", keys: "ghHgg", prepare: { model in
            withChats(model)
            guard var chat = Fixtures.chats.first?.0 else { return }
            chat.record("promoted → feature/nightly-cron-job", at: ShotRunner.instant)
            chat.record("ended after 0h 22m", at: ShotRunner.instant)
            model.commit(.sessionClosed(HistoryEntry(session: chat, closedAt: ShotRunner.instant, outcome: .promoted)))
        }),
    ]

    static let startWork: [Shot] = [
        Shot(id: "start-work/dialog", keys: "o" + prompt, crop: .dialog),
        // The kind row: h l pick what the work is, and the name's prefix follows.
        Shot(id: "start-work/kind", keys: "o" + prompt + "<Esc>jl", crop: .dialog),
        // A CI log pasted: kept beside the prompt as a file; a linked issue with its title.
        Shot(id: "start-work/attachment", crop: .dialog, prepare: { model in
            model
                .openStartWork(
                    prompt: "The docs build fails since https://github.com/acme/docs-website/issues/88, fix it"
                )
            model.clickStartWork { form in
                form.paste(ciLog)
                form.setLinkTitles(["https://github.com/acme/docs-website/issues/88": "Redirects to moved pages 404"])
            }
        }),
        Shot(id: "start-work/repos", keys: "o" + prompt + "<Esc>jj", crop: .dialog),
        Shot(id: "start-work/repo-search", keys: "o" + prompt + "<Esc>jj/mar", crop: .dialog),
        // Any repo, typed into the search: one heed has not seen is checked on GitHub, then cloned on ⌘↩.
        Shot(id: "start-work/any-repo", keys: "o" + prompt + "<Esc>jj/globex/report-engine", crop: .dialog),
        Shot(id: "start-work/any-repo-picked", keys: "o" + prompt + "<Esc>jj/globex/report-engine<CR>", crop: .dialog),
        Shot(id: "start-work/branch-name", keys: "o" + prompt + "<Esc>jjj", crop: .dialog),
        Shot(id: "start-work/agent-options", keys: "o" + prompt + "<Esc>jjjjjjj", crop: .dialog),
        // The model field: h l step through the agent's models (Opus, two steps in), then its efforts (high).
        Shot(id: "start-work/model", keys: "o" + prompt + "<Esc>jjjjjlljlll", crop: .dialog),
        Shot(id: "start-work/panel", subject: .panel, size: CGSize(width: 1100, height: 920), keys: "o" + prompt),
        // Round 2: the acts' own media. The Start work panel, the Split board in its window, and Autopilot's tabs.
        Shot(id: "landing/a-start", subject: .panel, size: CGSize(width: 1100, height: 920), keys: "o" + prompt),
        // The three steps of the goal wizard and the lead's chat, each cropped to the part the landing text names.
        Shot(
            id: "landing/w-plan",
            chrome: false,
            size: CGSize(width: 1440, height: 1100),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { $0.loadWizardFixture(.plan) }
        ),
        Shot(
            id: "landing/w-done",
            chrome: false,
            size: CGSize(width: 1440, height: 1100),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { $0.loadWizardFixture(.doneWhen) }
        ),
        Shot(
            id: "landing/w-go",
            chrome: false,
            size: CGSize(width: 1440, height: 1100),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { $0.loadWizardFixture(.gettingItDone) }
        ),
        Shot(
            id: "landing/w-lead",
            chrome: false,
            size: CGSize(width: 1440, height: 860),
            crop: .goalLead,
            cropPadding: 0,
            prepare: { $0.loadRunningGoalFixture(.running) }
        ),
        Shot(id: "landing/a-can", chrome: false, keys: "gwC", crop: .autopilotCards, cropPadding: 0),
        Shot(id: "landing/a-where", chrome: false, keys: "gwW", crop: .autopilotMatrix, cropPadding: 0),
        Shot(
            id: "landing/a-now",
            chrome: false,
            keys: "gwNl",
            crop: .helperTiles,
            cropPadding: 0,
            prepare: { $0.loadHelperFixture() }
        ),
        Shot(id: "start-work/again", keys: "ghHO", crop: .dialog),
        Shot(
            id: "start-work/on-a-host", keys: "o" + typed("Fix the flaky link checker in docs-toolkit") + "<C-n>",
            crop: .dialog
        ),
    ]

    static let short = CGSize(width: 1440, height: 640)

    /// The Add or clone dialog for a user in many orgs, at the usual width or a narrower one.
    @MainActor static func manyOrgs(_ model: AppModel, width: CGFloat? = nil) {
        model.shotRepoLists = RepoListCache(
            lists: RepoListFixtures.manyOrgLists.mapValues { .init(at: Clock.now, listings: $0) },
            orgs: RepoListFixtures.manyOrgs.map(\.name)
        )
        model.shotAddRepoWidth = width
    }

    /// Five asks from four agents waiting on you (docs/agents/approvals.md).
    static let approvals: [Shot] = {
        let asks: @MainActor (AppModel) -> Void = { $0.approvals.queue = ApprovalQueue(asks: Fixtures.approvalAsks()) }
        return [
            Shot(id: "agents/approvals", keys: "gy", prepare: asks, fixture: "approvals"),
            Shot(id: "agents/approvals-next", keys: "gyy", crop: .dialog, prepare: asks, fixture: "approvals"),
            Shot(id: "agents/approvals-pill", crop: .titleBar, cropPadding: 0, prepare: asks, fixture: "approvals"),
            // The blocked and asking sessions' rows light up in the sidebar: no banner over their panes.
            Shot(id: "agents/approvals-lit", crop: .sidebar, prepare: asks, fixture: "approvals"),
            // A helper's ACP permission among the hooks' asks, selected: answered here or in its split, once.
            Shot(id: "agents/approvals-helper", keys: "gy4j", prepare: { model in
                asks(model)
                model.loadHelperFixture()
            }, fixture: "approvals"),
        ]
    }()

    static let agents: [Shot] = approvals + [
        Shot(id: "agents/guessed", size: short, keys: "2j", crop: .sidebar),
        // Settings › Agents › claude › Model calls: its part in heed's model calls, after a Test.
        Shot(
            id: "agents/model-calls", subject: .settings(.agents), size: CGSize(width: 1180, height: 720),
            prepare: { model in
                model.agentTab = .modelCalls
                model.llmTests["claude"] = .passed(AgentTestAnswer(
                    text: "Hello!",
                    model: "claude-haiku",
                    seconds: 2.9,
                    cost: 0.00026
                ))
            }
        ),
        // Settings › Agents › claude › Sessions: its own model and effort for its sessions, picked from its list.
        Shot(
            id: "agents/model-pickers", subject: .settings(.agents), size: CGSize(width: 1180, height: 860),
            prepare: { model in
                model.applyConfig(source: "[agents.claude]\nmodel = \"opus\"\neffort = \"high\"\n")
            }
        ),
        // Settings › Autopilot › Get it green: background runs on codex with a listed model and effort; conflicts on a
        // custom id.
        Shot(
            id: "agents/model-custom", subject: .settings(.pilot), size: CGSize(width: 1180, height: 1060),
            crop: .settingsSection, cropPadding: 8, item: "Get it green",
            prepare: { model in
                model.applyConfig(source: """
                [pilot]
                agent = "codex"
                model = "gpt-6-luna"
                effort = "high"
                merge_agent = "claude"
                merge_model = "team-proxy-small"
                """)
            }
        ),
        // Settings › Decisions & Hunch › Local decisions: screen snapshots on, with the fake world's invented counts;
        // advanced settings shown, for how long snapshots are kept.
        Shot(
            id: "agents/local-decisions", subject: .settings(.decisions), size: CGSize(width: 1180, height: 2150),
            prepare: { $0.settingsFilter.showAdvanced = true }
        ),
    ]

    static let hosts: [Shot] = [
        // gH: the hosts, with @devbox's checks; @gpu wants a key, @ci is down.
        Shot(
            id: "hosts/picker",
            keys: "<C-n>",
            crop: .dialog,
            prepare: { $0.perform(CommandInvocation(name: "host.open")) }
        ),
        Shot(
            id: "hosts/picker-auth",
            keys: "<C-n><C-n>",
            crop: .dialog,
            prepare: { $0.perform(CommandInvocation(name: "host.open")) }
        ),
        Shot(id: "hosts/picker-offline", crop: .dialog, prepare: { $0.perform(CommandInvocation(name: "host.open")) }),
        // A host without zmx: the line that installs it there.
        Shot(
            id: "hosts/picker-no-zmx", keys: "<C-n><C-n><C-n>", crop: .dialog,
            prepare: { $0.perform(CommandInvocation(name: "host.open")) }
        ),
        // The tailnet's machines that are not hosts yet, with gpu-box (Tailscale SSH) picked.
        Shot(
            id: "hosts/picker-tailnet", keys: "<C-n><C-n><C-n><C-n><C-n>", crop: .dialog,
            prepare: { $0.perform(CommandInvocation(name: "host.open")) }
        ),
        // Where are your projects on @devbox: made-up folders, the ones holding repos picked.
        Shot(
            id: "hosts/roots", crop: .dialog,
            prepare: { $0.perform(CommandInvocation(name: "host.roots", arguments: ["devbox"])) }
        ),
        // Repos with a host column: a registered and a discovered worktree on @devbox.
        Shot(id: "hosts/repos", worktrees: .all),
        // @ narrows a view to one host.
        Shot(id: "hosts/filter", keys: "@dev<CR>", worktrees: .all, crop: .worktreeTable),
        // A session on @devbox: the pane strip, the sidebar rail and chip, the status bar's host segment.
        Shot(id: "hosts/session", keys: "G"),
    ]

    static let pilot: [Shot] = [
        // Autopilot in Browse: where it is on (gw), what heed can do (C), Running now (N), Stalled (T), Done (D).
        Shot(id: "autopilot/can-do", keys: "gwC"),
        Shot(id: "autopilot/can-do-cleanup", keys: "gwCjl", crop: .autopilotDetail),
        Shot(id: "autopilot/tabs", keys: "gw", crop: .repoHeader),
        Shot(
            id: "autopilot/repo", keys: "gw",
            prepare: { $0.browse.go(to: .repo(Repo(org: "acme", name: "docs-toolkit"))) }
        ),
        Shot(id: "autopilot/matrix", keys: "gw", prepare: { $0.browse.go(to: nil) }),
        Shot(id: "autopilot/where", keys: "gwW", crop: .autopilotMatrix, cropPadding: 0),
        Shot(id: "autopilot/now", keys: "gwN"),
        // Now's helpers at work, live, one tile each; ↩ on a tile opens it in a split.
        Shot(id: "autopilot/now-helpers", keys: "gwNl", prepare: { $0.loadHelperFixture() }),
        Shot(
            id: "autopilot/now-helpers-tiles",
            keys: "gwNl",
            crop: .helperTiles,
            cropPadding: 0,
            prepare: { $0.loadHelperFixture() }
        ),
        Shot(id: "autopilot/now-helper-open", keys: "gwNll<CR>", prepare: { $0.loadHelperFixture() }),
        Shot(id: "autopilot/done", keys: "gwD", crop: .autopilotDone, cropPadding: 0),
        Shot(id: "autopilot/done-merge", keys: "gwDtt", crop: .autopilotDone),
        // Now: the PRs by card, stalled first; the selected PR's checklist, merge rules and timeline.
        Shot(id: "watch/stalled", keys: "gwT", crop: .list),
        Shot(id: "watch/visual", keys: "gwNjjvj", crop: .list),
        Shot(id: "watch/paused", keys: "gwNjjvjzp", crop: .list),
        Shot(id: "watch/detail", keys: "gwN", crop: .pilotDetail),
        // The green PR's checklist, and the conflicting one's.
        Shot(id: "watch/green", keys: "gwN/moved<CR>", crop: .pilotDetail),
        Shot(id: "watch/conflict", keys: "gwN/spec<CR>", crop: .pilotDetail),
        // Get it merged: a repo's merge queue with its runs, and the queues over the activity on Now's right.
        Shot(id: "watch/merge-queue", keys: "gwN/moved<CR>gM", crop: .pilotDetail),
        // No PR under the cursor: the right side shows what the capabilities that are not about one PR are doing.
        Shot(id: "watch/queues", crop: .pilotActivity, prepare: { model in
            model.showEveryWatchedPR()
            model.itemCursor[.watch] = 999
        }),
        Shot(id: "watch/heed", keys: "gwN/anchors<CR>", crop: .pilotDetail),
        // A bot that reviewed the PR and is not trusted yet: heed asks whether to trust its approvals (zT, zD).
        Shot(id: "watch/trust-reviewer", size: tall, keys: "gwN/anchors<CR>", crop: .pilotDetail, prepare: { model in
            model.commit(.pullDetailFetched(Fixtures.botReviewedDetail))
        }),
        Shot(id: "watch/inspector", crop: .inspector),
        // `z?`: what heed will do for the PR, and what holds it back.
        Shot(id: "watch/explain", keys: "gwN/anchors<CR>z?", crop: .dialog),
        Shot(id: "watch/prs", keys: ":prs<CR>", crop: .list),
        // Merging ahead of time: a PR ready to merge with merging off, merge now's confirmation, and a repo whose
        // merge settings cannot work.
        // These PRs are watched, not running: Running now (what gwN opens) does not list them, so the shots open
        // the list with no Autopilot query on it.
        Shot(id: "watch/ready", keys: "/backpressure<CR>", crop: .pilotDetail, prepare: { $0.showEveryWatchedPR() }),
        Shot(id: "watch/merge-now", keys: "/backpressure<CR>zM", crop: .confirm, prepare: { $0.showEveryWatchedPR() }),
        Shot(
            id: "watch/misconfigured",
            keys: "/arrowheads<CR>",
            crop: .pilotDetail,
            prepare: { $0.showEveryWatchedPR() }
        ),
    ]

    static let github: [Shot] = [
        Shot(id: "github/offline", keys: ":prs<CR>", highlight: [.syncBanner], prepare: { model in
            var state = model.github
            state.status = .offline("gh: could not resolve host api.github.com")
            model.commit(.githubSynced(state))
        }),
        // The PR's helper in a split under the session's panes (gW): its plan, story, diffs and the permission it asks.
        Shot(id: "sessions/helper-split", size: CGSize(width: 1440, height: 1000), keys: "gW", prepare: {
            $0.loadHelperFixture()
        }),
        Shot(id: "sessions/helper-zoom", size: CGSize(width: 1440, height: 1000), keys: "gWzo", prepare: {
            $0.loadHelperFixture()
        }),
        // Its close-out: what it did, the replies heed will post, and what you do with them.
        Shot(
            id: "sessions/helper-done", size: CGSize(width: 1440, height: 1000), keys: "gWzo", crop: .helperCloseOut,
            prepare: { $0.loadHelperFixture(done: true) }
        ),
        Shot(id: "github/prs", keys: ":prs<CR>"),
        Shot(id: "github/reader-pr", size: CGSize(width: 1440, height: 1600), keys: ":prs<CR>go"),
        // The setup wizard on the fake world's invented history: the Repos column's status, then each step.
        Shot(id: "github/repo-setup-repos", worktrees: .firstRepo, crop: .repoHeader),
        Shot(id: "github/repo-setup-1-sampling", worktrees: .all, crop: .dialog, prepare: { model in
            model.showRepoSetupSampling(Fixtures.main.repos[0].repo)
        }),
        Shot(id: "github/repo-setup-1-sample", keys: "M", worktrees: .all, crop: .dialog),
        Shot(id: "github/repo-setup-2-propose", size: tall, keys: "M<CR>", worktrees: .all, crop: .dialog),
        Shot(id: "github/repo-setup-3-validate", keys: "M<CR><CR>", worktrees: .all, crop: .dialog),
        Shot(id: "github/repo-setup-4-write", keys: "M<CR><CR><CR>", worktrees: .all, crop: .dialog),
    ]

    /// Tall enough for the wizard's whole proposal.
    private static let tall = CGSize(width: 1440, height: 1500)

    /// A refresh that found new, gone and reordered rows while an item is open: the banner's diff, with no answer
    /// behind it.
    @MainActor static func previewRefresh(_ model: AppModel) {
        let shown = model.browse.rows
        guard let first = shown.first, shown.count > 8 else { return }
        var fetched = Array(shown.dropLast(1))
        fetched.removeAll { $0.id == shown[6].id }
        fetched[4].updatedAt = first.updatedAt.addingTimeInterval(60)
        fetched[5].updatedAt = first.updatedAt.addingTimeInterval(30)
        for number in [9101, 9102, 9103] {
            let item = BrowseItem(
                repo: first.repo, number: number, title: ExternalText(
                    "Fresh report \(number)", source: .issueTitle, author: .unknown
                ), updatedAt: first.updatedAt.addingTimeInterval(Double(number - 9000))
            )
            fetched.append(item)
        }
        model.browse.previewPending(BrowseDiff.between(current: shown, fetched: fetched, order: .updated))
    }

    /// Browse (`gb`): an org's open items with the thread beside them, and the quick jump with a big org's warning.
    static let browse: [Shot] = [
        Shot(id: "github/browse", keys: "gb"),
        // The cursor off the list leaves the reader with nothing to show: the centred empty state.
        Shot(id: "github/browse-nothing-selected", prepare: { model in
            model.view = .browse
            model.itemCursor[.browse] = 999
        }),
        // For you: what waits on you, and what is new since you looked (the blue dots), as ordinary Browse lists.
        Shot(id: "github/browse-foryou", keys: "gF"),
        Shot(id: "github/browse-foryou-new", keys: "gFgF"),
        // The rail's groups fold on their own: Queries and Repos folded, each showing how many rows it hides.
        Shot(id: "github/browse-rail-folded", keys: "gb", prepare: { model in
            for group in ["queries", "repos"] {
                model.perform(CommandInvocation(
                    name: "rail.toggle", arguments: [RailCollapse.groupKey(rail: "browse", group: group)]
                ))
            }
        }),
        // The rail's order: Repos fill the top, Queries are clamped over Autopilot at the foot. A tall window keeps
        // Queries open (its rows capped at 40% of the rail); a short one folds them until you open them.
        Shot(
            id: "github/browse-rail-tall", size: CGSize(width: 1440, height: 1100), keys: "gb", crop: .browseRail,
            cropPadding: 0
        ),
        Shot(
            id: "github/browse-rail-short", size: CGSize(width: 1440, height: 680), keys: "gb", crop: .browseRail,
            cropPadding: 0
        ),
        // A repo: its header over the list and the reader, the tabs, how it stands, the actions as glyphs.
        Shot(id: "github/browse-repo", keys: "gb", prepare: { model in
            model.browse.go(to: .repo(Repo(org: "acme", name: "docs-toolkit")))
            // Queries is folded so the Repos group, the one this shot is in, shows whole: the rail is drawn unscrolled
            // here, and a group that did not fit left a sliver of its header's glyph at the foot.
            model.perform(CommandInvocation(
                name: "rail.toggle", arguments: [RailCollapse.groupKey(rail: "browse", group: "queries")]
            ))
        }),
        // A fresh install: no scope chosen, so the queries run inside every org with a checkout.
        Shot(id: "github/browse-fresh", keys: "gb", prepare: { model in
            model.browse.scopes = []
            model.browse.query = BrowseQuery(tokens: [.state(.open)])
            model.browse.activeQuery = nil
            model.browse.refilter()
        }),
        // Nothing checked out: the list asks for a repo first, and the counts are dashes.
        Shot(id: "github/browse-none", keys: "", prepare: { model in
            // Entering Browse reads the fake world's checkouts, so it is entered first and emptied after.
            model.view = .browse
            model.browse.scopes = []
            model.browse.query = BrowseQuery(tokens: [.state(.open)])
            model.browse.activeQuery = nil
            model.browse.setCheckouts(BrowseCheckouts(records: []))
            model.browse.refilter()
        }),
        // The only checkout is on GitHub Enterprise: Browse says why it searches nothing, not "check out a repo".
        Shot(id: "github/browse-other-host", keys: "", prepare: { model in
            model.view = .browse
            model.browse.scopes = []
            model.browse.query = BrowseQuery(tokens: [.state(.open)])
            model.browse.activeQuery = nil
            model.browse.setCheckouts(BrowseCheckouts(records: [
                RepoRecord(repo: Repo(org: "acme", name: "app"), path: "/Users/you/code/app", otherHost: "ghe.corp"),
            ]))
            model.browse.refilter()
        }),
        // A write to browse.sqlite failed: said once on the list, and what could not be kept is gone at the next start.
        Shot(id: "github/browse-write-notice", keys: "gb", prepare: { model in
            model.browse.showWriteProblem("the saved query “Bugs”", "disk I/O error")
        }),
        // A worktree git would not remove: the closed run's card says so, with git's words.
        Shot(id: "github/browse-close-stuck", keys: "gb", highlight: [.browseRun], prepare: { model in
            var run = browseRun(2830, .fix, phase: .working)
            _ = run.apply(.closed("closed"), at: Clock.now)
            run.kept = BrowseKept(
                unpushed: 0, dirty: 0, path: run.worktree, removalProblem: "cannot remove a locked working tree"
            )
            model.browse.runs.runs = [run]
        }),
        // heed's read of the item under the cursor, and the four verbs with the suggested one outlined (design 8).
        Shot(
            id: "github/browse-read",
            keys: "gb",
            highlight: [.browseRead, .browseWork],
            prepare: { $0.applyConfig(source: "[browse]\nruns = \"full\"\n") }
        ),
        // The default: agent edits are off, so Chat is the only agent action and the others say how to turn them on.
        Shot(id: "github/browse-runs-chat", keys: "gb", highlight: [.browseWork]),
        // An item under 50% agent-ready: Chat leads, Fix is on offer with a caveat (design 9).
        Shot(
            id: "github/browse-chat",
            keys: "gbjjj",
            highlight: [.browseWork],
            prepare: { $0.applyConfig(source: "[browse]\nruns = \"full\"\n") }
        ),
        // A pull request awaiting your review: Review leads (design 10).
        Shot(
            id: "github/browse-review",
            keys: "gbjjjjjj",
            highlight: [.browseWork],
            prepare: { $0.applyConfig(source: "[browse]\nruns = \"full\"\n") }
        ),
        // Work from an external contributor (a first-time contributor's pull request from a fork): the marker on its
        // row, and the banner that stays at the top of its reader.
        Shot(id: "github/browse-external", keys: "gb", prepare: { model in
            model.browse.items.insert(Fixtures.Browse.externalPull, at: 0)
            model.browse.refilter()
        }),
        // A Fix running in its temporary worktree: the feed, the steer line, Close and Keep as a session (design 6).
        Shot(id: "github/browse-run", keys: "gb", highlight: [.browseRun], prepare: { model in
            model.browse.runs.runs = [browseRun(2830, .fix)]
        }),
        // A run that could not start stays in the reader with its reason and what to do, not as a passing message.
        Shot(id: "github/browse-run-failed", keys: "gb", highlight: [.browseRun], prepare: { model in
            var run = browseRun(2830, .fix, phase: .preparing)
            _ = run.apply(
                .couldNotStart("could not read who opened #2830: gh could not be reached"), at: Clock.now
            )
            model.browse.runs.runs = [run]
        }),
        // A Chat in the OS sandbox: the chip in its header, and what the sandbox refused in the feed.
        Shot(id: "github/browse-sandboxed", keys: "gb", highlight: [.browseRun], prepare: { model in
            var run = browseRun(2830, .chat)
            run.sandbox = .readOnly
            run.note(OSSandbox.summary(.readOnly), at: Clock.now)
            run.apply(
                .toolCall(ACPToolCall(
                    id: "b1", title: "cat ~/.ssh/config", kind: .execute, status: .inProgress,
                    command: "cat ~/.ssh/config"
                )),
                at: Clock.now
            )
            run.apply(
                .toolCallUpdate(ACPToolCall(
                    id: "b1", status: .failed, content: [.text("cat: /Users/you/.ssh/config: Operation not permitted")]
                )),
                at: Clock.now
            )
            run.note(
                BrowseFeed.blockedPrefix + "registry.npmjs.org:443 is not on this run's list of hosts",
                at: Clock.now
            )
            model.browse.runs.runs = [run]
        }),
        // browse.sqlite could not be opened (a build with a newer schema wrote it): Browse works from memory and says
        // so.
        Shot(id: "github/browse-cache-notice", keys: "gb", prepare: { model in
            model.browse.showCacheProblem("schema version 9 is newer than this build's 3")
        }),
        // Closing a run whose worktree holds unpushed commits keeps it, and the reader says so until it is dealt with.
        Shot(id: "github/browse-close-kept", keys: "gb", highlight: [.browseRun], prepare: { model in
            var run = browseRun(2830, .fix, phase: .working)
            _ = run.apply(.closed("closed"), at: Clock.now)
            run.kept = BrowseKept(unpushed: 3, dirty: 0, path: run.worktree)
            model.browse.runs.runs = [run]
        }),
        // `t`: the words are typed into the line under the buttons, where they can be seen.
        Shot(
            id: "github/browse-tell", keys: "gbt" + typed("fix it on the 3.x branch too"), highlight: [.browseWork],
            prepare: { $0.applyConfig(source: "[browse]\nruns = \"full\"\n") }
        ),
        // The repo is not on this Mac: the clone card comes first (design 7).
        Shot(id: "github/browse-clone", keys: "gbjjj", highlight: [.browseRun], prepare: { model in
            var run = browseRun(94, .chat, phase: .needsClone)
            run.cloneRoot = "~/Projects"
            model.browse.runs.runs = [run]
        }),
        // A Review's draft, waiting for Post, Edit or Discard: a review is public, so nothing is posted before.
        Shot(id: "github/browse-review-draft", keys: "gbjjjjjj", highlight: [.browseRun], prepare: { model in
            model.browse.runs.runs = [browseRun(412, .review, phase: .done(.endTurn))]
        }),
        // A refresh while an item is open: new, gone and reordered rows wait behind the banner (the rows on screen
        // already took their new fields).
        Shot(id: "github/browse-refresh-banner", keys: "gb", prepare: { model in
            Shots.previewRefresh(model)
        }),
        Shot(
            id: "github/browse-refresh-banner-third",
            size: CGSize(width: 480, height: 900),
            keys: "gb",
            prepare: { model in
                Shots.previewRefresh(model)
            }
        ),
        // The rail's tree: acme and globex open, Only my 4 repos first under acme and the scope (the chip says so).
        Shot(id: "github/browse-rail-expanded", keys: "gb", prepare: { model in
            model.browse.toggleExpansion(of: "globex")
            model.browse.query = BrowseQuery(scope: .ownRepos("acme"), tokens: [.state(.open)])
            model.browse.activeQuery = nil
            model.browse.refilter()
        }),
        Shot(id: "github/browse-scope", keys: "gb<D-k>gl"),
        // The reader's GitHub button, with its key (gB), beside the thread's own header.
        Shot(id: "github/browse-open", keys: "gb", crop: .browseDetail, cropPadding: 0),
        // A right-click on a row: open and copy, the agent (the suggestion first, what does not fit greyed with why),
        // the session and the goal, pick, and the writes to GitHub.
        Shot(
            id: "github/browse-menu", subject: .browseMenu(0), size: CGSize(width: 400, height: 900), keys: "gb",
            crop: .contextMenu, cropPadding: 20
        ),
        // Four items picked: the reader is the bulk panel (design 4).
        Shot(id: "github/browse-bulk", keys: "gb<Space>j<Space>jjj<Space>jjjj<Space>"),
        // Half width (720): icon rail and list, the reader pushed over them (designs 11, 12).
        Shot(id: "github/browse-half-list", size: CGSize(width: 720, height: 900), keys: "gb"),
        Shot(id: "github/browse-half-detail", size: CGSize(width: 720, height: 900), keys: "gb", prepare: { model in
            model.browse.reading = true
        }),
        Shot(
            id: "github/browse-half-bulk", size: CGSize(width: 720, height: 900),
            keys: "gb<Space>j<Space>jjj<Space>"
        ),
        // Third width (480): no rail, two-line rows, the reader pushed, the jump sheet, bulk as a bottom sheet
        // (designs 13 to 16).
        Shot(id: "github/browse-third-list", size: CGSize(width: 480, height: 900), keys: "gb"),
        Shot(id: "github/browse-third-detail", size: CGSize(width: 480, height: 900), keys: "gb", prepare: { model in
            model.browse.reading = true
        }),
        Shot(id: "github/browse-third-scope", size: CGSize(width: 480, height: 900), prepare: { model in
            // The sheet takes the keys while it is up, so Browse comes first and the sheet opens after.
            model.perform(CommandInvocation(name: "view.browse"))
            model.openBrowseJumpSheet()
        }),
        Shot(
            id: "github/browse-third-bulk", size: CGSize(width: 480, height: 900),
            keys: "gb<Space>j<Space>jjj<Space>"
        ),
        // The filter card with filters on: the type and age as quiet chips, the added ones in the filter blue.
        Shot(id: "github/browse-filter-chips", keys: "gb", prepare: { model in
            model.browse.applyBuilder(BrowseQuery(
                scope: .org("acme"), tokens: [.state(.open), .label(.any, ["bug"]), .assignee("@me")]
            ))
        }),
        // The add-filter list under the field: typing narrows the fields, it opens from the field's left edge.
        Shot(id: "github/browse-filter-open", keys: "gb/la", prepare: { model in
            model.browse.applyBuilder(BrowseQuery(
                scope: .org("acme"), tokens: [.state(.open), .label(.any, ["bug"]), .assignee("@me")]
            ))
        }),
        Shot(id: "github/browse-half-filter", size: CGSize(width: 720, height: 900), keys: "gb", prepare: { model in
            model.browse.applyBuilder(BrowseQuery(
                scope: .org("acme"), tokens: [.state(.open), .label(.any, ["bug"]), .assignee("@me")]
            ))
        }),
        Shot(id: "github/browse-third-filter", size: CGSize(width: 480, height: 900), keys: "gb", prepare: { model in
            model.browse.applyBuilder(BrowseQuery(
                scope: .org("acme"), tokens: [.state(.open), .label(.any, ["bug"]), .assignee("@me")]
            ))
        }),
        // `/`: words, read into tokens (the fixture's answer, no model); the fields below them.
        Shot(id: "github/browse-build-type", keys: "gb/agent ready bugs nobody touched<CR>"),
        // A field's value picker: two labels ticked, any / all / none, the live count, the raw query.
        Shot(id: "github/browse-build-edit", keys: "gb/lab<CR><Space><Down><Down><Space>"),
        // Below 640 the same popover is a sheet across the window: a field's value picker at the third width.
        Shot(
            id: "github/browse-third-build", size: CGSize(width: 480, height: 900),
            keys: "gb/lab<CR><Space><Down><Down><Space>"
        ),
        Shot(id: "github/browse-save", keys: "gb/lab<CR><Space><D-s>"),
        // The big org's view builder, opened from the quick jump's guidance.
        Shot(id: "github/browse-org-view", keys: "gb<D-k>gl<CR><CR><Down><CR>"),
    ]

    private static func browseRun(
        _ number: Int, _ verb: BrowseVerb, phase: BrowseRun.Phase = .working
    ) -> BrowseRun {
        let item = Fixtures.Browse.cached.first { $0.number == number }!
        return Fixtures.Browse.FakeAgent.run(item, verb: verb, phase: phase)
    }

    /// How we work here: the repo's tab, a note's sheet, and the card heed adds to the right rail.
    static let howWeWork: [Shot] = [
        Shot(id: "sessions/how-we-work", prepare: { model in seedNotes(model) }),
        Shot(id: "sessions/how-we-work-edit", keys: "<CR>", prepare: { model in seedNotes(model) }),
        Shot(id: "sessions/how-we-work-added", crop: .notesCard, prepare: { model in
            let notes = NotesFixtures.docsToolkit
            model.howWeWork.keep(notes)
            model.howWeWork.announce([NotesFixtures.justAdded], in: NotesFixtures.repo)
        }),
    ]

    /// A change that undoes a settled decision: the call-out under Summary in the right rail.
    static let undoesDecision: [Shot] = [
        Shot(id: "sessions/undoes-decision", prepare: { model in showUndoes(model) }),
        Shot(id: "sessions/undoes-decision-open", crop: .undoesCard, prepare: { model in
            showUndoes(model)
            if let id = model.currentSession?.id { model.undoes.toggleOpen(id) }
        }),
    ]

    @MainActor static func showUndoes(_ model: AppModel) {
        guard let session = model.currentSession else { return }
        model.undoes.show(Fixtures.Undoes.retryCap(session: session.id))
    }

    @MainActor static func seedNotes(_ model: AppModel) {
        model.howWeWork.keep(NotesFixtures.docsToolkit, importsAgents: true)
        model.showNotes(of: Repo(org: "acme", name: "docs-toolkit"))
    }

    static let worktrees: [Shot] = [
        // A repo picked in the rail: its header (tabs, how it stands, actions), its worktrees, cleanup at the foot.
        Shot(
            id: "worktrees/repos", worktrees: .firstRepo,
            highlight: [.browseRail, .repoHeader, .worktreeTable, .cleanupBar]
        ),
        // All worktrees, grouped by repo.
        Shot(id: "worktrees/repos-all", worktrees: .all),
        Shot(id: "worktrees/repos-filtered", keys: "/fix<CR>", worktrees: .all, crop: .worktreeTable),
        // No repos under the roots yet: where to look, and the next step.
        Shot(id: "worktrees/repos-empty", size: CGSize(width: 1440, height: 760), worktrees: .all, fixture: "empty"),
        Shot(id: "worktrees/repo-header", size: short, worktrees: .firstRepo, crop: .repoHeader),
        // Add or clone: your GitHub repos and your orgs', where each already is; typing narrows, space picks.
        Shot(id: "worktrees/add-repo", keys: "a", worktrees: .all, crop: .addRepo),
        Shot(
            id: "worktrees/add-repo-picked",
            keys: "a" + "acme/an<Space><C-n><Space>",
            worktrees: .all,
            crop: .addRepo
        ),
        Shot(id: "worktrees/add-repo-org", keys: "a<Tab><Tab>", worktrees: .all, crop: .addRepo),
        Shot(id: "worktrees/add-repo-typed", keys: "a" + "acme/brand-new", worktrees: .all, crop: .addRepo),
        Shot(id: "worktrees/add-repo-folder", keys: "a" + "~/Projects/side-project", worktrees: .all, crop: .addRepo),
        // Many orgs: two rows of chips at most, the rest behind "+N more", the chosen org always shown.
        Shot(id: "worktrees/add-repo-many-orgs", keys: "a", worktrees: .all, crop: .addRepo, prepare: { manyOrgs($0) }),
        Shot(
            id: "worktrees/add-repo-many-orgs-picked",
            keys: "a" + String(repeating: "<Tab>", count: 14), worktrees: .all,
            crop: .addRepo,
            prepare: { manyOrgs($0) }
        ),
        Shot(
            id: "worktrees/add-repo-many-orgs-menu",
            keys: "a<C-o><C-n><C-n>", worktrees: .all,
            crop: .addRepo,
            prepare: { manyOrgs($0) }
        ),
        Shot(
            id: "worktrees/add-repo-many-orgs-narrow",
            keys: "a", worktrees: .all,
            crop: .addRepo,
            prepare: { manyOrgs($0, width: 700) }
        ),
        Shot(id: "worktrees/import-worktree", keys: "Iw", crop: .picker),
        // Typing narrows by repo, branch or the path below its root, and marks what matched.
        Shot(id: "worktrees/import-worktree-filtered", keys: "Iwgantt", crop: .picker),
        Shot(id: "worktrees/import-path", keys: "Ip" + "code/wt/docs-toolkit/toc", crop: .picker),
        Shot(id: "worktrees/import-agent", keys: "Ia", crop: .picker),
        Shot(id: "worktrees/remove", keys: "4jvjd", worktrees: .all, crop: .confirm),
        Shot(id: "worktrees/cleanup-off", worktrees: .all, crop: .cleanupBar),
        Shot(id: "worktrees/cleanup", worktrees: .all, crop: .cleanupBar, prepare: { model in
            model.applyConfig(source: "[cleanup]\nenabled = true\nidle_days = 3\n")
        }),
        // A chat closed 40 days ago: its scratch folder goes with the cleanup too.
        Shot(id: "worktrees/cleanup-chats", worktrees: .all, crop: .cleanupBar, prepare: withOldChat),
        Shot(id: "worktrees/cleanup-chats-confirm", keys: "gC", worktrees: .all, crop: .confirm, prepare: withOldChat),
        // Work saved 120 days ago, past keep_archive_days: cleanup drops it, and says so first.
        Shot(id: "worktrees/cleanup-archives", keys: "gC", worktrees: .all, crop: .confirm, prepare: withOldArchive),
        Shot(id: "worktrees/setup", worktrees: .all, crop: .setupBanner, prepare: withSetupProposals),
        Shot(id: "worktrees/setup-review", keys: "S", worktrees: .all, crop: .confirm, prepare: withSetupProposals),
    ]

    /// Cleanup on, and a chat closed 40 days ago whose scratch folder is still there.
    private static let withOldChat: @MainActor (AppModel) -> Void = { model in
        model.applyConfig(source: "[cleanup]\nenabled = true\nidle_days = 3\nask_before_sweep = true\n")
        var entry = Fixtures.closedChat
        entry.closedAt = Clock.now.addingTimeInterval(-40 * 86400)
        entry.session.workspace = .chat(ChatFolder(
            .scratch, path: "/Users/you/Library/Application Support/Heed/chats/2026-09-03-rows-differ-exports"
        ))
        model.commit(.sessionClosed(entry))
    }

    /// Cleanup on (asking first), and work saved from a removed worktree 120 days ago.
    private static let withOldArchive: @MainActor (AppModel) -> Void = { model in
        model.applyConfig(source: "[cleanup]\nenabled = true\nidle_days = 3\nask_before_sweep = true\n")
        let repo = Repo(org: "acme", name: "docs-toolkit")
        model.commit(.archivesListed(repo: repo, location: .local, [ArchiveRef(
            repo: repo, branch: "toc-experiment", commit: "4e1f0a2",
            archivedAt: Clock.now.addingTimeInterval(-120 * 86400), unpushed: 2
        )]))
    }

    /// The session under the cursor with tasks of several sources, as a worktree with a mise config, a Makefile, a
    /// package.json and a launch configuration offers them, and a built-in command the repo defines no task for.
    private static let withDiscoveredTasks: @MainActor (AppModel) -> Void = { model in
        model.showTasks([
            TaskSpec(name: "test", command: "mise run test", source: .mise, detail: "Runs the unit tests"),
            TaskSpec(name: "lint", command: "mise run lint", source: .mise),
            TaskSpec(name: "check", command: "mise run check", source: .mise, detail: "Format, lint, then test"),
            TaskSpec(name: "docs", command: "make docs", source: .make, detail: "Builds the docs"),
            TaskSpec(name: "dev", command: "npm run dev", source: .packageJSON, detail: "vite"),
            TaskSpec(
                name: "Launch docs server", command: "code .", source: .vscode, detail: "launch.json · node",
                opensInEditor: true
            ),
            TaskSpec(name: "dotnet test", command: "dotnet test", source: .dotnet, builtIn: true),
        ])
        // `test` ran a while ago in this session's card: the palette says how it went.
        model.showRuns(
            [.init(name: "test", pane: "run-test-live", exit: 0, ranFor: 134, endedAgo: 120)],
            focused: false
        )
    }

    enum RunControlShot { case idle, running, passed, failed, none, palette }

    /// The session under the cursor with the tasks of `withDiscoveredTasks` (and a pinned one), and its Runs card in
    /// the
    /// state the footer's control shows.
    static func withRunControl(_ shot: RunControlShot) -> @MainActor (AppModel) -> Void {
        { model in
            let all = [
                TaskSpec(name: "deploy docs", command: "mise run docs:deploy", source: .config),
                TaskSpec(name: "test", command: "mise run test", source: .config),
                TaskSpec(name: "build", command: "mise run build", source: .config),
                TaskSpec(name: "lint", command: "mise run lint", source: .mise, detail: "Run the linters"),
                TaskSpec(name: "shots", command: "mise run shots", source: .mise, detail: "Render the docs shots"),
                TaskSpec(name: "dotnet test", command: "dotnet test", source: .dotnet, builtIn: true),
            ]
            model.showTasks(shot == .none ? [] : all)
            switch shot {
            case .idle, .none: break
            case .running:
                model.showRuns(
                    [.init(name: "test", pane: "rc-test", exit: nil, ranFor: 42, endedAgo: 0)],
                    focused: false
                )
            case .passed:
                model.showRuns(
                    [.init(name: "test", pane: "rc-test", exit: 0, ranFor: 60, endedAgo: 120)],
                    focused: false
                )
            case .failed:
                model.showRuns(
                    [.init(name: "test", pane: "rc-test", exit: 1, ranFor: 60, endedAgo: 300)],
                    focused: false
                )
            case .palette:
                model.showRuns([
                    .init(name: "test", pane: "rc-test", exit: 0, ranFor: 60, endedAgo: 120, source: .config),
                    .init(name: "build", pane: "rc-build", exit: 1, ranFor: 30, endedAgo: 300, source: .config),
                ], focused: false)
                if let session = model.currentSession, let path = model.taskWorktree(of: session)?.path {
                    var history = TaskHistory()
                    for (index, took) in [52.0, 61, 58, 60, 55].enumerated() {
                        history.record(.init(
                            duration: took,
                            exit: index == 2 ? 1 : 0,
                            at: Date(timeIntervalSince1970: Double(index))
                        ))
                    }
                    model.taskHistory[TaskPalette.historyKey(directory: path, source: .config, name: "test")] = history
                }
            }
        }
    }

    /// The anchors session's Runs card: `test` running, `lint` and `docs` passed (the design's run-live board), or with
    /// `test` failed after 2 m 14 s (run-mode).
    private static func withRuns(
        failed: Bool = false, focused: Bool = false, menu: Bool = false
    ) -> @MainActor (AppModel) -> Void {
        { model in
            model.showRuns([
                failed
                    ? .init(name: "test", pane: "run-test-failed", exit: 1, ranFor: 134, endedAgo: 10)
                    : .init(name: "test", pane: "run-test-live", exit: nil, ranFor: 14, endedAgo: 0),
                .init(name: "lint", pane: "run-lint", exit: 0, ranFor: 6, endedAgo: 300),
                .init(name: "docs", pane: "run-docs", exit: 0, ranFor: 4, endedAgo: 600),
            ], focused: focused)
            model.runsMenuOpen = menu
        }
    }

    /// Every repo of the fake world with a pnpm lockfile, so Repos proposes its setup.
    private static let withSetupProposals: @MainActor (AppModel) -> Void = { model in
        // Proposals are only offered while heed does not install per worktree (`SetupRules.proposalApplies`).
        model.applyConfig(source: "[worktrees]\ninstall_per_worktree = false\n")
        for record in model.repos {
            model.propose(SetupProposal(commands: ["pnpm install"], reasons: ["pnpm-lock.yaml"]), for: record)
        }
    }

    static let diff: [Shot] = [
        Shot(id: "diff/overlay", keys: "gd"),
        Shot(id: "diff/split", keys: "gdt"),
        // Lines selected, as a drag over them or `v` selects them.
        Shot(id: "diff/select", keys: "gdjjvjj"),
        // Lines selected and `a`: the composer under the last of them, naming the range.
        Shot(id: "diff/range", keys: "gdjjvja" + typed(noteText)),
        // `a` on a line: the composer under it, a note being typed.
        Shot(id: "diff/note", keys: "gdjja" + typed(noteText)),
        // Added to the batch: a card under the line, the header counts it and offers to send it.
        Shot(id: "diff/note-queued", keys: "gdjja" + typed(noteText) + "<CR>"),
        // The scope menu: the worktree, each pull request the session opened, all of them.
        Shot(id: "diff/scope-menu", keys: "gdp"),
        // A click on the scope bar runs `diff.scope`; the command line runs the same invocation.
        Shot(id: "diff/scope-staged", keys: "gd" + typed(":diff.scope staged") + "<CR>"),
        // A pull request's diff (`gh pr diff`), and the composer offering a PR comment.
        Shot(id: "diff/pull", keys: "gd]s"),
        Shot(id: "diff/pull-comment", keys: "gd]sjja<Tab>" + typed(noteText)),
        // The PR's review threads under their lines: the diff opens on the first one (`go`, or the PR card's count).
        // Opening it picks the thread for the agent (an amber card); space takes it back out.
        Shot(id: "diff/threads", keys: "go<Space>"),
        // One picked for the agent: an amber card, and the header counts it with "Send 1 to the agent".
        Shot(id: "diff/threads-picked", keys: "go"),
    ]

    static let noteText = "Lowercase the slug once in the helper instead of at each call site."

    /// Insights (`gh`): the dashboard first; D from there is History, every other view a capital away.
    static let history: [Shot] = [
        Shot(id: "history/dashboard", keys: "gh"),
        Shot(
            id: "history/dashboard-calendar",
            size: CGSize(width: 1440, height: 1100),
            keys: "gh",
            crop: .dashboardCalendar,
            cropPadding: 0
        ),
        Shot(
            id: "history/dashboard-goals",
            size: CGSize(width: 1440, height: 1100),
            keys: "gh",
            crop: .dashboardGoals,
            cropPadding: 0
        ),
        Shot(
            id: "history/dashboard-agents",
            size: CGSize(width: 1440, height: 1100),
            keys: "gh",
            crop: .dashboardAgents,
            cropPadding: 0
        ),
        Shot(id: "history/dashboard-tiles", keys: "gh", crop: .dashboardTiles, cropPadding: 0),
        // Four weeks: r steps the range on from a week.
        Shot(id: "history/dashboard-weeks", keys: "ghr"),
        // What shipped, the cursor on the second card.
        Shot(id: "history/dashboard-shipped", keys: "ghj", crop: .dashboardShipped),
        Shot(
            id: "history/dashboard-bests", size: CGSize(width: 1440, height: 1500), keys: "gh", crop: .dashboardBests
        ),
        // With the closed chat: a quiet line in its day.
        Shot(id: "history/history", keys: "ghH", prepare: withChats),
        Shot(id: "history/detail", keys: "ghH", crop: .historyDetail, prepare: withChats),
        Shot(id: "history/filters", keys: "ghH", crop: .filterPill),
        // Facets as tokens: merged work only, with the keys' own narrowing (outcome, t) shown beside them.
        Shot(id: "history/filtered", keys: "ghH/outcome:merged<CR>", prepare: withChats),
        Shot(id: "history/pane-tabs", keys: "ghL", crop: .historyPaneBar, cropPadding: 0),
        // e: every event as its own line, as the timeline was.
        Shot(id: "history/every-event", keys: "ghHe"),
        // Only worktrees: removed ones struck through, with what was saved.
        Shot(id: "history/every-event-worktrees", keys: "ghHeKK"),
        Shot(id: "history/every-event-detail", keys: "ghHeKK/flowchart<CR>", crop: .historyDetail),
        Shot(id: "history/mindmap", keys: "ghM"),
        Shot(id: "history/mindmap-detail", keys: "ghM", crop: .mindmapDetail, cropPadding: 0),
        Shot(id: "history/mindmap-columns", keys: "ghM", crop: .mindmapColumns, cropPadding: 0),
        Shot(id: "history/mindmap-work", keys: "ghMljl"),
        Shot(id: "history/standup", keys: "ghU"),
        Shot(
            id: "history/standup-detail",
            size: CGSize(width: 1440, height: 480),
            keys: "ghU",
            crop: .standupDetail,
            cropPadding: 0
        ),
        Shot(
            id: "history/standup-list",
            size: CGSize(width: 1440, height: 560),
            keys: "ghU",
            crop: .standupList,
            cropPadding: 0
        ),
        Shot(id: "history/mindmap-inside", keys: "ghMjl"),
        // Tall enough for the Numbers card whole under the summary: at the default height the clamped island cuts it.
        Shot(id: "history/ledger", size: CGSize(width: 1440, height: 1000), keys: "ghL"),
        // An entry with three versions, the second shown: what it changed from the first.
        Shot(id: "history/ledger-versions", keys: "ghLj<lt>", crop: .ledgerDetail, cropPadding: 0),
        Shot(
            id: "history/ledger-list",
            size: CGSize(width: 1440, height: 520),
            keys: "ghL",
            crop: .ledgerList,
            cropPadding: 0
        ),
        // Audit (A): what heed and the agents did outside this Mac, the push held after a stranger's comment on top.
        Shot(id: "history/audit", keys: "ghA"),
        Shot(
            id: "history/audit-list", size: CGSize(width: 1440, height: 620), keys: "ghA", crop: .auditList,
            cropPadding: 0
        ),
        Shot(id: "history/audit-detail", keys: "ghA", crop: .auditDetail, cropPadding: 0),
        // Autopilot's merge of the anchors fix, on mira's approval.
        Shot(id: "history/audit-merge", keys: "ghAjjj", crop: .auditDetail, cropPadding: 0),
        // A release on a watched repo that nothing in heed explains.
        Shot(id: "history/audit-outside", keys: "ghAjjjjj", crop: .auditDetail, cropPadding: 0),
        // The grants: the Always rule, the trusted bot, and a rule found in a repo's settings before Audit.
        Shot(id: "history/audit-grants", keys: "ghA<Tab>"),
        // OpenTelemetry (T): the agents' own spans as an observability view, the wait going on now on top.
        Shot(id: "history/telemetry", size: CGSize(width: 1600, height: 1000), keys: "ghT"),
        // The span query: only bash calls that failed.
        Shot(
            id: "history/telemetry-query", size: CGSize(width: 1600, height: 1000),
            keys: "ghT/tool:bash<Space>status:error<CR>"
        ),
        // claude sent its telemetry to a collector of yours: heed forwards it, and says so until P turns it off.
        Shot(
            id: "history/telemetry-proxy", size: CGSize(width: 1600, height: 1000), keys: "ghT",
            crop: .telemetryBanner, cropPadding: 0, prepare: { model in
                model.telemetry.showProxyInShots()
            }
        ),
        Shot(
            id: "history/telemetry-tiles",
            size: CGSize(width: 1600, height: 1000),
            keys: "ghT",
            crop: .telemetryTiles
        ),
        Shot(
            id: "history/telemetry-panels", size: CGSize(width: 1600, height: 1000), keys: "ghT", crop: .telemetryPanels
        ),
        // The second span's trace, under the table.
        Shot(
            id: "history/telemetry-trace",
            size: CGSize(width: 1600, height: 1000),
            keys: "ghTjj",
            crop: .telemetryTrace
        ),
        // A session's trace (t on Fix broken anchors): its last three turns, the run of dotnet test selected.
        Shot(
            id: "history/trace",
            keys: "kll",
            prepare: { $0.perform(CommandInvocation(name: "session.trace", arguments: ["s1"])) }
        ),
        Shot(id: "history/trace-detail", keys: "kll", crop: .traceDetail, prepare: { model in
            model.perform(CommandInvocation(name: "session.trace", arguments: ["s1"]))
        }),
        // The abandoned spike: its follow-up, the agent time an estimate.
        Shot(id: "history/ledger-detail", keys: "ghLjjj", crop: .ledgerDetail, cropPadding: 0),
    ]

    /// The new-goal wizard on the designs' goal (`WizardFixtures`): each stage, the bars, the prompt in its states, the
    /// TL;DR over the wizard (at Getting it done, where it says where the goal is going) and over a goal's page.
    static let wizard: [Shot] = [
        Shot(
            id: "goals/wizard-plan",
            size: CGSize(width: 1440, height: 1220),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { $0.loadWizardFixture(.plan) }
        ),
        // A goal made from a session with a handoff: the agent's handoff above the planner's first question.
        Shot(id: "goals/wizard-plan-handoff", crop: .wizardPlan, cropPadding: 0, prepare: { $0.loadHandoffFixture() }),
        Shot(id: "goals/wizard-scene", prepare: { $0.loadWizardFixture(.plan) }),
        Shot(id: "goals/wizard-discard", keys: "D", prepare: { $0.loadWizardFixture(.plan) }),
        Shot(id: "goals/wizard-meters", crop: .wizardMeters, cropPadding: 16, prepare: { $0.loadWizardFixture(.plan) }),
        Shot(id: "goals/wizard-rail", crop: .wizardRail, cropPadding: 0, prepare: { $0.loadWizardFixture(.doneWhen) }),
        Shot(
            id: "goals/wizard-plan-item",
            size: CGSize(width: 1440, height: 1220),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { model in
                model.loadWizardFixture(.plan)
                model.goals.wizard.row = 2
                model.perform(CommandInvocation(name: "wizard.expand"))
            }
        ),
        Shot(
            id: "goals/wizard-plan-raw",
            size: CGSize(width: 1440, height: 1220),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { model in
                model.loadWizardFixture(.plan)
                model.perform(CommandInvocation(name: "wizard.raw"))
            }
        ),
        Shot(
            id: "goals/wizard-prompt-working",
            size: CGSize(width: 1440, height: 1220),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { model in
                model.loadWizardFixture(.plan)
                model.goals.wizard.busy[WizardFixtures.goalID] = "reviewing item 3"
            }
        ),
        Shot(
            id: "goals/wizard-prompt-not-ready",
            size: CGSize(width: 1440, height: 1220),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { model in
                model.loadWizardFixture(.plan)
                model.loadWizardNotReady()
            }
        ),
        Shot(
            id: "goals/wizard-done",
            size: CGSize(width: 1440, height: 1220),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { $0.loadWizardFixture(.doneWhen) }
        ),
        Shot(
            id: "goals/wizard-done-add",
            size: CGSize(width: 1440, height: 1220),
            keys: "a",
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { model in
                model.loadWizardFixture(.doneWhen)
                model.goals.wizard.typing = WizardBrowser.Typing(
                    kind: .addLine,
                    text: "the docs build does not get slower"
                )
            }
        ),
        Shot(
            id: "goals/wizard-tldr",
            keys: "T",
            crop: .tldr,
            cropPadding: 0,
            prepare: { $0.loadWizardFixture(.gettingItDone) }
        ),
        Shot(id: "goals/wizard-tldr-page", goal: "anchors-survive-page-moves", keys: "T", crop: .tldr, cropPadding: 16),
    ] + split

    /// Getting it done (`WizardFixtures.fineSplit`): the sliders and the live distribution, a part picked, GitHub
    /// tracking on, the launch moment, and the goal's page while it builds.
    static let split: [Shot] = [
        Shot(
            id: "goals/go",
            size: CGSize(width: 1440, height: 1220),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { $0.loadWizardFixture(.gettingItDone) }
        ),
        Shot(id: "goals/go-scene", prepare: { $0.loadWizardFixture(.gettingItDone) }),
        Shot(
            id: "goals/go-part",
            size: CGSize(width: 1440, height: 1220),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { model in
                model.loadWizardFixture(.gettingItDone)
                model.perform(CommandInvocation(name: "go.part", arguments: ["3"]))
            }
        ),
        Shot(
            id: "goals/go-small",
            size: CGSize(width: 1440, height: 1220),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { model in
                model.loadWizardFixture(.gettingItDone)
                model.perform(CommandInvocation(name: "go.pick", arguments: ["granularity", "1"]))
                model.perform(CommandInvocation(name: "go.pick", arguments: ["budget", "10"]))
            }
        ),
        Shot(
            id: "goals/go-github",
            size: CGSize(width: 1440, height: 1500),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { model in
                model.loadWizardFixture(.gettingItDone)
                model.loadWizardTracking()
            }
        ),
        Shot(
            id: "goals/go-launch",
            size: CGSize(width: 1440, height: 1220),
            crop: .goalWizard,
            cropPadding: 0,
            prepare: { model in
                model.loadWizardFixture(.gettingItDone)
                model.goals.wizard.launching = WizardBrowser.Launch(
                    at: Clock.now.addingTimeInterval(-1.4),
                    agents: 3,
                    tracking: false
                )
            }
        ),
        // The goal in the list once it went: its row reads as its page does.
        Shot(id: "goals/page-list", crop: .goalsList, cropPadding: 0, prepare: { $0.loadSplitFixture(.page) }),
    ]

    /// Goals (`gG`), on the fake world's goals (`GoalFixtures`).
    static let goals: [Shot] = wizard + [
        Shot(id: "goals/goals", keys: "gG"),
        // Goals in a narrow window (the list rail shut, the lead page in one column) and with none yet.
        Shot(id: "goals/narrow", size: CGSize(width: 760, height: 900), keys: "gG"),
        Shot(id: "goals/empty", keys: "gG", prepare: { $0.goals.apply(.empty) }),
        // Goals with no plan yet (nothing on it; sessions, a source and a tracker on it), an archived one that offers
        // deleting it, the dialog that names what goes, and the rail with the archived goal selected.
        Shot(id: "goals/noplan", prepare: { $0.loadGoalDeleteFixture(open: GoalsBrowser.emptyGoal) }),
        Shot(id: "goals/noplan-busy", prepare: { $0.loadGoalDeleteFixture(open: GoalsBrowser.busyGoal) }),
        Shot(id: "goals/archived", prepare: { $0.loadGoalDeleteFixture(open: GoalsBrowser.archivedGoal) }),
        Shot(
            id: "goals/delete", then: ["D", "", "", ""],
            prepare: { $0.loadGoalDeleteFixture(open: GoalsBrowser.archivedGoal) }
        ),
        Shot(
            id: "goals/delete-rail", crop: .goalsList, cropPadding: 0,
            prepare: { $0.loadGoalDeleteFixture(open: GoalsBrowser.archivedGoal) }
        ),
        // The list rail in all eight states: quiet, dense, one group folded, and the rail shut.
        Shot(
            id: "goals/rail",
            size: CGSize(width: 1440, height: 1200),
            crop: .goalsList,
            cropPadding: 0,
            prepare: { $0.loadRailStatesFixture() }
        ),
        Shot(
            id: "goals/rail-dense",
            size: CGSize(width: 1440, height: 1200),
            crop: .goalsList,
            cropPadding: 0,
            prepare: { $0.loadRailStatesFixture(dense: true) }
        ),
        Shot(
            id: "goals/rail-folded",
            size: CGSize(width: 1440, height: 1200),
            crop: .goalsList,
            cropPadding: 0,
            prepare: { $0.loadRailStatesFixture(fold: .done) }
        ),
        Shot(
            id: "goals/rail-shut",
            size: CGSize(width: 1440, height: 1200),
            crop: .goalsList,
            cropPadding: 0,
            prepare: { $0.loadRailStatesFixture(shut: true) }
        ),
        // The goal with three versions: what is on it, its PRs and where its work was left.
        Shot(id: "goals/doc", goal: "anchors-survive-page-moves", keys: "E"),
        // The running goal (the anchors goal, whose lead is a chat): the Lead page with its rail, the header, the
        // rail's
        // hover outline, a proposal's confirm chips, typing to the lead, the lead lost, stalled, paused and done, and a
        // lead that is a terminal tab. The Board and the Plan are the other two pages.
        Shot(id: "goals/lead", prepare: { $0.loadRunningGoalFixture(.running) }),
        Shot(id: "goals/lead-header", crop: .goalRunHeader, cropPadding: 8, prepare: {
            $0.loadRunningGoalFixture(.running)
        }),
        Shot(id: "goals/lead-rail", crop: .goalRail, cropPadding: 8, prepare: {
            $0.loadRunningGoalFixture(.running)
        }),
        Shot(id: "goals/lead-outline", crop: .goalOutline, cropPadding: 16, prepare: {
            $0.loadRunningGoalFixture(.running)
            $0.goals.outlineShown = true
            $0.goals.railFilter.set("valid")
        }),
        Shot(id: "goals/lead-proposal", crop: .goalLead, cropPadding: 8, prepare: {
            $0.loadRunningGoalFixture(.proposal)
        }),
        Shot(id: "goals/lead-typing", crop: .goalLead, cropPadding: 8, prepare: {
            $0.loadRunningGoalFixture(.typing)
        }),
        Shot(id: "goals/lead-stalled", prepare: { $0.loadRunningGoalFixture(.stalled) }),
        Shot(id: "goals/lead-lost", prepare: { $0.loadRunningGoalFixture(.lost) }),
        Shot(id: "goals/lead-paused", prepare: { $0.loadRunningGoalFixture(.paused) }),
        Shot(id: "goals/lead-done", prepare: { $0.loadRunningGoalFixture(.done) }),
        Shot(id: "goals/lead-terminal", crop: .goalLead, cropPadding: 8, prepare: {
            $0.loadRunningGoalFixture(.terminal)
        }),
        Shot(id: "goals/board-page", crop: .goalBoardPage, cropPadding: 8, prepare: {
            $0.loadRunningGoalFixture(.running, page: .board)
        }),
        // Adding a task on the Plan page: what it would do to the finish and the spend, before it is added.
        Shot(id: "goals/plan-add", crop: .goalPlanPage, cropPadding: 8, prepare: {
            $0.loadRunningGoalFixture(.running, page: .plan)
            $0.perform(CommandInvocation(name: "swarm.task.add"))
            $0.goals.planDraft?.fields.title = "Check redirects against the site map"
            $0.goals.planDraft?.fields.estimate = "90"
        }),
        Shot(id: "goals/plan-page", crop: .goalPlanPage, cropPadding: 8, prepare: {
            $0.loadRunningGoalFixture(.running, page: .plan)
        }),
        // The plan's items on the Plan page, one open in place: what it waits for, what it touches, its parts.
        Shot(id: "goals/plan-items", crop: .planItems, cropPadding: 12, prepare: {
            $0.loadRunningGoalFixture(.running, page: .plan)
            $0.perform(CommandInvocation(name: "item.expand", arguments: ["p4"]))
            $0.perform(CommandInvocation(name: "item.expand", arguments: ["p2"]))
        }),
        // A worker at a glance: from a Working-on row beside the rail, and folded out of a part's block on the Board.
        Shot(id: "goals/lead-worker", crop: .workerPopover, cropPadding: 16, prepare: {
            $0.loadRunningGoalFixture(.worker)
        }),
        Shot(id: "goals/lead-worker-page", prepare: { $0.loadRunningGoalFixture(.worker) }),
        Shot(id: "goals/board-worker", crop: .goalBoardPage, cropPadding: 8, prepare: {
            $0.loadRunningGoalFixture(.running, page: .board)
            $0.goals.wizard.pagePart = "\(SwarmFixtures.anchors)/validator-speed"
            $0.goals.wizard.pageFolded = true
        }),
        // The lead's updates as prose, and a which-goal ask from heed as one of its questions.
        Shot(id: "goals/lead-prose", crop: .goalLead, cropPadding: 8, prepare: {
            $0.loadRunningGoalFixture(.running)
            $0.perform(CommandInvocation(name: "lead.updates", arguments: ["prose"]))
        }),
        Shot(id: "goals/lead-attach", crop: .goalLead, cropPadding: 8, prepare: {
            $0.loadRunningGoalFixture(.attach)
        }),
        // New goal from the session under the cursor: its title and prompt filled in.
        Shot(id: "goals/new", crop: .goalForm, cropPadding: 24, prepare: { model in
            model.perform(CommandInvocation(name: "goal.new", target: .session("s5")))
            model.goals.form?.statement = "Every editor rule passes the 0.17 spec tests, and the suite runs on each PR."
        }),
        Shot(id: "goals/doc-unfinished", keys: "gG:goal.new<Space>Faster<Space>search<CR>", then: ["E"]),
        Shot(
            id: "goals/proposals",
            goal: "anchors-survive-page-moves",
            keys: "E",
            crop: .goalProposals,
            cropPadding: 8
        ),
        Shot(id: "goals/session-chip", keys: "", crop: .sidebar, cropPadding: 0),
        Shot(id: "goals/inspector", keys: "", crop: .inspectorGoal, cropPadding: 8),
        // Unassigned: what heed decided about new work lately, its ask, and a goal it suggests.
        Shot(id: "goals/unassigned", keys: "gGU", crop: .goalsUnassigned, cropPadding: 0),
        // The cursor on the suggested goal, its keys showing.
        Shot(id: "goals/suggestion", keys: "gGUj", crop: .goalsUnassigned, cropPadding: 0),
        // heed's ask in Needs you, answered with one key.
        Shot(id: "goals/attach-ask", keys: typed(":asks.focus z-order") + "<CR>", crop: .center),
        // The goal mirrored to GitHub: its tracker, meta issue, last sync and a colleague's change waiting.
        // The anchors goal, mirrored, without the swarm's board that would make its overview a page.
        Shot(
            id: "goals/mirror",
            size: CGSize(width: 1440, height: 1300),
            goal: "anchors-survive-page-moves",
            crop: .goalMirror,
            cropPadding: 8,
            prepare: { model in
                model.goals.boards = [:]
                model.goals.board = nil
            }
        ),
        // Item sources: a goal reviewing an invented repo's open PRs, one item per PR, each done once you reviewed it;
        // the board they make; and a goal heed read as a set of issues, its proposed source waiting for y.
        Shot(id: "goals/sources", goal: ItemSourceFixtures.reviewGoal, crop: .goalSources, cropPadding: 8, prepare: {
            $0.loadSourcesFixture()
        }),
        Shot(
            id: "goals/source-proposal",
            goal: ItemSourceFixtures.issuesGoal,
            crop: .goalSources,
            cropPadding: 8,
            prepare: {
                $0.loadSourcesFixture()
            }
        ),
        Shot(
            id: "goals/source-form",
            goal: ItemSourceFixtures.reviewGoal,
            crop: .sourceForm,
            cropPadding: 24,
            prepare: { model in
                model.loadSourcesFixture()
                model.perform(CommandInvocation(name: "view.goals"))
                model.perform(CommandInvocation(name: "row.prev"))
                model.perform(CommandInvocation(name: "goal.source.add"))
                model.goals.sourceForm?.query = "reviews acme/widgets"
            }
        ),
        // Personas (P): who the goal needs, gaps first; the first gap under the cursor, its evidence and its file.
        Shot(id: "goals/personas", goal: "anchors-survive-page-moves", keys: "P<Tab>"),
        Shot(
            id: "goals/persona-table",
            goal: "anchors-survive-page-moves",
            keys: "P<Tab>",
            crop: .goalPersonaList,
            cropPadding: 8
        ),
        Shot(
            id: "goals/persona-file",
            goal: "anchors-survive-page-moves",
            keys: "P<Tab>",
            crop: .goalPersonaFile,
            cropPadding: 8
        ),
        // Evaluations (X): the DX evaluator's two walks, its friction log, and the lens picker.
        Shot(
            id: "goals/evaluations",
            goal: "anchors-survive-page-moves",
            keys: "X<Tab>",
            crop: .goalEvaluations,
            cropPadding: 0
        ),
        Shot(id: "goals/walk", goal: "anchors-survive-page-moves", keys: "X", crop: .goalEvaluator, cropPadding: 8),
        Shot(
            id: "goals/friction",
            goal: "anchors-survive-page-moves",
            keys: "X<Tab>",
            crop: .goalFriction,
            cropPadding: 8
        ),
        Shot(id: "goals/lenses", goal: "anchors-survive-page-moves", keys: "X", crop: .goalLenses, cropPadding: 8),
        // Swarms (S): the diagrams goal's lead drafted v2 and asks two things; the anchors goal's plan is approved.
        Shot(id: "goals/swarm-new", crop: .swarmForm, cropPadding: 24, prepare: { model in
            model.openNewSwarmForm([])
            model.goals.swarmForm?.title = "Diagram export to SVG"
            model.goals.swarmForm?.statement = "Every diagram type exports to SVG that matches the canvas, with "
                + "fonts embedded."
            model.goals.swarmForm?.repos = ["globex/markgraph"]
            model.goals.swarmForm?.lead = GoalItem.Owner(agent: "claude", model: "opus", effort: "high")
            model.goals.swarmForm?.workers = [
                SwarmSettings.Worker(agent: "claude", count: 2),
                SwarmSettings.Worker(agent: "codex", model: "gpt-6-luna", effort: "medium"),
            ]
            model.goals.swarmForm?.limits = SwarmSettings.Limits(agents: 3, hours: 3, dollars: 30)
        }),
        // The same form running the swarm on @devbox: its repos there, its lead and workers in zmx.
        Shot(id: "goals/swarm-new-host", crop: .swarmForm, cropPadding: 24, prepare: { model in
            model.openNewSwarmForm([])
            model.perform(CommandInvocation(name: "swarm.host", arguments: ["devbox"]))
            model.goals.swarmForm?.title = "Anchors in the docs build"
            model.goals.swarmForm?.statement = "Every anchor survives a page move, checked on the big docs build."
            model.goals.swarmForm?.repos = ["acme/docs-toolkit"]
            model.goals.swarmForm?.lead = GoalItem.Owner(agent: "claude", model: "opus")
            model.goals.swarmForm?.workers = [SwarmSettings.Worker(agent: "claude", count: 3)]
            model.goals.swarmForm?.limits = SwarmSettings.Limits(agents: 3, hours: 3, dollars: 30)
        }),
        // What is wrong shows under its field: ⌘↩ pressed with no title and no repo, ⌘↩ greyed with the reason.
        Shot(id: "goals/swarm-new-errors", crop: .swarmForm, cropPadding: 24, prepare: { model in
            model.openNewSwarmForm([])
            model.goals.swarmForm?.title = ""
            model.goals.swarmForm?.statement = "Reports render in under a second on the big fixtures."
            model.goals.swarmForm?.repos = []
            model.goals.swarmForm?.limits = SwarmSettings.Limits(agents: 3, hours: 3, dollars: 30)
            model.submitSwarmForm()
        }),
        // Any repo, typed: one heed has not seen is checked on GitHub, and cloned where the swarm runs on ⌘↩.
        Shot(id: "goals/swarm-new-repo", crop: .swarmForm, cropPadding: 24, prepare: { model in
            model.openNewSwarmForm([])
            model.goals.swarmForm?.title = "Faster report rendering"
            model.goals.swarmForm?.statement = "Reports render in under a second on the big fixtures."
            model.goals.swarmForm?.repos = ["globex/markgraph"]
            model.goals.swarmForm?.limits = SwarmSettings.Limits(agents: 3, hours: 3, dollars: 30)
            model.setSwarmRepoEntry("globex/report-engine")
        }),
        Shot(
            id: "goals/swarm-plan",
            goal: "sequence-diagrams-read-cleanly",
            keys: "S",
            crop: .swarmPlan,
            cropPadding: 0
        ),
        Shot(
            id: "goals/swarm-questions",
            goal: "sequence-diagrams-read-cleanly",
            keys: "S",
            crop: .swarmQuestions,
            cropPadding: 8
        ),
        Shot(id: "goals/swarm-approved", goal: "anchors-survive-page-moves", keys: "S"),
        Shot(
            id: "goals/swarm-diff",
            goal: "anchors-survive-page-moves",
            keys: "S<Tab>j",
            crop: .swarmVersions,
            cropPadding: 8
        ),
        // The anchors swarm running: 1.2 merged and done, 1.1's PR green, two workers stacked on it, one asking.
        Shot(
            id: "goals/swarm-running",
            goal: "anchors-survive-page-moves",
            keys: "S",
            prepare: { $0.loadRunningSwarmFixture(.running) }
        ),
        // The same swarm at its 4 h limit: paused, the plan pane says so, and Needs you asks for more.
        Shot(id: "goals/swarm-limit-ask", keys: typed(":asks.focus limit") + "<CR>", crop: .center, prepare: {
            $0.loadRunningSwarmFixture(.pausedAtLimit)
        }),
        // Landing: every task has its PR; the merge order on the right, the two PRs stacked on #412 held after it.
        Shot(
            id: "goals/swarm-landing",
            goal: "anchors-survive-page-moves",
            keys: "S",
            prepare: { $0.loadRunningSwarmFixture(.landing) }
        ),
        // m: the outline itself in merge order.
        // The repo's merge queue takes the swarm's PRs in its order, the held ones held.
        Shot(
            id: "goals/swarm-merge-queue",
            keys: typed(":merge.queue docs-toolkit") + "<CR>",
            crop: .pilotDetail,
            prepare: { $0.loadRunningSwarmFixture(.landing) }
        ),
        // Done: every task merged, the stacked PRs moved to main first; the goal page says the goal stays open.
        Shot(
            id: "goals/swarm-done",
            goal: "anchors-survive-page-moves",
            keys: "S",
            prepare: { $0.loadRunningSwarmFixture(.done) }
        ),
        // Steering: the running anchors swarm's questions in Needs you (one with the controller's suggestion), its
        // steering log with the controller's answer you overruled, and one task's agent-to-agent log.
        Shot(
            id: "goals/swarm-needs-you",
            keys: typed(":asks.focus asks:") + "<CR>",
            prepare: { $0.loadSteeringFixture() }
        ),
        Shot(
            id: "goals/swarm-ask",
            keys: typed(":asks.focus cached timings") + "<CR>",
            crop: .swarmAsk,
            cropPadding: 8,
            prepare: {
                $0.loadSteeringFixture()
            }
        ),
        Shot(
            id: "goals/swarm-summary",
            crop: .swarmSummary,
            cropPadding: 0,
            prepare: {
                $0.loadRunningGoalFixture(.done)
                $0.goals.showSummary = true
            }
        ),
    ]

    /// `:log`, the call log, on the fake world's calls (`Fixtures.calls`).
    static let log: [Shot] = [
        Shot(id: "log/log", keys: ":log<CR>"),
        Shot(id: "log/failed", keys: ":log<CR>x"),
        Shot(id: "log/detail", keys: ":log<CR>x", crop: .logDetail),
        Shot(id: "log/llm", keys: ":log<CR>ttt"),
        // From a failure, `log.see`: Calls on that caller, the newest failed call under the cursor, a retry marked.
        Shot(id: "log/see-the-call", keys: ":log.see browse.search<CR>"),
        Shot(id: "log/retry", keys: ":log.see browse.search<CR>", crop: .logDetail),
        Shot(id: "log/callers", keys: ":log<CR>", crop: .logCallers, cropPadding: 0),
        Shot(id: "log/caller-filter", keys: ":log<CR>:log.callers git.status<CR>"),
    ]

    static let keyboard: [Shot] = [
        Shot(id: "keyboard/leader", keys: "g", crop: .leaderHints),
        Shot(id: "keyboard/view-tabs", crop: .viewTabs, cropPadding: 8),
        Shot(id: "keyboard/hints-sessions", keys: "f"),
        Shot(id: "keyboard/hints-typed", keys: "fg"),
        Shot(id: "keyboard/hints-list", size: short, keys: ":prs<CR>f", crop: .list),
        Shot(id: "keyboard/command-line", keys: ":vie", crop: .commandLine),
        Shot(id: "keyboard/help", keys: "?", crop: .help, cropPadding: 0),
        Shot(id: "keyboard/help-search", keys: "?/split", crop: .help, cropPadding: 0),
        Shot(id: "keyboard/visual", size: short, keys: "vjj", worktrees: .all, crop: .worktreeTable),
    ]

    /// A config.toml with a few settings changed across the pages, one of them a value heed refuses (quiet hours
    /// that are not a time range), for the shots of the modified marks and the tree's counts.
    static let modifiedConfig = """
    [notifications]
    grace_seconds = 45
    blocked = false
    [attention]
    quiet = "22-7"
    [agents.claude]
    model = "opus"
    effort = "high"
    plan = "--plan"
    [agents.codex]
    llm = false
    [llm]
    timeout_seconds = 60
    [pilot]
    green = "auto"
    max_rounds = 5
    """

    /// Settings › Personas: the library with Docs-site maintainer under the cursor, Add a persona with acme's repos
    /// read,
    /// and Docs-site maintainer being defined with an agent, tried on a PR.
    static let personaShots: [Shot] = [
        // Settings › General at a large window (groups in two columns) and a narrow one (one column).
        Shot(id: "settings/general", subject: .settings(.general), size: CGSize(width: 1440, height: 900)),
        Shot(id: "settings/general-narrow", subject: .settings(.general), size: CGSize(width: 720, height: 900)),
        Shot(
            id: "settings/personas", subject: .settings(.personas), size: CGSize(width: 1440, height: 900),
            prepare: { model in
                model.loadPersonaLibraryFixture()
                model.personaUI.setCursor(11, count: 13)
            }
        ),
        Shot(
            id: "settings/personas-sessions", subject: .settings(.personas), size: CGSize(width: 1440, height: 900),
            prepare: { model in
                model.loadSessionPanelFixture(.quiet)
                model.personaUI.inSessions = true
            }
        ),
        Shot(
            id: "settings/personas-add", subject: .settings(.personas), size: CGSize(width: 1440, height: 900),
            crop: .settingsSection, cropPadding: 0, item: "add",
            prepare: { model in
                model.loadPersonaLibraryFixture()
                model.personaUI.adding = Shots.addingPersonas()
            }
        ),
        Shot(
            id: "settings/personas-define", subject: .settings(.personas), size: CGSize(width: 1440, height: 900),
            crop: .settingsSection, cropPadding: 0, item: "define",
            prepare: { model in
                model.loadPersonaLibraryFixture()
                model.personaUI.adding = Shots.addingPersonas()
                model.personaUI.defining = [PersonaLibraryFixtures.definition] + Shots.addingPersonas()
                    .pickedProposals.dropFirst().map { proposal in
                        PersonaDefinition(start: proposal.persona, agent: "claude", via: "claude via ACP", repo: nil)
                    }
            }
        ),
    ]

    /// Add a persona with acme's three repos read and five people proposed, the strongest three picked.
    @MainActor static func addingPersonas() -> PersonaLibraryBrowser.Adding {
        let now = Clock.now
        var adding = PersonaLibraryBrowser.Adding(
            repos: PersonaLibraryFixtures.repos + ["globex/markgraph"], looking: Set(PersonaLibraryFixtures.repos)
        )
        adding.done = Set(PersonaDigest.Step.allCases)
        adding.digest = PersonaLibraryFixtures.digest(now: now)
        adding.proposals = PersonaProposals.parse(
            PersonaLibraryFixtures.proposals, repos: PersonaLibraryFixtures.repos,
            library: PersonaLibrary(files: [:]).personas, now: now
        )
        adding.picked = Set(adding.proposals.filter { $0.strength >= 70 }.map(\.id))
        adding.cost = PersonaCalls.Cost(model: "haiku", dollars: 0.004, seconds: 9)
        return adding
    }

    static let configuration: [Shot] = [
        Shot(id: "configuration/problem", keys: "", crop: .statusBar, cropPadding: 0, prepare: { model in
            model.applyConfig(source: "[cleanup]\nidle_days = 0\n")
        }),
        // The calm Settings window, board by board: General with changed rows, the ring on a row, search with its
        // paths,
        // Autopilot's levels and coverage, and Keys.
        Shot(
            id: "settings/general", subject: .settings(.general), size: CGSize(width: 1440, height: 900),
            prepare: { $0.applyConfig(source: "[sessions]\ncontinue_prompt = \"Continue where you left off.\"\n") }
        ),
        Shot(
            id: "settings/focus", subject: .settings(.general), size: CGSize(width: 1440, height: 900),
            prepare: { $0.settingsShotFocus = "row:sessions.resume_on_launch@global" }
        ),
        Shot(
            id: "settings/search", subject: .settings(.general), size: CGSize(width: 1440, height: 900),
            prepare: { model in
                model.settingsQuery = "resume"
                model.settingsTyping = true
            }
        ),
        Shot(
            id: "settings/autopilot", subject: .settings(.pilot), size: CGSize(width: 1440, height: 1100),
            prepare: { model in
                model.applyConfig(source: """
                [pilot]
                green = "ask"
                merge = "auto"
                [repos."acme/docs-website"]
                green = "off"
                [repos."acme/docs-toolkit"]
                green = "auto"
                """)
            }
        ),
        Shot(
            id: "settings/keys", subject: .settings(.keys), size: CGSize(width: 1440, height: 1100),
            prepare: { $0.applyConfig(source: "[keys.normal]\n\"zq\" = \"mode.hint\"\n") }
        ),
        // Settings › General, as heed ships.
        Shot(id: "configuration/settings", subject: .settings(), size: CGSize(width: 1080, height: 720)),
        // The tree: groups folded keep their counts, a refused value marks its page and group, the page shown lists
        // its sections.
        Shot(
            id: "configuration/settings-tree", subject: .settings(.notifications), size: CGSize(
                width: 1080,
                height: 760
            ),
            crop: .settingsTabs, cropPadding: 0,
            prepare: { model in
                model.settingsFolded = [.group(.agents), .group(.github), .group(.machine)]
                model.applyConfig(source: Shots.modifiedConfig)
            }
        ),
        // Configure…, step 1: Autopilot picked, what it sets and keeps.
        Shot(
            id: "configuration/configure-profile", subject: .settings(.notifications),
            size: CGSize(width: 1080, height: 760),
            prepare: { $0.configure = ConfigureDraft(profile: .autopilot) }
        ),
        // Step 2 after Focus: the gaps left, ranked; persistent panes needs zmx installed, model calls Set up & test,
        // one kept at its default and one set.
        Shot(
            id: "configuration/configure-gaps", subject: .settings(.notifications),
            size: CGSize(width: 1080, height: 980), crop: .dialog, cropPadding: 12,
            prepare: { model in
                model.zmxHealth = ZmxHealth(path: nil)
                var draft = ConfigureDraft(step: .gaps, profile: .focus)
                draft.keepDefault("notifications.enabled")
                draft.set("pilot.green", .text("auto"))
                model.configure = draft
            }
        ),
        // Step 3: the keys Apply writes, and what is decided without a write.
        Shot(
            id: "configuration/configure-review", subject: .settings(.notifications),
            size: CGSize(width: 1080, height: 820), crop: .dialog, cropPadding: 12,
            prepare: { model in
                var draft = ConfigureDraft(step: .review, profile: .focus)
                draft.keepDefault("notifications.enabled")
                draft.set("pilot.green", .text("auto"))
                model.configure = draft
            }
        ),
        // Show advanced off: Model calls' limits are advanced, so its card says what it hides; one changed shows.
        Shot(
            id: "configuration/settings-advanced", subject: .settings(.modelCalls), size: CGSize(
                width: 1080,
                height: 1000
            ),
            crop: .settingsSection, cropPadding: 8, item: "Limits",
            prepare: { $0.applyConfig(source: Shots.modifiedConfig) }
        ),
        // Only modified: the tree keeps the pages with changes, Notifications only its changed rows, one refused.
        Shot(
            id: "configuration/settings-modified", subject: .settings(.notifications),
            size: CGSize(width: 1080, height: 620), crop: .settingsTabs, cropPadding: 0,
            prepare: { model in
                model.applyConfig(source: Shots.modifiedConfig)
                model.settingsFilter.onlyModified = true
            }
        ),
        // Search: every page at once, the tree keeping the pages with matches, each match its own row (claude's
        // model, changed, with its mark), advanced ones tagged, a key match saying its key.
        Shot(
            id: "configuration/settings-search", subject: .settings(.notifications),
            size: CGSize(width: 1080, height: 620), crop: .settingsTabs, cropPadding: 0,
            prepare: { model in
                model.applyConfig(source: Shots.modifiedConfig)
                model.settingsQuery = "model"
            }
        ),
        // Notifications with three settings changed, one of them refused.
        Shot(
            id: "configuration/modified", subject: .settings(.notifications), size: CGSize(width: 1080, height: 860),
            crop: .settingsSection, cropPadding: 8, item: "Sessions",
            prepare: { $0.applyConfig(source: Shots.modifiedConfig) }
        ),
        // Agents: each with what it is and how many settings it changes; claude's Sessions tab.
        Shot(
            id: "configuration/agents", subject: .settings(.agents), size: CGSize(width: 1180, height: 1120),
            crop: .settingsSection, cropPadding: 8, item: "list",
            prepare: { $0.applyConfig(source: Shots.modifiedConfig) }
        ),
        // History with advanced settings shown, tall enough for the call log's retention at its foot.
        Shot(
            id: "configuration/settings-history", subject: .settings(.history), size: CGSize(width: 1080, height: 1750),
            prepare: { $0.settingsFilter.showAdvanced = true }
        ),
        // Orgs & repos at the Settings window's default width, a shot per tab, and at its minimum width on the longest
        // tab: tall enough for the whole page (the window scrolls it), and nothing may be clipped at the side.
        Shot(
            id: "configuration/orgs-repos", subject: .settings(.orgsAndRepos), size: CGSize(width: 1180, height: 1000),
            crop: .settingsSection, cropPadding: 8, item: "list",
            prepare: { $0.settingsScope = .repo(Repo(org: "acme", name: "docs-toolkit")) }
        ),
    ] + OverrideTab.allCases.dropFirst().map { tab in
        Shot(
            id: "configuration/orgs-repos-\(tab.rawValue)", subject: .settings(.orgsAndRepos),
            size: CGSize(width: 1180, height: 1100), crop: .settingsSection, cropPadding: 8,
            item: [
                OverrideTab.green: "Get it green",
                .merged: "Get it merged",
                .reviews: "Reviewers",
                .instructions: "Extra instructions",
            ][tab],
            prepare: { model in
                model.settingsScope = .repo(Repo(org: "acme", name: "docs-toolkit"))
                model.orgRepoTab = tab
            }
        )
    } + [
        // Only modified on Orgs & repos: the list keeps the orgs and repos that override something, the tabs those
        // holding an override, each tab its overridden rows.
        Shot(
            id: "configuration/orgs-repos-only-modified", subject: .settings(.orgsAndRepos),
            size: CGSize(width: 1180, height: 900), crop: .settingsSection, cropPadding: 8, item: "list",
            prepare: { model in
                model.settingsScope = .repo(Repo(org: "acme", name: "docs-toolkit"))
                model.orgRepoTab = .merged
                model.settingsFilter.onlyModified = true
            }
        ),
        Shot(
            id: "configuration/orgs-repos-min", subject: .settings(.orgsAndRepos), size: CGSize(
                width: 820,
                height: 1300
            ),
            prepare: { model in
                model.settingsScope = .repo(Fixtures.longNamedRepo)
                model.orgRepoTab = .merged
                // Every row, advanced ones too: the longest the tab gets.
                model.settingsFilter.showAdvanced = true
            }
        ),
        Shot(
            id: "configuration/settings-hosts", subject: .settings(.hosts), size: CGSize(width: 1080, height: 900),
            crop: .settingsSection, cropPadding: 8, item: "@devbox"
        ),
        // Settings › Model calls as a first launch finds it: nothing chosen, the one-click setup on top.
        Shot(
            id: "configuration/inference-not-configured", subject: .settings(.modelCalls),
            size: CGSize(width: 1180, height: 1080)
        ),
        // The same once set up: claude for model calls, the on-device model for decisions, both tested.
        Shot(
            id: "configuration/inference-configured", subject: .settings(.modelCalls),
            size: CGSize(width: 1180, height: 1080),
            prepare: { model in
                model.applyConfig(source: "[llm]\nagent = \"claude\"\n[decisions]\ndecider = \"local\"\n")
                model.llmTests["claude"] = .passed(AgentTestAnswer(
                    text: "Hello there!", model: "claude-haiku", seconds: 2.4, cost: 0.00031
                ))
                model.decisionTest = .passed(DecisionTestAnswer(text: "done (confidence 90%)", seconds: 0.6))
            }
        ),
        // The title bar's reminder while model calls and decisions are not set up.
        Shot(
            id: "configuration/inference-reminder", crop: .titleBar,
            prepare: { $0.inferenceReminderInShots = true }
        ),
        // After an update: what is new since the version last opened, the new settings with their rows.
        Shot(
            id: "configuration/whats-new", subject: .nudge,
            prepare: { $0.nudge = .whatsNew(WhatsNew.items(since: "0.36.0", upTo: "0.37.0")) }
        ),
        // The settings worth a look: the high-impact ones still at their default, each with its row.
        Shot(
            id: "configuration/nudge-gaps", subject: .nudge,
            prepare: { $0.nudge = .gaps($0.highImpactGaps) }
        ),
        // Between nudges, the title bar's pill.
        Shot(id: "configuration/nudge-pill", crop: .titleBar, prepare: { $0.nudgePillInShots = true }),
        // Hunch in each of its states: chosen with no model, downloading, ready with a trained head, learning.
        Shot(
            id: "configuration/hunch-no-model", subject: .settings(.decisions), size: CGSize(width: 1180, height: 2000),
            prepare: { HunchShots.prepare($0, .noModel) }
        ),
        Shot(
            id: "configuration/hunch-downloading", subject: .settings(.decisions),
            size: CGSize(width: 1180, height: 2000), prepare: { HunchShots.prepare($0, .downloading) }
        ),
        Shot(
            id: "configuration/hunch-ready", subject: .settings(.decisions), size: CGSize(width: 1180, height: 2000),
            prepare: { HunchShots.prepare($0, .ready) }
        ),
        Shot(
            id: "configuration/hunch-learning", subject: .settings(.decisions), size: CGSize(width: 1180, height: 2000),
            prepare: { HunchShots.prepare($0, .learning) }
        ),
        // The title bar's reminder while Hunch is chosen and its model is downloading.
        Shot(
            id: "configuration/hunch-reminder", crop: .titleBar,
            prepare: { model in
                HunchShots.prepare(model, .downloading)
                model.inferenceReminderInShots = true
            }
        ),
    ]

    static let outside: [Shot] = [
        Shot(id: "outside/menu-bar", subject: .menuBar, size: CGSize(width: 520, height: 34)),
        Shot(
            id: "outside/menu",
            subject: .menu,
            size: CGSize(width: 620, height: 380),
            crop: .menuBarMenu,
            cropPadding: 20
        ),
        Shot(id: "outside/dock", subject: .dock, size: CGSize(width: 420, height: 130), crop: .picker, cropPadding: 30),
    ]
}

/// `HEED_SHOTS_SIZE=1440x1800` makes the plan shot tall enough for a long plan (a shot cannot scroll).
private var planShotSize: CGSize {
    let parts = (ProcessInfo.processInfo.environment["HEED_SHOTS_SIZE"] ?? "").split(separator: "x")
        .compactMap { Double($0) }
    return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : CGSize(width: 1440, height: 900)
}
