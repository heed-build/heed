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
