import HeedCore
import SwiftUI

/// Every screenshot in the docs, generated from the fake world by `mise run shots`. A shot's id is its path under
/// docs/images/shots; pages reference them as `../images/shots/<id>.png`.
@MainActor
enum Shots {
    static let all: [Shot] = landing + home + gettingStarted + concepts + sessions + chats + startWork + agents +
        pilot +
        hosts +
        github + browse +
        worktrees
        + diff + history + goals + log + keyboard + outside + configuration + personaShots + settingsCrops +
        modelCards +
        elements

    /// Types a sentence (spaces become <Space>).
    static func typed(_ text: String) -> String {
        text.replacingOccurrences(of: " ", with: "<Space>")
    }

    /// The PR the summary card's shots show.
    static let summaryShotID = "acme/docs-toolkit#2845"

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
        Shot(id: "getting-started/first-session-5-feedback", keys: "go", highlight: [.pipeline]),
        Shot(id: "getting-started/first-session-6-history", keys: "ghH", crop: .historyList, cropPadding: 0),
    ]

    static let concepts: [Shot] = [
        Shot(id: "concepts/session", highlight: [.tabStrip, .panes, .inspector]),
        Shot(id: "concepts/session-inspector", crop: .inspector, cropPadding: 0),
        Shot(id: "concepts/session-panes", crop: .panes, cropPadding: 0),
        Shot(id: "concepts/states", size: CGSize(width: 1440, height: 640), crop: .sidebar),
        Shot(id: "concepts/worktrees", keys: "gr", crop: .worktreeTable),
        Shot(id: "concepts/mode-normal", crop: .statusBar, cropPadding: 0),
        Shot(id: "concepts/mode-insert", keys: "i", crop: .statusBar, cropPadding: 0),
        Shot(id: "concepts/mode-visual", keys: "gsv", crop: .statusBar, cropPadding: 0),
        Shot(id: "concepts/mode-command", keys: ":", crop: .statusBar, cropPadding: 0),
        Shot(id: "concepts/mode-hint", keys: "f", crop: .statusBar, cropPadding: 0),
    ]

    /// The landing page (docs/heed-landing.html), which draws its own window frames: no chrome here.
    static let landing: [Shot] = [
        Shot(id: "landing/main", chrome: false),
        Shot(id: "landing/states", chrome: false, keys: "2j"),
        Shot(id: "landing/start-work", chrome: false, keys: "o" + typed("Fix broken anchors in the redirect pages")),
        Shot(
            id: "landing/agents", subject: .settings(.agents), size: CGSize(width: 1180, height: 720),
            prepare: { $0.applyConfig(source: "[agents.claude]\nmodel = \"opus\"\neffort = \"high\"\n") }
        ),
        Shot(id: "landing/keys", chrome: false, keys: "?"),
        Shot(id: "landing/prs", chrome: false, keys: ":prs<CR>"),
        Shot(id: "landing/green", chrome: false, keys: "gwN"),
        Shot(id: "landing/merged", chrome: false, keys: "gwN/anchors<CR>"),
        Shot(id: "landing/worktrees", chrome: false, keys: "gr4jvj"),
        Shot(id: "landing/resume", chrome: false, prepare: { $0.showResumeForFixture() }),
        Shot(id: "landing/hosts", chrome: false, keys: "G"),
        Shot(id: "landing/diff", chrome: false, keys: "gd"),
        // Attention on a pull request that asks for your review: its summary, the thread in three lines, the rule.
        Shot(id: "landing/attention", chrome: false, keys: "gm3j"),
        // The asking scratch chat, tall enough for the whole sidebar and its Chats group.
        Shot(
            id: "landing/chats", chrome: false, size: CGSize(width: 1440, height: 1240), keys: "4G",
            prepare: withChats
        ),
        Shot(id: "landing/history", chrome: false, keys: "ghL"),
        // A goal's overview: its numbers, its items by stage, what is on it, its reviewers and where it waits on you.
        Shot(id: "landing/goals", chrome: false, keys: "gGj"),
        // A swarm's map: the goal and its lead, phases as columns, tasks by state, one of them stuck.
        Shot(id: "landing/swarms", chrome: false, keys: "gGjVlj", prepare: { $0.loadWatchFixture() }),
        // The new landing page (docs/heed-landing-new.html): one real screenshot per act, each the fallback of a future
        // clip.
        // Autopilot's Done tab: what heed took off your hands.
        Shot(id: "landing/autopilot-done", chrome: false, keys: "gwD"),
        // The goal wizard's Panel step and the Split board, lead on top.
        // Memory: the mindmap, a standup, the insights dashboard and OpenTelemetry.
        // Feature tiles: each shot is the element its tile names, not the window around it.
        Shot(id: "landing/t-sizing", chrome: false, crop: .dialog, cropPadding: 10, prepare: { model in
            model.openStartWork(prompt: bigPrompt)
            model.clickStartWork { form in
                form.sizeCheck = true
                let key = TaskSizer.key(bigPrompt)
                _ = form.sized(TaskSizing(
                    prompt: key, kind: .goal, goal: 0.8,
                    facts: TaskSizeFacts(parts: 4, repos: 2, atOnce: 3, hours: 10, title: "Anchors survive page moves"),
                    model: "claude-haiku-4-5", seconds: 1.8, cost: 0.0012
                ), for: key)
            }
        }),
        Shot(
            id: "landing/t-states",
            chrome: false,
            size: CGSize(width: 1440, height: 640),
            keys: "2j",
            crop: .sidebar,
            cropPadding: 0
        ),
        Shot(
            id: "landing/t-hosts",
            chrome: false,
            crop: .dialog,
            prepare: { $0.perform(CommandInvocation(name: "host.open")) }
        ),
        Shot(id: "landing/t-tabs", chrome: false, crop: .tabStrip, cropPadding: 6),
        Shot(id: "landing/t-resume", chrome: false, crop: .dialog, prepare: { $0.showResumeForFixture() }),
        Shot(id: "landing/t-diff", chrome: false, keys: "gd", crop: .diffBody, cropPadding: 0),
        Shot(
            id: "landing/t-chats",
            chrome: false,
            size: CGSize(width: 1440, height: 1240),
            crop: .sidebar,
            cropPadding: 0,
            prepare: withChats
        ),
        Shot(id: "landing/t-attention", chrome: false, keys: "gm3j", crop: .attentionDetail, cropPadding: 0),
        Shot(id: "landing/t-rail", chrome: false, crop: .inspector, cropPadding: 0),
        Shot(id: "landing/t-green", chrome: false, keys: "gwN/moved<CR>", crop: .pilotDetail, cropPadding: 0),
        Shot(id: "landing/t-merged", chrome: false, keys: "gwN/anchors<CR>", crop: .pilotDetail, cropPadding: 0),
        Shot(id: "landing/t-helper", chrome: false, crop: .helperLine, prepare: { $0.loadHelperFixture() }),
        Shot(id: "landing/t-done", chrome: false, keys: "gwD", crop: .autopilotDone, cropPadding: 0),
        Shot(
            id: "landing/t-panel",
            chrome: false,
            crop: .wizardPanel,
            cropPadding: 0,
            prepare: { $0.loadWizardFixture(.panel) }
        ),
        Shot(
            id: "landing/t-split",
            chrome: false,
            crop: .splitBoard,
            cropPadding: 0,
            prepare: { $0.loadSplitFixture(.complex, part: "migrate") }
        ),
        Shot(
            id: "landing/t-offer",
            chrome: false,
            crop: .panelLine,
            cropPadding: 10,
            prepare: { $0.loadSessionPanelFixture(.offer) }
        ),
        Shot(
            id: "landing/t-verdict",
            chrome: false,
            keys: "gL",
            crop: .panelPopover,
            cropPadding: 10,
            prepare: { $0.loadSessionPanelFixture(.verdict) }
        ),
        Shot(id: "landing/t-mindmap", chrome: false, keys: "ghM", crop: .mindmapColumns, cropPadding: 0),
        Shot(id: "landing/t-standup", chrome: false, keys: "ghU", crop: .standupDetail, cropPadding: 0),
        Shot(id: "landing/t-insights", chrome: false, keys: "ghj", crop: .dashboardShipped, cropPadding: 0),
        Shot(id: "landing/t-costs", chrome: false, keys: "gh", crop: .dashboardTiles, cropPadding: 0),
        Shot(id: "landing/t-history", chrome: false, keys: "ghL", crop: .ledgerList, cropPadding: 0),
        Shot(
            id: "landing/t-otel-panels",
            chrome: false,
            size: CGSize(width: 1600, height: 1000),
            keys: "ghT",
            crop: .telemetryPanels,
            cropPadding: 0
        ),
        Shot(
            id: "landing/t-otel",
            chrome: false,
            size: CGSize(width: 1600, height: 1000),
            keys: "ghT",
            crop: .telemetryTiles,
            cropPadding: 0
        ),
        Shot(id: "landing/t-keys", chrome: false, keys: "?", crop: .help, cropPadding: 0),
        Shot(
            id: "landing/t-tutor",
            chrome: false,
            crop: .tutorCard,
            cropPadding: 10,
            prepare: { $0.beginTutor(lesson: "tour", step: 3) }
        ),
        Shot(id: "landing/t-repos", chrome: false, keys: "gra", crop: .addRepo, cropPadding: 0),
        Shot(id: "landing/t-worktrees", chrome: false, keys: "gr", crop: .cleanupBar, cropPadding: 6),
    ]

    /// The docs' home page.
    static let home: [Shot] = [
        Shot(id: "home/sessions"),
    ]

    static let sessions: [Shot] = [
        Shot(id: "sessions/anatomy", highlight: [.sidebar, .center, .inspector]),
        Shot(id: "sessions/anatomy-title-bar", crop: .titleBar, cropPadding: 0),
        Shot(id: "sessions/anatomy-status-bar", crop: .statusBar, cropPadding: 0),
        Shot(id: "sessions/anatomy-inspector", crop: .inspector, cropPadding: 0),
        Shot(id: "sessions/anatomy-center", crop: .center, cropPadding: 0),
        Shot(id: "sessions/anatomy-sidebar", crop: .sidebar, cropPadding: 0),
        Shot(id: "sessions/sidebar", size: CGSize(width: 1440, height: 640), crop: .sidebar),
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
        Shot(
            id: "sessions/one-line", size: CGSize(width: 1440, height: 640),
            keys: typed(":sessions.sort idle") + "<CR>" + typed(":sessions.rows one") + "<CR>", crop: .sidebar
        ),
        Shot(id: "sessions/moving", size: CGSize(width: 1440, height: 640), keys: "2j", crop: .sidebar),
        Shot(id: "sessions/attention", size: CGSize(width: 1440, height: 640), keys: "ga", crop: .sidebar),
        Shot(id: "sessions/insert-before", crop: .panes),
        Shot(id: "sessions/insert-after", keys: "i", crop: .panes),
        Shot(id: "sessions/split", keys: "<C-w>v", highlight: [.panes]),
        Shot(id: "sessions/tab-strip", crop: .tabStrip, cropPadding: 6),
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
        // A session growing into a goal: three PRs, a second repo and work it found, so a line at its foot offers
        // Make it a goal; gP shows what the goal would be.
        // Launched with "Start empty", or the agent exited and the shell lives on: the banner over the panes offers to
        // pick its conversation up again, and the row says so.
        Shot(id: "sessions/resume-later", prepare: resumeLater),
        Shot(id: "sessions/resume-banner", crop: .resumeBanner, cropPadding: 0, prepare: resumeLater),
        // A pane an older heed started reports without a token: heed takes none of it, files the session under Working
        // instead of by its stale state, and the row and the strip over its panes say gk restarts it.
        Shot(id: "sessions/unheard", prepare: unheardPane),
        Shot(id: "sessions/unheard-banner", crop: .unheardBanner, cropPadding: 0, prepare: unheardPane),
        Shot(id: "sessions/growing", crop: .growthLine, cropPadding: 0, prepare: growingSession),
        Shot(id: "sessions/make-it-a-goal", keys: "gP", crop: .promotion, cropPadding: 0, prepare: growingSession),
        // ↩ on it asks the agent for a handoff first and waits, with the agent's live state; s starts without it.
        Shot(id: "sessions/make-it-a-goal-waiting", crop: .promotion, cropPadding: 0, prepare: handoffWaiting),
        // Personas in sessions: quiet (a faint stack on the row), an offer after a lot got built, the verdict and its
        // popover (gL), and a PR held for the panel with a concern.
        Shot(id: "sessions/personas-quiet", size: CGSize(width: 1440, height: 640), crop: .sidebar, prepare: {
            $0.loadSessionPanelFixture(.quiet)
        }),
        Shot(
            id: "sessions/personas-offer",
            crop: .panelLine,
            cropPadding: 0,
            prepare: { $0.loadSessionPanelFixture(.offer) }
        ),
        Shot(id: "sessions/personas-scene", prepare: { $0.loadSessionPanelFixture(.offer) }),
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
        // run_in = "background", the older way: only the page that documents it shows it.
        Shot(id: "sessions/run-tab", keys: "4j", crop: .center, prepare: { $0.loadBackgroundRunFixture() }),
        Shot(id: "sessions/run-reader", crop: .dialog, prepare: { $0.runReader = $0.runs.first { !$0.isRunning } }),
        Shot(id: "sessions/tab-strip-insert", keys: "i", crop: .tabStrip, cropPadding: 6),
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
        Shot(id: "sessions/away", keys: "gZ", crop: .dialog),
        Shot(id: "sessions/filter-typing", keys: "/docs", crop: .statusBar, cropPadding: 0),
        Shot(id: "sessions/filter-kept", size: CGSize(width: 1440, height: 640), keys: "/docs<CR>", crop: .sidebar),
    ]

    static let prompt = typed("Fix broken anchors in the redirect pages")

    /// A CI log, as pasted into Start work.
    static let ciLog = (1 ... 214).map { line in
        "2026-10-13T09:\(String(format: "%02d", line % 60)):00Z \(line % 9 == 0 ? "ERROR" : "INFO") step \(line)"
    }.joined(separator: "\n")

    /// The fake world's chats, added to `main`: in the sidebar's Chats group (one asking, in Needs you) and History.
    static let bigPrompt = "Make anchors survive page moves everywhere: redirects resolve to the right heading, the "
        + "build fails on a broken anchor, the docs site keeps old links working, and the sample site proves it."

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
        // A longer prompt sized as bigger than one session: the hint under the prompt.
        Shot(id: "start-work/size-card", crop: .dialog, prepare: { model in
            model.openStartWork(prompt: bigPrompt)
            model.clickStartWork { form in
                form.sizeCheck = true
                let key = TaskSizer.key(bigPrompt)
                _ = form.sized(TaskSizing(
                    prompt: key, kind: .goal, goal: 0.8,
                    facts: TaskSizeFacts(parts: 4, repos: 2, atOnce: 3, hours: 10, title: "Anchors survive page moves"),
                    model: "claude-haiku-4-5", seconds: 1.8, cost: 0.0012
                ), for: key)
            }
        }),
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
        Shot(id: "start-work/panel", subject: .panel, size: CGSize(width: 1100, height: 820), keys: "o" + prompt),
        // Round 2: the acts' own media. The Start work panel, the Split board in its window, and Autopilot's tabs.
        Shot(id: "landing/a-start", subject: .panel, size: CGSize(width: 1100, height: 820), keys: "o" + prompt),
        Shot(id: "landing/a-split", chrome: false, prepare: { $0.loadSplitFixture(.complex, part: "migrate") }),
        Shot(id: "landing/a-can", chrome: false, keys: "gw", crop: .autopilotCards, cropPadding: 0),
        Shot(id: "landing/a-where", chrome: false, keys: "gwW", crop: .autopilotMatrix, cropPadding: 0),
        Shot(
            id: "landing/a-now",
            chrome: false,
            keys: "gwNl",
            crop: .helperTiles,
            cropPadding: 0,
            prepare: { $0.loadHelperFixture() }
        ),
        Shot(id: "landing/m-brief", chrome: false, keys: "ghM", crop: .mindmapDetail, cropPadding: 0),
        Shot(id: "landing/t-wt", chrome: false, keys: "gr", crop: .worktreeTable, cropPadding: 0),
        Shot(id: "landing/t-zmx", chrome: false, crop: .dialog, prepare: { $0.showFirstRun(report: firstRunReport) }),
        Shot(id: "landing/t-anywhere", subject: .panel, size: CGSize(width: 1100, height: 820), keys: "o" + prompt),
        Shot(
            id: "landing/t-guesses",
            subject: .panel,
            size: CGSize(width: 1100, height: 700),
            keys: "o" + prompt + "<Esc>jj"
        ),
        Shot(id: "start-work/from-github-picked", keys: "gi<Space>j<Space>", highlight: [.list]),
        Shot(id: "start-work/from-github-dialog", keys: "gi<Space>j<Space>s", crop: .dialog),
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
            Shot(
                id: "landing/t-approvals",
                chrome: false,
                keys: "gyy",
                crop: .dialog,
                prepare: asks,
                fixture: "approvals"
            ),
            Shot(id: "agents/approvals-next", keys: "gyy", crop: .dialog, prepare: asks, fixture: "approvals"),
            Shot(id: "agents/approvals-pill", crop: .titleBar, cropPadding: 0, prepare: asks, fixture: "approvals"),
            Shot(id: "agents/approvals-strip", crop: .panes, prepare: { model in
                asks(model)
                model.select(sessionID: "s3")
            }, fixture: "approvals"),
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
        Shot(id: "hosts/repos", keys: "gr"),
        // @ narrows a view to one host.
        Shot(id: "hosts/filter", keys: "gr@dev<CR>", crop: .worktreeTable),
        // A session on @devbox: the pane strip, the sidebar rail and chip, the status bar's host segment.
        Shot(id: "hosts/session", keys: "G"),
    ]

    static let pilot: [Shot] = [
        // Autopilot: what heed can do (Can do, where gw opens), where it is on, what it does now, what it did.
        Shot(id: "autopilot/can-do", keys: "gw"),
        Shot(id: "autopilot/can-do-cleanup", keys: "gwjl", crop: .autopilotDetail),
        Shot(id: "autopilot/tabs", keys: "gw", crop: .autopilotBar),
        Shot(id: "autopilot/where", keys: "gwW", crop: .autopilotMatrix, cropPadding: 0),
        Shot(id: "autopilot/where-merge", keys: "gwWjjl", crop: .autopilotFooter),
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
        Shot(id: "watch/stalled", keys: "gwN", crop: .list),
        Shot(id: "watch/visual", keys: "gwNjjvj", crop: .list),
        Shot(id: "watch/paused", keys: "gwNjjvjzp", crop: .list),
        Shot(id: "watch/detail", keys: "gwN", crop: .pilotDetail),
        // The green PR's checklist, and the conflicting one's.
        Shot(id: "watch/green", keys: "gwN/moved<CR>", crop: .pilotDetail),
        Shot(id: "watch/conflict", keys: "gwN/spec<CR>", crop: .pilotDetail),
        // Get it merged: a repo's merge queue with its runs, and the queues over the activity on Now's right.
        Shot(id: "watch/merge-queue", keys: "gwN/moved<CR>gM", crop: .pilotDetail),
        Shot(id: "watch/queues", keys: "gwN", crop: .pilotActivity),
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
        Shot(id: "watch/ready", keys: "gwN/backpressure<CR>", crop: .pilotDetail),
        Shot(id: "watch/merge-now", keys: "gwN/backpressure<CR>zM", crop: .confirm),
        Shot(id: "watch/misconfigured", keys: "gwN/arrowheads<CR>", crop: .pilotDetail),
    ]

    static let github: [Shot] = [
        Shot(id: "github/offline", keys: "gm", highlight: [.syncBanner], prepare: { model in
            var state = model.github
            state.status = .offline("gh: could not resolve host api.github.com")
            model.commit(.githubSynced(state))
        }),
        Shot(id: "github/attention", keys: "gm", highlight: [.attentionTabs]),
        // The split: For you in its sections on the left, the PR under the cursor on the right, the comment read
        // before folded and the new ones marked.
        Shot(id: "github/attention-split", size: CGSize(width: 1440, height: 1000), keys: "gm3j"),
        Shot(
            id: "github/attention-detail", size: CGSize(width: 1440, height: 1240), keys: "gm/2845<CR>",
            crop: .attentionDetail
        ),
        Shot(id: "github/attention-muted", keys: "gm" + String(repeating: "t", count: 6)),
        // heed's next step: each row's line, and the reader's one proposal (D does it, Y always in the repo, . other).
        Shot(id: "attention/next-steps", size: CGSize(width: 1440, height: 1000), keys: "gm", crop: .attentionList),
        Shot(id: "attention/next-step", keys: "gp/2841<CR>"),
        Shot(id: "attention/next-step-review", keys: "gm/2845<CR>", crop: .nextStep),
        // Other (.): the item's other steps and the actions, each with its key.
        Shot(id: "attention/other", keys: "gp/2841<CR>.", crop: .attentionDetail),
        // Once approved: the helper in a split under the reader, its plan, story, diffs and the permission it asks.
        Shot(id: "attention/helper", size: CGSize(width: 1440, height: 1000), keys: "gp/2841<CR>", prepare: {
            $0.loadHelperFixture()
        }),
        Shot(id: "attention/helper-zoom", size: CGSize(width: 1440, height: 1000), keys: "gp/2841<CR>zo", prepare: {
            $0.loadHelperFixture()
        }),
        // Its close-out: what it did, the replies heed will post, and what you do with them.
        Shot(
            id: "attention/helper-done", size: CGSize(width: 1440, height: 1000), keys: "gp/2841<CR>zo",
            crop: .helperCloseOut, prepare: { $0.loadHelperFixture(done: true) }
        ),
        Shot(id: "github/attention-reply", keys: "gm/2845<CR>R", crop: .confirm),
        // Mentions from long ago that no notification is about: folded out of For you, listed under Mentions.
        Shot(id: "github/attention-mentions", keys: "gm:attention.filter mentions<CR>"),
        // For you with Mentioned before unfolded.
        Shot(
            id: "github/attention-unfolded",
            size: CGSize(width: 1440, height: 1560),
            keys: "gmza",
            crop: .attentionList
        ),
        Shot(id: "github/attention-coverage", keys: "gm:attention.coverage<CR>", crop: .attentionDetail),
        // The catch-up card in each of its states, on the PR under the cursor.
        Shot(
            id: "github/attention-summary-summarizing", keys: "gm/2845<CR>", crop: .attentionSummary,
            prepare: { model in
                model.attention.setCatchUp(nil, for: summaryShotID)
                model.attention.summaryRuns[summaryShotID] = SummaryRun(
                    startedAt: Clock.now.addingTimeInterval(-3), agent: "claude", model: "haiku"
                )
            }
        ),
        Shot(id: "github/attention-summary-up-to-date", keys: "gm/2845<CR>", crop: .attentionSummary),
        Shot(
            id: "github/attention-summary-stale", keys: "gm/2845<CR>", crop: .attentionSummary, prepare: { model in
                let ago = { (minutes: Double) in Clock.now.addingTimeInterval(-minutes * 60) }
                model.attention.setCatchUp(CatchUpSummary(
                    text: "- The reviewer finds the validator good and has one question before approving.",
                    since: ago(40), coversUpTo: ago(20), count: 1, state: "open", writtenAt: ago(18),
                    agent: "claude", model: "haiku"
                ), for: summaryShotID)
            }
        ),
        Shot(
            id: "github/attention-summary-failed", keys: "gm/2845<CR>", crop: .attentionSummary, prepare: { model in
                model.attention.setCatchUp(nil, for: summaryShotID)
                let until = Clock.now.addingTimeInterval(40 * 60)
                model.attention.summaryFailures[summaryShotID] = SummaryFailure(
                    kind: .rateLimited, text: "claude rate limited until \(AgentUsage.clock(until))", until: until,
                    at: Clock.now.addingTimeInterval(-60), forUpdate: Clock.now
                )
            }
        ),
        Shot(
            id: "github/attention-summary-off", keys: "gm/2845<CR>", crop: .attentionSummary,
            prepare: { $0.applyConfig(source: "[llm]\nenabled = false\n") }
        ),
        // The ahead queue at work: the foot of the list says how far it is.
        Shot(
            id: "github/attention-summarizing", keys: "gm", crop: .attentionCoverage, cropPadding: 8,
            prepare: { $0.attention.summaryProgress = SummaryProgress(total: 5, done: 1) }
        ),
        // The mention search stopped at its cap: the foot of the list turns amber.
        Shot(id: "github/attention-missing", keys: "gm", crop: .attentionCoverage, cropPadding: 8, prepare: { model in
            var state = model.github
            var fetches = Fixtures.attentionFetches(model.attentionGitHub)
            fetches.mentions = SourceFetch(
                fetched: 200,
                total: 254,
                capped: true,
                at: Clock.now.addingTimeInterval(-60)
            )
            state.fetches = fetches
            model.commit(.githubSynced(state))
        }),
        Shot(id: "github/prs", keys: ":prs<CR>"),
        Shot(id: "github/reader-pr", size: CGSize(width: 1440, height: 1600), keys: ":prs<CR>go"),
        Shot(
            id: "github/reader-issue", size: CGSize(width: 1200, height: 1110), keys: "gigo", crop: .reader
        ),
        Shot(id: "github/feedback", keys: "go", prepare: withGreenInstructions),
        Shot(id: "github/delivery", keys: "go", crop: .delivery),
        Shot(id: "github/prompt", keys: "go", crop: .promptPreview, prepare: withGreenInstructions),
        // The setup wizard on the fake world's invented history: the Repos column's status, then each step.
        Shot(id: "github/repo-setup-repos", keys: "grhj", crop: .repoCard),
        Shot(id: "github/repo-setup-1-sampling", keys: "gr", crop: .dialog, prepare: { model in
            model.showRepoSetupSampling(Fixtures.main.repos[0].repo)
        }),
        Shot(id: "github/repo-setup-1-sample", keys: "grM", crop: .dialog),
        Shot(id: "github/repo-setup-2-propose", size: tall, keys: "grM<CR>", crop: .dialog),
        Shot(id: "github/repo-setup-3-validate", keys: "grM<CR><CR>", crop: .dialog),
        Shot(id: "github/repo-setup-4-write", keys: "grM<CR><CR><CR>", crop: .dialog),
    ]

    /// Tall enough for the wizard's whole proposal.
    private static let tall = CGSize(width: 1440, height: 1500)

    /// A `green_instructions`, so the prompt preview shows where they go.
    private static let withGreenInstructions: @MainActor (AppModel) -> Void = { model in
        model.applyConfig(source: "[pilot]\ngreen_instructions = \"Resolve the threads you addressed.\"\n")
    }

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
        Shot(id: "github/browse-third-scope", size: CGSize(width: 480, height: 900), keys: "gb", prepare: { model in
            model.browse.jumpSheet = true
        }),
        Shot(
            id: "github/browse-third-bulk", size: CGSize(width: 480, height: 900),
            keys: "gb<Space>j<Space>jjj<Space>"
        ),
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

    static let worktrees: [Shot] = [
        // A repo picked in the column (h, then j): its card, then its worktrees.
        Shot(
            id: "worktrees/repos", keys: "grhj",
            highlight: [.repoColumn, .cleanupBar, .repoCard, .worktreeTable]
        ),
        // All worktrees, grouped by repo.
        Shot(id: "worktrees/repos-all", keys: "gr"),
        Shot(id: "worktrees/repos-filtered", keys: "gr/fix<CR>", crop: .worktreeTable),
        // No repos under the roots yet: where to look, and the next step.
        Shot(id: "worktrees/repos-empty", size: CGSize(width: 1440, height: 760), keys: "gr", fixture: "empty"),
        Shot(id: "worktrees/repo-column", size: short, keys: "grhj", crop: .repoColumn),
        Shot(id: "worktrees/repo-card", keys: "grhj", crop: .repoCard),
        // Add or clone: your GitHub repos and your orgs', where each already is; typing narrows, space picks.
        Shot(id: "worktrees/add-repo", keys: "gra", crop: .addRepo),
        Shot(id: "worktrees/add-repo-picked", keys: "gra" + "acme/an<Space><C-n><Space>", crop: .addRepo),
        Shot(id: "worktrees/add-repo-org", keys: "gra<Tab><Tab>", crop: .addRepo),
        Shot(id: "worktrees/add-repo-typed", keys: "gra" + "acme/brand-new", crop: .addRepo),
        Shot(id: "worktrees/add-repo-folder", keys: "gra" + "~/Projects/side-project", crop: .addRepo),
        // Many orgs: two rows of chips at most, the rest behind "+N more", the chosen org always shown.
        Shot(id: "worktrees/add-repo-many-orgs", keys: "gra", crop: .addRepo, prepare: { manyOrgs($0) }),
        Shot(
            id: "worktrees/add-repo-many-orgs-picked",
            keys: "gra" + String(repeating: "<Tab>", count: 14),
            crop: .addRepo,
            prepare: { manyOrgs($0) }
        ),
        Shot(
            id: "worktrees/add-repo-many-orgs-menu",
            keys: "gra<C-o><C-n><C-n>",
            crop: .addRepo,
            prepare: { manyOrgs($0) }
        ),
        Shot(
            id: "worktrees/add-repo-many-orgs-narrow",
            keys: "gra",
            crop: .addRepo,
            prepare: { manyOrgs($0, width: 700) }
        ),
        Shot(id: "worktrees/import-worktree", keys: "Iw", crop: .picker),
        // Typing narrows by repo, branch or the path below its root, and marks what matched.
        Shot(id: "worktrees/import-worktree-filtered", keys: "Iwgantt", crop: .picker),
        Shot(id: "worktrees/import-path", keys: "Ip" + "code/wt/docs-toolkit/toc", crop: .picker),
        Shot(id: "worktrees/import-agent", keys: "Ia", crop: .picker),
        Shot(id: "worktrees/remove", keys: "gr4jvjd", crop: .confirm),
        Shot(id: "worktrees/cleanup-off", keys: "gr", crop: .cleanupBar),
        Shot(id: "worktrees/cleanup", keys: "gr", crop: .cleanupBar, prepare: { model in
            model.applyConfig(source: "[cleanup]\nenabled = true\nidle_days = 3\n")
        }),
        // A chat closed 40 days ago: its scratch folder goes with the cleanup too.
        Shot(id: "worktrees/cleanup-chats", keys: "gr", crop: .cleanupBar, prepare: withOldChat),
        Shot(id: "worktrees/cleanup-chats-confirm", keys: "grgC", crop: .confirm, prepare: withOldChat),
        // Work saved 120 days ago, past keep_archive_days: cleanup drops it, and says so first.
        Shot(id: "worktrees/cleanup-archives", keys: "grgC", crop: .confirm, prepare: withOldArchive),
        Shot(id: "worktrees/setup", keys: "gr", crop: .setupBanner, prepare: withSetupProposals),
        Shot(id: "worktrees/setup-review", keys: "grS", crop: .confirm, prepare: withSetupProposals),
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

    /// The session under the cursor with tasks of every source, as a worktree with a mise config, a Makefile and a
    /// package.json offers them.
    private static let withDiscoveredTasks: @MainActor (AppModel) -> Void = { model in
        model.showTasks([
            TaskSpec(name: "tests", command: "dotnet test"),
            TaskSpec(name: "build", command: "mise run build", source: .mise, detail: "Build the docs-toolkit binary"),
            TaskSpec(name: "lint", command: "mise run lint", source: .mise, detail: "dotnet format, verify only"),
            TaskSpec(name: "clean", command: "make clean", source: .make, detail: "Remove build output"),
            TaskSpec(name: "release", command: "make release", source: .make, detail: "Publish a release build"),
            TaskSpec(name: "dev", command: "pnpm run dev", source: .packageJSON, detail: "vite --port 3000"),
            TaskSpec(name: "storybook", command: "pnpm run storybook", source: .packageJSON, detail: "storybook dev"),
        ])
    }

    /// Every repo of the fake world with a pnpm lockfile, so Repos proposes its setup.
    private static let withSetupProposals: @MainActor (AppModel) -> Void = { model in
        for record in model.repos {
            model.propose(SetupProposal(commands: ["pnpm install"], reasons: ["pnpm-lock.yaml"]), for: record)
        }
    }

    static let diff: [Shot] = [
        Shot(id: "diff/overlay", keys: "gd"),
        Shot(id: "diff/split", keys: "gdt"),
        // Lines selected, as a drag over them or `v` selects them: the footer's actions say they act on the lines.
        Shot(id: "diff/select", keys: "gdjjvjj"),
        // `a` on a line: the comment box under it, a note being typed.
        Shot(id: "diff/note", keys: "gdjja" + typed(noteText)),
        // Queued: the hunk's header counts it, and it joins the PR's feedback.
        Shot(id: "diff/note-queued", keys: "gdjja" + typed(noteText) + "<CR>"),
        Shot(id: "github/feedback-note", keys: "gdjja" + typed(noteText) + "<CR><Esc>go"),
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
        Shot(id: "history/dashboard-bests", keys: "gh", crop: .dashboardBests),
        // With the closed chat: a quiet line in its day.
        Shot(id: "history/history", keys: "ghH", prepare: withChats),
        Shot(id: "history/detail", keys: "ghH", crop: .historyDetail, prepare: withChats),
        Shot(id: "history/filters", keys: "ghH", crop: .historyFilters),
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
        Shot(id: "history/ledger", keys: "ghL"),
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

    /// The new-goal wizard on the designs' goal (`WizardFixtures`): each step, the meters, the TL;DR over the wizard
    /// (at Go, where it says where the goal is going) and over a goal's page.
    static let wizard: [Shot] = [
        Shot(id: "goals/wizard-plan", crop: .wizardPlan, cropPadding: 0, prepare: { $0.loadWizardFixture(.plan) }),
        // A goal made from a session with a handoff: the agent's handoff above the planner's first question.
        Shot(id: "goals/wizard-plan-handoff", crop: .wizardPlan, cropPadding: 0, prepare: { $0.loadHandoffFixture() }),
        Shot(id: "goals/wizard-scene", prepare: { $0.loadWizardFixture(.plan) }),
        Shot(id: "goals/wizard-discard", keys: "D", prepare: { $0.loadWizardFixture(.plan) }),
        Shot(id: "goals/wizard-meters", crop: .wizardMeters, cropPadding: 16, prepare: { $0.loadWizardFixture(.plan) }),
        Shot(id: "goals/wizard-rail", crop: .wizardRail, cropPadding: 0, prepare: { $0.loadWizardFixture(.done) }),
        Shot(id: "goals/wizard-panel", crop: .wizardPanel, cropPadding: 0, prepare: { $0.loadWizardFixture(.panel) }),
        Shot(id: "goals/wizard-done", crop: .wizardDone, cropPadding: 0, prepare: { $0.loadWizardFixture(.done) }),
        Shot(id: "goals/wizard-tldr", keys: "T", crop: .tldr, cropPadding: 0, prepare: { $0.loadSplitFixture(.go) }),
        Shot(id: "goals/wizard-tldr-page", keys: "gGjT", crop: .tldr, cropPadding: 16),
    ] + split

    /// Step 4 Split and the goal's page (`SplitFixtures`): the complex goal's board with a part selected, the small
    /// goal's, a part's hover and fold-out, defining it with its agent, and the complex goal building.
    static let split: [Shot] = [
        Shot(
            id: "goals/split",
            crop: .splitBoard,
            cropPadding: 8,
            prepare: { $0.loadSplitFixture(.complex, part: "migrate") }
        ),
        Shot(id: "goals/split-small", prepare: { $0.loadSplitFixture(.small, part: "docs") }),
        Shot(id: "goals/split-hover", crop: .splitBoard, cropPadding: 8, prepare: {
            $0.loadSplitFixture(.complex, hover: "online")
        }),
        Shot(
            id: "goals/split-fold",
            crop: .splitFold,
            cropPadding: 0,
            prepare: { $0.loadSplitFixture(.complex, part: "migrate", folded: true) }
        ),
        Shot(id: "goals/split-define", crop: .splitDefine, cropPadding: 0, prepare: { model in
            model.loadSplitFixture(.complex, part: "migrate")
            model.perform(CommandInvocation(name: "split.define"))
        }),
        // Steps 5 and 6 on the complex goal: How careful with heed's suggestion, Go with its defaults.
        Shot(id: "goals/careful", crop: .wizardCareful, cropPadding: 0, prepare: { $0.loadSplitFixture(.careful) }),
        Shot(id: "goals/go", crop: .wizardGo, cropPadding: 0, prepare: { $0.loadSplitFixture(.go) }),
        Shot(id: "goals/go-scene", prepare: { $0.loadSplitFixture(.go) }),
        Shot(id: "goals/page-building", crop: .goalPage, cropPadding: 0, prepare: { $0.loadSplitFixture(.page) }),
        // The goal in the list once it went: its row reads as its page does.
        Shot(id: "goals/page-list", crop: .goalsList, cropPadding: 0, prepare: { $0.loadSplitFixture(.page) }),
        Shot(id: "goals/page-next", crop: .goalPageNext, cropPadding: 8, prepare: { $0.loadSplitFixture(.page) }),
    ]

    /// Goals (`gG`), on the fake world's goals (`GoalFixtures`).
    static let goals: [Shot] = wizard + [
        Shot(id: "goals/goals", keys: "gG"),
        // The goal with three versions: what is on it, its PRs and where its work was left.
        Shot(id: "goals/overview", keys: "gG", crop: .goalsOverview, cropPadding: 0),
        Shot(id: "goals/doc", keys: "gGjE"),
        // New goal from the session under the cursor: its title and prompt filled in.
        Shot(id: "goals/new", crop: .goalForm, cropPadding: 24, prepare: { model in
            model.perform(CommandInvocation(name: "goal.new", target: .session("s5")))
            model.goals.form?.statement = "Every editor rule passes the 0.17 spec tests, and the suite runs on each PR."
        }),
        // The goal's items by stage, filled by evidence; its board; the changes to GOAL.md the work suggests.
        Shot(id: "goals/matrix", keys: "gG", crop: .goalMatrix, cropPadding: 8),
        // The pane switcher above every pane of a goal, and how far the goal is.
        Shot(id: "goals/pane-tabs", keys: "gGjB", crop: .goalPaneBar, cropPadding: 0),
        Shot(id: "goals/progress", keys: "gG", crop: .goalLeft, cropPadding: 8),
        // A new goal: its overview with the next-steps card, its GOAL.md looking unfinished, and sharpened.
        Shot(id: "goals/guided", keys: "gG:goal.new<Space>Faster<Space>search<CR>"),
        Shot(
            id: "goals/guided-card",
            keys: "gG:goal.new<Space>Faster<Space>search<CR>",
            crop: .goalGuide,
            cropPadding: 8
        ),
        Shot(id: "goals/doc-unfinished", keys: "gG:goal.new<Space>Faster<Space>search<CR>", then: ["E"]),
        Shot(
            id: "goals/guided-sharpened", keys: "gG:goal.new<Space>Faster<Space>search<CR>",
            then: ["w", "y", "y", "y", "y", "E"], crop: .goalGuide, cropPadding: 8
        ),
        Shot(id: "goals/board", keys: "gGjB", crop: .goalsBoard, cropPadding: 0),
        Shot(id: "goals/proposals", keys: "gGjE", crop: .goalProposals, cropPadding: 8),
        Shot(id: "goals/session-chip", keys: "", crop: .sidebar, cropPadding: 0),
        Shot(id: "goals/inspector", keys: "", crop: .inspectorGoal, cropPadding: 8),
        // Unassigned: what heed decided about new work lately, its ask, and a goal it suggests.
        Shot(id: "goals/unassigned", keys: "gGU", crop: .goalsUnassigned, cropPadding: 0),
        // The cursor on the suggested goal, its keys showing.
        Shot(id: "goals/suggestion", keys: "gGUj", crop: .goalsUnassigned, cropPadding: 0),
        // heed's ask in Needs you, answered with one key.
        Shot(id: "goals/attach-ask", keys: typed(":asks.focus z-order") + "<CR>", crop: .center),
        // Reviewers (R): the implementation reviewer under the cursor, its objections and why its score is what it is.
        Shot(id: "goals/reviewers", keys: "gGjR<Tab>j", crop: .goalReviewerList, cropPadding: 0),
        Shot(id: "goals/reviewer-detail", keys: "gGjR<Tab>j<Tab>", crop: .goalReviewerDetail, cropPadding: 8),
        Shot(id: "goals/how-happy", keys: "gG", crop: .goalHappy, cropPadding: 8),
        // The goal mirrored to GitHub: its tracker, meta issue, last sync and a colleague's change waiting.
        // The anchors goal, mirrored, without the swarm's board that would make its overview a page.
        Shot(
            id: "goals/mirror",
            size: CGSize(width: 1440, height: 1300),
            keys: "gGj",
            crop: .goalMirror,
            cropPadding: 8,
            prepare: { model in
                model.goals.boards = [:]
                model.goals.board = nil
            }
        ),
        // Item sources: a goal reviewing an invented repo's open PRs, one item per PR, each done once you reviewed it;
        // the board they make; and a goal heed read as a set of issues, its proposed source waiting for y.
        Shot(id: "goals/sources", keys: "gGk", crop: .goalSources, cropPadding: 8, prepare: {
            $0.loadSourcesFixture()
        }),
        Shot(id: "goals/source-board", keys: "gGkB", prepare: { $0.loadSourcesFixture() }),
        Shot(id: "goals/source-proposal", keys: "gGkk", crop: .goalSources, cropPadding: 8, prepare: {
            $0.loadSourcesFixture()
        }),
        // The proposal in the guided card's Add the work, and the source dialog checking its query as it is typed.
        Shot(id: "goals/source-guided", keys: "gGkk", crop: .goalGuide, cropPadding: 8, prepare: {
            $0.loadSourcesFixture()
        }),
        Shot(id: "goals/source-form", keys: "gGk", crop: .sourceForm, cropPadding: 24, prepare: { model in
            model.loadSourcesFixture()
            model.perform(CommandInvocation(name: "view.goals"))
            model.perform(CommandInvocation(name: "row.prev"))
            model.perform(CommandInvocation(name: "goal.source.add"))
            model.goals.sourceForm?.query = "reviews acme/widgets"
        }),
        Shot(id: "goals/quality-bars", keys: "gGjR", crop: .goalBars, cropPadding: 8),
        Shot(id: "goals/spawn", keys: "gGjR", crop: .goalSpawn, cropPadding: 8, prepare: { model in
            model.goals.spawn.kind = .security
            model.goals.spawn.policy = .nightly
        }),
        // Personas (P): who the goal needs, gaps first; the first gap under the cursor, its evidence and its file.
        Shot(id: "goals/personas", keys: "gGjP<Tab>"),
        Shot(id: "goals/persona-table", keys: "gGjP<Tab>", crop: .goalPersonaList, cropPadding: 8),
        Shot(id: "goals/persona-file", keys: "gGjP<Tab>", crop: .goalPersonaFile, cropPadding: 8),
        // Evaluations (X): the DX evaluator's two walks, its friction log, and the lens picker.
        Shot(id: "goals/evaluations", keys: "gGjX<Tab>", crop: .goalEvaluations, cropPadding: 0),
        Shot(id: "goals/walk", keys: "gGjX", crop: .goalEvaluator, cropPadding: 8),
        Shot(id: "goals/friction", keys: "gGjX<Tab>", crop: .goalFriction, cropPadding: 8),
        Shot(id: "goals/lenses", keys: "gGjX", crop: .goalLenses, cropPadding: 8),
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
        Shot(id: "goals/swarm-plan", keys: "gGS", crop: .swarmPlan, cropPadding: 0),
        Shot(id: "goals/swarm-questions", keys: "gGS", crop: .swarmQuestions, cropPadding: 8),
        Shot(id: "goals/swarm-approved", keys: "gGjS"),
        Shot(id: "goals/swarm-diff", keys: "gGjS<Tab>j", crop: .swarmVersions, cropPadding: 8),
        Shot(id: "goals/swarm-edit", keys: "gGSje", crop: .swarmEditor, cropPadding: 8),
        // Taller: the goal's next-steps card pushes the swarm panel below the fold of a 900-point window.
        Shot(
            id: "goals/swarm-goal-page", size: CGSize(width: 1440, height: 1300), keys: "gG", crop: .goalSwarm,
            cropPadding: 8
        ),
        // The anchors swarm running: 1.2 merged and done, 1.1's PR green, two workers stacked on it, one asking.
        Shot(id: "goals/swarm-running", keys: "gGjS", prepare: { $0.loadRunningSwarmFixture(.running) }),
        Shot(id: "goals/swarm-stacked", keys: "gGjS", crop: .swarmTask, cropPadding: 8, prepare: {
            $0.loadRunningSwarmFixture(.running)
            $0.shotTaskRegions = ["validator-speed": .swarmTask]
        }),
        Shot(
            id: "goals/swarm-goal-running",
            size: CGSize(width: 1440, height: 640),
            keys: "gGj",
            crop: .goalPage,
            cropPadding: 8,
            prepare: {
                $0.loadRunningSwarmFixture(.running)
            }
        ),
        // The same swarm at its 4 h limit: paused, the plan pane says so, and Needs you asks for more.
        Shot(id: "goals/swarm-limit", keys: "gGjS", crop: .swarmLimit, cropPadding: 8, prepare: {
            $0.loadRunningSwarmFixture(.pausedAtLimit)
        }),
        Shot(id: "goals/swarm-limit-ask", keys: typed(":asks.focus limit") + "<CR>", crop: .center, prepare: {
            $0.loadRunningSwarmFixture(.pausedAtLimit)
        }),
        // Landing: every task has its PR; the merge order on the right, the two PRs stacked on #412 held after it.
        Shot(id: "goals/swarm-landing", keys: "gGjS", prepare: { $0.loadRunningSwarmFixture(.landing) }),
        Shot(id: "goals/swarm-order", keys: "gGjS", crop: .swarmOrder, cropPadding: 8, prepare: {
            $0.loadRunningSwarmFixture(.landing)
        }),
        Shot(id: "goals/swarm-held", keys: "gGjS", crop: .swarmHeld, cropPadding: 8, prepare: {
            $0.loadRunningSwarmFixture(.landing)
            $0.shotTaskRegions = ["sample-site": .swarmHeld]
        }),
        // m: the outline itself in merge order.
        Shot(id: "goals/swarm-merge-order", keys: "gGjSm", crop: .swarmOutline, cropPadding: 8, prepare: {
            $0.loadRunningSwarmFixture(.landing)
        }),
        // The repo's merge queue takes the swarm's PRs in its order, the held ones held.
        Shot(
            id: "goals/swarm-merge-queue",
            keys: typed(":merge.queue docs-toolkit") + "<CR>",
            crop: .pilotDetail,
            prepare: { $0.loadRunningSwarmFixture(.landing) }
        ),
        // Done: every task merged, the stacked PRs moved to main first; the goal page says the goal stays open.
        Shot(id: "goals/swarm-done", keys: "gGjS", prepare: { $0.loadRunningSwarmFixture(.done) }),
        Shot(
            id: "goals/swarm-goal-done",
            size: CGSize(width: 1440, height: 640),
            keys: "gGj",
            crop: .goalPage,
            cropPadding: 8,
            prepare: {
                $0.loadRunningSwarmFixture(.done)
            }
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
        Shot(id: "goals/swarm-steering", keys: "gGjS<Tab><Tab>jjjjj", crop: .swarmSteering, cropPadding: 8, prepare: {
            $0.loadSteeringFixture()
        }),
        Shot(id: "goals/swarm-agent-log", keys: "gGjSjj", crop: .swarmAgentLog, cropPadding: 8, prepare: {
            $0.loadSteeringFixture()
        }),
        // Watching: the agents pane with 2.2 stuck on the same build error (heed nudged it, then asked for it and the
        // controller answered), what changed since you last looked, the map, the steering log of that escalation,
        // and the done swarm's end-of-build summary.
        Shot(
            id: "goals/swarm-agents",
            keys: "gGjW",
            crop: .swarmAgents,
            cropPadding: 0,
            prepare: { $0.loadWatchFixture() }
        ),
        Shot(id: "goals/swarm-agents-scene", keys: "gGjW", prepare: { $0.loadWatchFixture() }),
        // 2.1's worker on @devbox (k from the stuck 2.2): the chip on its row and over its detail.
        Shot(id: "goals/swarm-agents-remote", keys: "gGjWk", prepare: { $0.loadWatchFixture(.remote) }),
        Shot(id: "goals/swarm-stuck", keys: "gGjW", crop: .swarmAgent, cropPadding: 8, prepare: {
            $0.loadWatchFixture()
        }),
        // With Hunch as the decider: its reading of 2.1's pane says stuck, and the signal names Hunch as its source.
        Shot(id: "goals/swarm-stuck-hunch", keys: "gGjW", crop: .swarmAgent, cropPadding: 8, prepare: {
            $0.loadHunchScreenFixture()
        }),
        Shot(id: "goals/swarm-since", keys: "gGjW", crop: .swarmDigest, cropPadding: 8, prepare: {
            $0.loadWatchFixture()
        }),
        Shot(
            id: "goals/swarm-map",
            keys: "gGjVlj",
            crop: .swarmMap,
            cropPadding: 0,
            prepare: { $0.loadWatchFixture() }
        ),
        Shot(id: "goals/swarm-escalation", keys: "gGjS<Tab><Tab>", crop: .swarmSteering, cropPadding: 8, prepare: {
            $0.loadWatchFixture()
        }),
        Shot(
            id: "goals/swarm-summary",
            keys: "gGjW",
            crop: .swarmSummary,
            cropPadding: 0,
            prepare: { $0.loadSummaryFixture() }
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
        Shot(id: "keyboard/hints-list", size: short, keys: "gif", crop: .list),
        Shot(id: "keyboard/command-line", keys: ":vie", crop: .commandLine),
        Shot(id: "keyboard/visual", size: short, keys: "grvjj", crop: .worktreeTable),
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
        Shot(
            id: "configuration/attention-rules", subject: .settings(.attention), size: CGSize(
                width: 1300,
                height: 1480
            ),
            prepare: { model in
                model.attention.ruleDraftSeed = Fixtures.attentionRules.map {
                    $0.hasPrefix("ci ") ? "ci ignore" : $0
                } + ["mention team:? lower", "# the rest", "assigend boost 1"]
                model.attention.ruleFormSeed = AttentionRuleForm(
                    clauses: [.reason(.review), .repo("acme/guides")], weight: .lower, notify: false
                )
            }
        ),
        // The editor at work: a repo typed without its org is caught before the rule can be added.
        Shot(
            id: "configuration/attention-rule-editor", subject: .settings(.attention),
            size: CGSize(width: 1300, height: 1120), crop: .settingsSection, cropPadding: 8, item: "Rules",
            prepare: { model in
                model.attention.ruleDraftSeed = ["mention user:me boost 3", "author bot:dependabot ignore"]
                model.attention.ruleFormSeed = AttentionRuleForm(
                    clauses: [.reason(.ci), .repo("guides"), .branch("main|release/*")], weight: .boost2, notify: true
                )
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
