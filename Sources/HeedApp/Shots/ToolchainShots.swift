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
