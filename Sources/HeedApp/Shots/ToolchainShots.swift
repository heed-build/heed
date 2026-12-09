import CoreGraphics
import HeedCore

/// The toolchain's screenshots: the getting-ready card and its states, the repo's Toolchain page, and Add repo's
/// "get it ready" switches.
extension Shots {
    static let toolchain: [Shot] = [
        Shot(
            id: "toolchain/first-run",
            prepare: { $0.showToolchainCard("running") }
        ),
        Shot(
            id: "toolchain/failed",
            prepare: { $0.showToolchainCard("failed") }
        ),
        // A session started from an external contributor's work: none of the setup ran, and Run anyway… asks.
        Shot(
            id: "worktrees/toolchain-external-skipped",
            prepare: { $0.showToolchainCard("external") }
        ),
        // A prompt that links a first-time contributor's pull request from a fork: the form says so before anything
        // starts (`ExternalGate.startWorkLinks`).
        Shot(
            id: "start-work/external-linked",
            keys: "o" + typed("Review https://github.com/acme/docs-toolkit/pull/2860 and fix the anchors"),
            crop: .dialog,
            prepare: { model in
                let ref = PullRef(repo: Repo(org: "acme", name: "docs-toolkit"), number: 2860)
                let subject = ExternalGate.Subject.pull(ref, authorship: PullAuthorship(
                    author: "new-contributor", association: "FIRST_TIME_CONTRIBUTOR", crossRepository: true
                ))
                model.linkFacts[subject.id] = subject
            }
        ),
        // A session that started from external work: its row says so in the rail, and its inspector says what heed did.
        Shot(
            id: "sessions/external-origin", size: CGSize(width: 1440, height: 760),
            prepare: { model in
                guard var session = model.sessions.first else { return }
                session.origin = .external(["@new-contributor"])
                model.commit(.sessionUpserted(session))
            }
        ),
        // A goal whose task is the work of an external contributor: its row is marked, and its worker gets no setup.
        Shot(
            id: "goals/external-item", goal: "anchors-survive-page-moves", keys: "S",
            prepare: { model in
                let ref = PullRef(repo: Repo(org: "acme", name: "docs-toolkit"), number: 2860)
                let subject = ExternalGate.Subject.pull(ref, authorship: PullAuthorship(
                    author: "new-contributor", association: "FIRST_TIME_CONTRIBUTOR", crossRepository: true
                ))
                model.linkFacts[subject.id] = subject
            }
        ),
        // Autopilot on a pull request from an external contributor: its row says heed only watches it.
        Shot(
            id: "autopilot/external-watch", keys: "gwN",
            prepare: { _ in
                let ref = PullRef(repo: Repo(org: "acme", name: "docs-toolkit"), number: 2841)
                PullTrustBook.shared.record(
                    PullAuthorship(
                        author: "new-contributor",
                        association: "FIRST_TIME_CONTRIBUTOR",
                        crossRepository: true
                    ),
                    for: ref
                )
            }
        ),
        // A session that began on a repo that is not cloned yet: the clone is its first step.
        Shot(id: "worktrees/clone-step-running", prepare: { $0.showToolchainCard("clone-running") }),
        Shot(id: "worktrees/clone-step-failed", prepare: { $0.showToolchainCard("clone-failed") }),
        Shot(
            id: "start-work/uncloned-repo", keys: "o" + prompt + "<Esc>jj/globex/report-engine<CR>",
            crop: .dialog
        ),
        Shot(
            id: "toolchain/trust-first-run",
            prepare: { $0.showToolchainCard("asking") }
        ),
        Shot(
            id: "toolchain/repo-page", worktrees: .firstRepo,
            prepare: { $0.showToolchainPage(Repo(org: "acme", name: "docs-toolkit")) }
        ),
        Shot(
            id: "toolchain/add-repo", keys: "a" + "acme/an<Space>", worktrees: .all, crop: .addRepo
        ),
    ]
}
