import CryptoKit
import Foundation

/// How far heed trusts who a card's words came from. Ordered: replacing a decision needs a tier at least as high as
/// the one it replaces.
public enum TrustTier: Int, Codable, Comparable, Hashable, Sendable, CaseIterable {
    /// Text other people wrote (a PR body, an issue, a comment). It can support a card and never create one.
    case thirdParty = 0
    /// What the coding agent concluded.
    case agent = 1
    /// Something you said or did.
    case you = 2

    public static func < (lhs: TrustTier, rhs: TrustTier) -> Bool { lhs.rawValue < rhs.rawValue }

    public var label: String {
        switch self {
        case .thirdParty: "third-party text"
        case .agent: "agent conclusion"
        case .you: "you"
        }
    }
}

/// How sure heed is of a card: `once` when it has been seen once, `settled` when a merged PR backs it or you said it.
public enum CardConfidence: String, Codable, Hashable, Sendable {
    case once
    case settled

    /// Settled needs a source that can create a card (never third-party text alone), and then a merged PR or your own
    /// words.
    public static func of(tier: TrustTier, mergedPull: Bool) -> CardConfidence {
        tier > .thirdParty && (tier == .you || mergedPull) ? .settled : .once
    }
}

/// What the summary call says of one decision, before heed checks it against the session record. The model fills
/// every field it can; heed decides the trust tier and the dates it cannot take on trust.
public struct DecisionDraft: Equatable, Sendable {
    public var text: String
    public var why: String
    public var rejected: String?
    /// A short quote, verbatim from the session record.
    public var quote: String
    public var validFrom: Date?
    public var validUntil: Date?
    /// The id of an earlier card this one replaces, from the "Known decisions" the call was given.
    public var supersedes: String?
    /// The components it touches, as the repo names them.
    public var components: [String]

    public init(
        text: String, why: String = "", rejected: String? = nil, quote: String, validFrom: Date? = nil,
        validUntil: Date? = nil, supersedes: String? = nil, components: [String] = []
    ) {
        self.text = text
        self.why = why
        self.rejected = rejected
        self.quote = quote
        self.validFrom = validFrom
        self.validUntil = validUntil
        self.supersedes = supersedes
        self.components = components
    }

    static let limit = 6

    /// The JSON Schema of one item of `decision_cards`.
    static var schema: [String: Any] {
        let text: [String: Any] = ["type": "string"]
        let nullable: [String: Any] = ["type": ["string", "null"]]
        return [
            "type": "object",
            "properties": [
                "text": text, "why": text, "rejected": nullable, "quote": text, "valid_from": nullable,
                "valid_until": nullable, "supersedes": nullable,
                "components": ["type": "array", "items": text] as [String: Any],
            ],
            "required": ["text", "why", "rejected", "quote", "valid_from", "valid_until", "supersedes", "components"],
            "additionalProperties": false,
        ]
    }

    /// Reads the list leniently: an item without text or quote is dropped, dates are `yyyy-MM-dd` or ISO 8601.
    static func parse(_ items: [Any]) -> [DecisionDraft] {
        func clean(_ value: Any?) -> String? {
            guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
                  !["none", "null", "n/a"].contains(text.lowercased()) else { return nil }
            return text
        }
        var out: [DecisionDraft] = []
        for case let item as [String: Any] in items {
            guard let text = clean(item["text"]), let quote = clean(item["quote"]) else { continue }
            out.append(DecisionDraft(
                text: text, why: clean(item["why"]) ?? "", rejected: clean(item["rejected"]), quote: quote,
                validFrom: clean(item["valid_from"]).flatMap(date),
                validUntil: clean(item["valid_until"]).flatMap(date),
                supersedes: clean(item["supersedes"]),
                components: (item["components"] as? [Any])?.compactMap { clean($0) } ?? []
            ))
            if out.count == limit { break }
        }
        return out
    }

    static func date(_ text: String) -> Date? {
        if let date = try? Date(text, strategy: .iso8601) { return date }
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.timeZone = TimeZone(identifier: "UTC")
        day.dateFormat = "yyyy-MM-dd"
        return day.date(from: text)
    }
}

/// The text of a session record, each piece with how far it is trusted. A quote is believed only if it is in here.
public struct RecallEvidence: Equatable, Sendable {
    public struct Piece: Equatable, Sendable {
        public var text: String
        public var tier: TrustTier

        public init(_ text: String, _ tier: TrustTier) {
            self.text = text
            self.tier = tier
        }
    }

    public var pieces: [Piece]

    /// Sections of a call's input that heed derived from earlier model output, not from the session: a quote found
    /// there would be a decision vouching for itself.
    static let derivedSections: Set<String> = ["Known decisions", "Known component names", "Components", "Last written"]

    public init(_ pieces: [Piece] = []) { self.pieces = pieces }

    /// The evidence in a summary's inputs: other people's text (every fenced part) is third-party, the reason the work
    /// was started and your own words are `you`, and heed's git, timeline and the agent's last message are the agent's.
    public init(inputs: SummaryInputs, yourWords: [String] = []) {
        var pieces: [Piece] = yourWords.map { Piece($0, .you) }
        func add(_ prompt: Prompt?, plain: TrustTier) {
            guard let prompt else { return }
            for part in prompt.parts {
                switch part {
                case let .text(text): pieces.append(Piece(text, plain))
                case let .external(external): pieces.append(Piece(
                        external.display,
                        external.source == .note ? .you : .thirdParty
                    ))
                }
            }
        }
        add(inputs.title, plain: .you)
        add(inputs.pullRequest, plain: .agent)
        for line in inputs.timeline {
            add(line, plain: .agent)
        }
        for section in inputs.sections where !Self.derivedSections.contains(section.name) {
            add(section.body, plain: section.name == "Why it was started" ? .you : .agent)
        }
        if let git = inputs.git { pieces.append(Piece(git, .agent)) }
        if let last = inputs.lastMessage { pieces.append(Piece(last, .agent)) }
        self.pieces = pieces
    }

    /// Whitespace and case do not make a quote different; nothing else does.
    static func squash(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// The highest tier of a piece that holds `quote` word for word; nil when none does.
    public func tier(ofQuote quote: String) -> TrustTier? {
        let wanted = Self.squash(quote)
        guard wanted.count >= 8 else { return nil }
        return pieces.filter { Self.squash($0.text).contains(wanted) }.map(\.tier).max()
    }
}

/// A draft that passed heed's checks: the tier is the one the quote's source earned, not what the model said.
public struct CardCandidate: Equatable, Sendable {
    public var draft: DecisionDraft
    public var tier: TrustTier

    /// Third-party text alone never creates a card.
    public var mayCreate: Bool { tier > .thirdParty }
}

public enum CardExtraction {
    /// The drafts whose quote is in the session record, each with the tier of where the quote was found. A draft whose
    /// quote is nowhere in it is dropped: there is no evidence for it.
    public static func candidates(_ drafts: [DecisionDraft], evidence: RecallEvidence) -> [CardCandidate] {
        drafts.compactMap { draft in
            evidence.tier(ofQuote: draft.quote).map { CardCandidate(draft: draft, tier: $0) }
        }
    }

    /// What lowercase letters and digits of `text` say: how two spellings of one name or sentence compare.
    public static func key(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }

    /// A card's id: the same decision in a later summary of the same repo is the same card.
    static func id(text: String, scope: String?) -> String {
        let digest = SHA256.hash(data: Data((key(text) + "|" + (scope?.lowercased() ?? "")).utf8))
        return "card-" + digest.prefix(6).map { String(format: "%02x", $0) }.joined()
    }
}

/// A card as the view and the tools read it.
public struct RecallCard: Identifiable, Hashable, Sendable {
    public var id: String
    public var text: String
    public var why: String
    public var rejected: String?
    public var quote: String
    public var validFrom: Date
    public var validUntil: Date?
    public var supersededBy: String?
    public var components: [String]
    public var tier: TrustTier
    public var confidence: CardConfidence
    public var origin: RecallOrigin
    public var org: String
    public var session: String?
    /// How many sources back it, and how many of those are other people's text.
    public var sources: Int
    public var supportedByOthers: Int

    public var isCurrent: Bool { supersededBy == nil }

    /// The start brief carries a card only when it is settled or you said it; the rest is found by search and shown
    /// labelled.
    public var isLowTrust: Bool { !(confidence == .settled || tier == .you) }
}
