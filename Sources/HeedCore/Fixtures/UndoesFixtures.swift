import Foundation

public extension Fixtures {
    /// The call-out of the design board `sessions-conflict`: a change to the retry code undoes a settled decision.
    enum Undoes {
        public static func retryCap(session: String) -> UndoesFlag {
            UndoesFlag(
                session: session, card: "card-fixture-retry",
                text: "The 5-minute cap on retries",
                why: "Runaway retries filled the queue and delayed every other job",
                rejected: "No cap, relying on backoff alone",
                quote: "five minutes and then give up, no more",
                agreed: Date(timeIntervalSince1970: 1_792_000_000), org: "acme"
            )
        }
    }
}
