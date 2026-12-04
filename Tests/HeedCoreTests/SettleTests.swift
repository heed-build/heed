@testable import HeedCore
import Testing

@MainActor
struct SettleTests {
    @Test func aConditionThatAlreadyHoldsReturnsAtOnce() async {
        var checks = 0
        let held = await Settle.until(timeout: .seconds(5)) { checks += 1; return true }
        #expect(held)
        #expect(checks == 1)
    }

    @Test func aConditionThatHoldsLateIsWaitedFor() async {
        var checks = 0
        let held = await Settle.until(timeout: .seconds(5), interval: .milliseconds(5)) {
            checks += 1
            return checks >= 8
        }
        #expect(held)
        #expect(checks == 8)
    }

    @Test func aConditionThatNeverHoldsFailsAtTheDeadline() async {
        let start = ContinuousClock.now
        let held = await Settle.until(timeout: .milliseconds(100), interval: .milliseconds(5)) { false }
        #expect(!held)
        #expect(ContinuousClock.now - start >= .milliseconds(100))
    }
}
