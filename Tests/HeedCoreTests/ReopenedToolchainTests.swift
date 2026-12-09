import Foundation
@testable import HeedCore
import Testing

/// A session that comes back from external work shows the held-back strip; one of your own work shows none.
struct ReopenedToolchainTests {
    private func facts() -> ToolchainFacts {
        var facts = ToolchainFacts()
        facts.packages = ["npm ci"]
        return facts
    }

    @Test func ownWorkGetsNoStripAsBefore() {
        let plan = ToolchainPlan.reopened(
            facts: facts(), record: ToolchainRecord(), offerTrust: true, install: true, origin: nil
        )
        #expect(plan == nil)
    }

    @Test func externalWorkGetsTheHeldBackStripWithRunAnyway() throws {
        let plan = try #require(ToolchainPlan.reopened(
            facts: facts(), record: ToolchainRecord(), offerTrust: true, install: true,
            origin: .external(["@mara"])
        ))
        #expect(plan.external?.logins == ["@mara"])
        #expect(!plan.asksTrust, "nothing is asked: it is skipped")
        #expect(!plan.heldSteps.isEmpty, "what Run anyway would run")
        let skipped = plan.steps.filter(\.id.isSetup).map(\.state)
        #expect(!skipped.isEmpty)
        #expect(skipped.allSatisfy { $0 == .skipped(ToolchainPlan.externalWhy) })
        #expect(plan.released().external == nil)
    }

    @Test func nothingToHoldIsNoStrip() {
        let plan = ToolchainPlan.reopened(
            facts: ToolchainFacts(), record: ToolchainRecord(), offerTrust: true, install: true,
            origin: .external(["@mara"])
        )
        #expect(plan == nil)
    }
}
