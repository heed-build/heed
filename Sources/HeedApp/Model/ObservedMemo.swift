import Foundation
import HeedCore
import Observation

/// A value computed from `@Observable` models, kept until something it read changes. Reading it from a view body
/// registers the view on the memo itself, so the view redraws when the inputs change and recomputes once, however
/// many times the body asks. `compute` runs on the main actor, inside the first read after a change.
@MainActor
@Observable
final class ObservedMemo<Value> {
    @ObservationIgnored private var value: Value?
    /// Bumped when an input changes: what a reader depends on.
    private var generation = 0
    @ObservationIgnored private(set) var computations = 0

    private func invalidate() {
        value = nil
        generation &+= 1
    }

    func read(_ compute: () -> Value) -> Value {
        _ = generation
        if let value { return value }
        computations += 1
        let fresh = withObservationTracking(compute) { [weak self] in
            // Called as the input is about to change, on whichever actor changes it.
            MainActor.assumeIsolated {
                guard let self else { return }
                self.invalidate()
                // A read between this willSet and the end of the change (a didSet) would have computed from the old
                // value: if one did, drop that result once the change has landed.
                let seen = self.computations
                Task { @MainActor [weak self] in
                    if let self, self.computations != seen { self.invalidate() }
                }
            }
        }
        value = fresh
        return fresh
    }
}

/// What Autopilot's views read, each computed once until the models it reads change.
@MainActor
final class AutopilotMemos {
    let repos = ObservedMemo<[Repo]>()
    let facts = ObservedMemo<[String: AutopilotRepoFacts]>()
    let entries = ObservedMemo<[AutopilotEntry]>()
    let nudges = ObservedMemo<[AutopilotNudge]>()
}
