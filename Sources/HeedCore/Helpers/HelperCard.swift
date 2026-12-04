import Foundation

/// The helpers the right rail's one card lists, a row each. New ones slot in below with the same shape.
public enum SideHelper: String, Hashable, Sendable, CaseIterable, Codable {
    case secondOpinions = "second-opinions"
    case looseEnds = "loose-ends"

    public var name: String {
        switch self {
        case .secondOpinions: "Second opinions"
        case .looseEnds: "Loose ends"
        }
    }

    /// The command that opens its pane.
    public var command: String {
        switch self {
        case .secondOpinions: "panel.ask"
        case .looseEnds: "helpers.loose"
        }
    }
}

/// One row of the Helpers card: a name, a count, one button. No sentences: the detail waits in the pane.
public struct HelperRow: Identifiable, Hashable, Sendable {
    public struct Face: Hashable, Sendable {
        public var id: String
        public var name: String

        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }
    }

    public var id: SideHelper
    /// How many (loose ends open, concerns raised); nil when there is nothing to count yet.
    public var count: Int?
    /// One quiet line under the name, such as `2 are over a week old`.
    public var note: String?
    public var button: String
    /// A helper is reading right now: the button waits.
    public var working: Bool
    /// The personas who may look, as small tiles.
    public var faces: [Face]
}

/// What the card shows for a session.
public enum HelperCard {
    /// What the persona panel knows, as the second-opinions row needs it.
    public struct Opinions: Hashable, Sendable {
        public var faces: [HelperRow.Face]
        /// A look is under way.
        public var reading: Bool
        /// The last look's concerns; nil while there is no verdict.
        public var concerns: Int?
        /// Why a look is offered now (a milestone's title), a few words; nil when nothing is.
        public var offer: String?

        public init(faces: [HelperRow.Face], reading: Bool = false, concerns: Int? = nil, offer: String? = nil) {
            self.faces = faces
            self.reading = reading
            self.concerns = concerns
            self.offer = offer
        }
    }

    /// The rows: second opinions when personas may look, loose ends when something is left. A helper you said never
    /// to show here is left out. Empty means no card.
    public static func rows(
        looseEnds: [SideLooseEnd], opinions: Opinions?, hidden: Set<SideHelper>, now: Date
    ) -> [HelperRow] {
        var rows: [HelperRow] = []
        if let opinions, !opinions.faces.isEmpty, !hidden.contains(.secondOpinions) {
            let has = opinions.concerns != nil
            rows.append(HelperRow(
                id: .secondOpinions, count: opinions.concerns.flatMap { $0 > 0 ? $0 : nil },
                note: has ? (opinions.concerns == 0 ? "everyone is happy" : nil) : opinions.offer,
                button: has ? "Open" : "Ask", working: opinions.reading, faces: opinions.faces
            ))
        }
        if !looseEnds.isEmpty, !hidden.contains(.looseEnds) {
            let old = SideLooseEnds.overAWeek(looseEnds, now: now)
            rows.append(HelperRow(
                id: .looseEnds, count: looseEnds.count,
                note: old == 0 ? nil : old == looseEnds.count && old > 1 ? "all over a week old"
                    : "\(old) \(old == 1 ? "is" : "are") over a week old",
                button: "Tackle", working: false, faces: []
            ))
        }
        return rows
    }

    /// The `⋯` menu's entries: never here for each helper shown, and bringing back the ones that were hidden.
    public static func menu(shown: [SideHelper], hidden: Set<SideHelper>) -> [MenuLine] {
        shown.map { .never($0) } + SideHelper.allCases.filter(hidden.contains).map { .bringBack($0) }
    }

    public enum MenuLine: Hashable, Sendable {
        case never(SideHelper)
        case bringBack(SideHelper)

        public var title: String {
            switch self {
            case let .never(helper): "Never here: \(helper.name)"
            case let .bringBack(helper): "Show \(helper.name) again"
            }
        }

        /// The command and its argument.
        public var command: (name: String, argument: String) {
            switch self {
            case let .never(helper): ("helpers.never", helper.rawValue)
            case let .bringBack(helper): ("helpers.back", helper.rawValue)
            }
        }
    }
}
