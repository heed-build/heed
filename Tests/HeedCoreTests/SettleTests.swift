@testable import HeedCore
import Testing

/// Time here is a counter the fake `sleep` advances, so nothing waits and nothing depends on how loaded the machine is.
@MainActor
struct SettleTests {
    @MainActor private final class FakeClock {
        let origin = ContinuousClock.now
        var elapsed = Duration.zero
        var sleeps = 0
        func now() -> ContinuousClock.Instant { origin.advanced(by: elapsed) }
        func sleep(_ d: Duration) async {
            sleeps += 1
            elapsed += d
        }
    }

    @Test func aConditionThatAlreadyHoldsReturnsAtOnce() async {
        let clock = FakeClock()
        var checks = 0
        let held = await Settle.until(timeout: .seconds(5), now: clock.now, sleep: clock.sleep) {
            checks += 1
            return true
        }
        #expect(held)
        #expect(checks == 1)
        #expect(clock.sleeps == 0)
    }

    @Test func aConditionThatHoldsLateIsWaitedFor() async {
        let clock = FakeClock()
        var checks = 0
        let held = await Settle.until(
            timeout: .seconds(5),
            interval: .milliseconds(5),
            now: clock.now,
            sleep: clock.sleep
        ) {
            checks += 1
            return checks >= 8
        }
        #expect(held)
        #expect(checks == 8)
        #expect(clock.sleeps == 7)
    }

    @Test func aConditionThatNeverHoldsFailsOnlyOnceTheDeadlinePasses() async {
        let clock = FakeClock()
        let held = await Settle.until(
            timeout: .milliseconds(100),
            interval: .milliseconds(5),
            now: clock.now,
            sleep: clock.sleep
        ) {
            false
        }
        #expect(!held)
        #expect(clock.elapsed == .milliseconds(100))
        #expect(clock.sleeps == 20)
    }

    @Test func aConditionThatHoldsJustBeforeTheDeadlineStillPasses() async {
        let clock = FakeClock()
        var checks = 0
        let held = await Settle.until(
            timeout: .milliseconds(100),
            interval: .milliseconds(5),
            now: clock.now,
            sleep: clock.sleep
        ) {
            checks += 1
            return checks == 20
        }
        #expect(held)
    }
}
