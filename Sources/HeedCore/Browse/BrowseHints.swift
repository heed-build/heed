import Foundation

/// The status bar's hint line in Browse, which changes with what the keys do now: two or more items picked (the bulk
/// keys), a reader pushed over the list (back, scroll, the verbs), an agent run on the item (steer, keep, close, or the
/// drafted review's three keys). Nil is the ordinary list, which keeps the card's two hints.
public enum BrowseHints {
    public enum Run: Equatable, Sendable {
        /// The clone card is up: the repo is not on this Mac.
        case needsClone
        /// Preparing or working: the agent is busy.
        case busy
        /// A turn ended and nothing is drafted: it waits for what you say.
        case waiting
        /// A review is drafted and waits for Post.
        case reviewDraft
    }

    public struct State: Equatable, Sendable {
        public var picks = 0
        public var pushedReader = false
        public var run: Run?
        public init(picks: Int = 0, pushedReader: Bool = false, run: Run? = nil) {
            self.picks = picks
            self.pushedReader = pushedReader
            self.run = run
        }
    }

    /// `key` is a command's key as the live keymap has it (in Browse's own scope, or the bulk scope for
    /// `browse.bulk.*`).
    public static func line(_ state: State, key: (String) -> String) -> String? {
        if state.picks >= 2 {
            return "\(state.picks) picked · \(key("browse.bulk.session")) one session · "
                + "\(key("browse.bulk.each")) one per repo · \(key("browse.bulk.goal")) a goal · "
                + "\(key("browse.bulk.label")) label · \(key("browse.bulk.assign")) assign to me · "
                + "\(key("browse.bulk.comment")) comment · \(key("browse.bulk.close")) close · ⎋ clear"
        }
        switch state.run {
        case .needsClone:
            return "\(key("browse.clone.go")) clone and start · \(key("browse.clone.only")) just clone · "
                + "\(key("browse.clone.folder")) change the folder · ⎋ not now"
        case .busy, .waiting:
            return "\(key("browse.run.steer")) steer · \(key("browse.run.keep")) keep as a session · ⎋ close the run"
        case .reviewDraft:
            return "\(key("browse.run.review.post")) post the review · \(key("browse.run.review.edit")) change it · "
                + "\(key("browse.run.review.discard")) discard · \(key("browse.run.steer")) steer · ⎋ close the run"
        case nil: break
        }
        if state.pushedReader {
            return "⎋ back · \(key("browse.reader.down")) \(key("browse.reader.up")) scroll · "
                + "\(key("browse.fix")) fix · \(key("browse.implement")) implement · \(key("browse.chat")) chat · "
                + "\(key("browse.review")) review · \(key("items.start")) session"
        }
        return nil
    }

    /// The jump sheet's own line (third width).
    public static var jumpSheet: String {
        "j k move · ↩ go · / type to find · ⎋ close"
    }
}
