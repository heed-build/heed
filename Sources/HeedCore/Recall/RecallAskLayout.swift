import Foundation

/// Where the Ask page is in its life, and what each phase shows (design round 2, `r3-motion`). The view reads this; it
/// holds no layout rules of its own, so the empty -> sent -> answered logic is tested here.
public enum RecallAskPhase: Equatable, Sendable {
    /// No turn yet: the heading, the sentence, the composer and the example chips sit centred in the whole island.
    case empty
    /// A question was sent and nothing answered it yet: the composer is docked and the Evidence column is open.
    case sent
    /// An answer (or a note) is in: the thread, its evidence and the docked composer.
    case answered

    public init(turns: Int, answered: Bool) {
        self = turns == 0 ? .empty : answered ? .answered : .sent
    }

    /// The composer sits at the bottom of the chat column, not in the middle of the island.
    public var composerDocked: Bool { self != .empty }

    /// The Evidence column is open. While the chat is empty it is hidden and the island is the whole box.
    public var evidenceOpen: Bool { self != .empty }

    /// The heading and sentence are on screen.
    public var headingShown: Bool { self == .empty }

    /// The example prompts are on screen (they go on the first send).
    public var chipsShown: Bool { self == .empty }

    /// How far the example chips fade: to `RecallMotion.chipsTypingOpacity` from the first key, full otherwise.
    public func chipsOpacity(typed: String?) -> Double {
        (typed?.isEmpty ?? true) ? 1 : RecallMotion.chipsTypingOpacity
    }
}

/// The send motion's numbers, in one place (design `r3-motion`). Seconds, points, opacity.
public enum RecallMotion {
    /// The composer's travel from the centre to the dock: a spring.
    public static let composerSpringDuration = 0.35
    public static let composerSpringBounce = 0.1
    /// The heading and sentence leave: a fade, rising this far, and never travelling down with the composer.
    public static let headingFade = 0.15
    public static let headingRise: Double = 14
    /// The example chips fade to this on the first key.
    public static let chipsTypingOpacity = 0.35
    public static let chipsFade = 0.12
    /// The Evidence column opens, 0 to `evidenceWidth`, easeInOut, after `evidenceDelay`.
    public static let evidenceWidth: Double = 340
    public static let evidenceDuration = 0.3
    public static let evidenceDelay = 0.08
    /// The question bubble rises (8 pt and a fade).
    public static let bubbleDuration = 0.2
    public static let bubbleRise: Double = 8
    /// An evidence card fades in; each starts this much after the one before.
    public static let cardFade = 0.2
    public static let cardStagger = 0.04
    /// Reduce Motion: no travel and no width animation, only a crossfade between the two layouts.
    public static let reducedCrossfade = 0.15

    /// When card `index` starts fading in, counted from the moment the answer lands.
    public static func cardDelay(index: Int) -> Double { Double(max(index, 0)) * cardStagger }
}

/// The example prompts under the empty composer: up to three, from the components the memory knows, so they are about
/// this org's own history.
public enum RecallExamples {
    public static let limit = 3

    public static func questions(components: [String]) -> [String] {
        var out: [String] = []
        if components.indices.contains(0) { out.append("Why does \(components[0]) work this way?") }
        out.append("What changed since last week?")
        if components.indices.contains(1) { out.append("What is still open on \(components[1])?") }
        return Array(out.prefix(limit))
    }
}
