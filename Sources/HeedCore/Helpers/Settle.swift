import Foundation

/// Waits for a condition instead of guessing how long it takes: the answer to a check that races something running
/// off the main actor, where a fixed delay passes on a quiet machine and fails on a loaded one.
public enum Settle {
    /// Checks `condition` now, then every `interval` until it holds or `timeout` has passed. Returns whether it held;
    /// the caller names what it was waiting for in the failure it reports. A condition that holds at once costs no
    /// wait.
    @MainActor
    public static func until(
        timeout: Duration, interval: Duration = .milliseconds(20), _ condition: () -> Bool
    ) async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while !condition() {
            if ContinuousClock.now >= deadline { return false }
            try? await Task.sleep(for: interval)
        }
        return true
    }
}
