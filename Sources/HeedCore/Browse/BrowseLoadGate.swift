import Foundation

/// A cap on how many gh calls Browse's palette has in flight, and a dedupe of the ones already asked: opening ⌘K asks
/// for each org's repos and count, and every org is a call. At most `limit` run; a key asked while it is in flight is
/// not asked again.
public actor BrowseLoadGate {
    public let limit: Int
    private var running = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var inFlight: Set<String> = []
    /// The most calls that ran at once, for the tests.
    public private(set) var peak = 0

    public init(limit: Int = 3) { self.limit = max(1, limit) }

    /// Runs `work` when a slot is free; nil, without running it, when `key` is already in flight.
    public func run<T: Sendable>(key: String, _ work: @Sendable () async -> T) async -> T? {
        guard inFlight.insert(key).inserted else { return nil }
        if running >= limit {
            await withCheckedContinuation { waiting.append($0) }
        } else {
            running += 1
        }
        peak = max(peak, running)
        let result = await work()
        if waiting.isEmpty { running -= 1 } else { waiting.removeFirst().resume() }
        inFlight.remove(key)
        return result
    }
}
