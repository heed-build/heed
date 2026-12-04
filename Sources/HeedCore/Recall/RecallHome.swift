import Foundation

/// One line of a Recall list: a decision, a loose end, a change this week, or a "how you work" note. The lists are
/// built from the Recall query API, so every row has already passed the org and origin filter.
public struct RecallRow: Identifiable, Hashable, Sendable {
    public enum Tone: Hashable, Sendable { case plain, warn }

    public var id: String
    public var title: String
    /// The quiet line under the title: "redirect resolver · from "Fix broken anchors" · follow-up".
    public var line: String
    /// Right-aligned: an age ("41 d"), a date.
    public var trailing: String
    public var tone: Tone
    public var card: RecallCard?
    public var end: NeverTackled?
    public var note: Note?
    /// Another org's public fact: the row says whose.
    public var org: String?

    public init(
        id: String, title: String, line: String, trailing: String, tone: Tone = .plain, card: RecallCard? = nil,
        end: NeverTackled? = nil, note: Note? = nil, org: String? = nil
    ) {
        self.id = id
        self.title = title
        self.line = line
        self.trailing = trailing
        self.tone = tone
        self.card = card
        self.end = end
        self.note = note
        self.org = org
    }
}

/// What changed in the last week.
public struct RecallChange: Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable { case new, superseded }

    public var card: RecallCard
    public var kind: Kind
}

/// The Recall view's home and lists for one scope, read in one go.
public struct RecallHome: Sendable {
    public var org: String
    public var sessions: Int
    /// Every standing decision the scope reaches (this org's, plus other orgs' public ones when "Only <org>" is off).
    public var standing: [RecallCard]
    public var components: [RecallComponent]
    public var changed: [RecallChange]
    public var revisit: [RecallRow]
    public var neverTackled: [NeverTackled]
    /// The other orgs with public facts, for "Plus public facts from ...".
    public var publicFrom: [String]

    public static let revisitDays = 90
    public static let changeDays = 7

    /// Reads everything the view shows on its home, its lists and its lenses.
    public static func load(
        scope: RecallAskScope,
        library: RecallLibrary,
        now: Date = Date()
    ) async throws -> RecallHome {
        let index = try await library.index(for: scope.org)
        var standing = try await index.cards(as: scope.org, limit: 1000)
        var all = try await index.cards(as: scope.org, includeSuperseded: true, limit: 2000)
        if !scope.onlyOrg {
            for other in await library.reachable(caller: scope.org, everywhere: true) where other != scope.org {
                guard let foreign = try? await library.index(for: other) else { continue }
                // The foreign index answers `as: scope.org`, so only its public-origin cards come back.
                await standing += (try? foreign.cards(as: scope.org, limit: 1000)) ?? []
                await all += (try? foreign.cards(as: scope.org, includeSuperseded: true, limit: 2000)) ?? []
            }
        }
        let components = try await index.components(as: scope.org)
        let ends = try await index.neverTackled(as: scope.org, now: now)
        let cutoff = now.addingTimeInterval(-Double(changeDays) * 86400)
        var changed: [RecallChange] = []
        for card in all {
            if card.supersededBy != nil, let until = card.validUntil, until >= cutoff {
                changed.append(RecallChange(card: card, kind: .superseded))
            } else if card.validFrom >= cutoff, card.supersededBy == nil {
                changed.append(RecallChange(card: card, kind: .new))
            }
        }
        changed.sort { $0.card.validFrom > $1.card.validFrom }
        return try await RecallHome(
            org: scope.org, sessions: index.sessionCount(), standing: standing, components: components,
            changed: changed, revisit: revisit(
                standing: standing, components: components, ends: ends, caller: scope.org, now: now
            ),
            neverTackled: ends, publicFrom: library.publicOrgs(for: scope.org)
        )
    }

    /// Worth revisiting: a standing decision older than 90 days in a component nobody has touched for as long, and a
    /// loose end open for as long. The oldest first.
    static func revisit(
        standing: [RecallCard], components: [RecallComponent], ends: [NeverTackled], caller: String, now: Date
    ) -> [RecallRow] {
        let limit = now.addingTimeInterval(-Double(revisitDays) * 86400)
        let touched = Dictionary(components.map { ($0.id, $0.lastAt) }) { first, _ in first }
        var rows: [(age: Int, row: RecallRow)] = []
        for card in standing where card.validFrom < limit {
            let last = card.components.compactMap { touched[CardExtraction.key($0)] ?? nil }.max()
            if let last, last >= limit { continue }
            let age = Int(now.timeIntervalSince(card.validFrom) / 86400)
            rows.append((age, RecallRow(
                id: card.id, title: card.text,
                line: ([card.components.first] + ["standing since \(RecallDay.text(card.validFrom))"])
                    .compactMap(\.self).joined(separator: " · "),
                trailing: "\(age) d", tone: .plain, card: card, org: card.org == caller ? nil : card.org
            )))
        }
        for tackled in ends where tackled.days >= revisitDays {
            rows.append((tackled.days, row(tackled)))
        }
        return rows.sorted { ($1.age, $0.row.id) < ($0.age, $1.row.id) }.map(\.row)
    }

    /// A loose end as a row: the oldest are amber.
    public static func row(_ tackled: NeverTackled) -> RecallRow {
        let end = tackled.end
        let kind = switch end.kind {
        case .followUp: "follow-up"
        case .reviewThread: "review thread" + (end.pull.map { " on \($0)" } ?? "")
        case .laterNote: "\"I will do that later\""
        }
        return RecallRow(
            id: end.id, title: end.text,
            line: ([end.components.first] + [kind]).compactMap(\.self).joined(separator: " · "),
            trailing: "\(tackled.days) d", tone: tackled.days >= 21 ? .warn : .plain, card: nil, end: tackled
        )
    }

    // MARK: Lists

    /// The decisions, newest first. A card of another org says whose it is.
    public func decisionRows(scope: RecallAskScope) -> [RecallRow] {
        standing.sorted { $0.validFrom > $1.validFrom }.map { card in
            RecallRow(
                id: card.id, title: card.text,
                line: ([card.components.first] + [card.confidence == .settled ? "settled" : "seen once"])
                    .compactMap(\.self).joined(separator: " · "),
                trailing: RecallDay.text(card.validFrom), tone: .plain, card: card,
                org: card.org == scope.org ? nil : card.org
            )
        }
    }

    public var neverTackledRows: [RecallRow] { neverTackled.map(Self.row) }

    public var changedRows: [RecallRow] {
        changed.map { change in
            RecallRow(
                id: change.card.id, title: change.card.text,
                line: ([change.card.components.first] + [change.kind == .new ? "new" : "replaced"])
                    .compactMap(\.self).joined(separator: " · "),
                trailing: RecallDay
                    .text(change.kind == .new ? change.card.validFrom : change.card.validUntil ?? change.card
                        .validFrom),
                tone: .plain, card: change.card
            )
        }
    }

    /// "Remember when": a settled decision from 1 to 12 months ago that still stands, a different one for each `offset`
    /// and the same one all day. Nil when there is none.
    public func rememberWhen(now: Date = Date(), offset: Int = 0) -> RecallCard? {
        let from = now.addingTimeInterval(-365 * 86400), to = now.addingTimeInterval(-30 * 86400)
        let pool = standing.filter { $0.validFrom >= from && $0.validFrom <= to }
            .sorted { ($0.confidence == .settled ? 0 : 1, $0.id) < ($1.confidence == .settled ? 0 : 1, $1.id) }
        guard !pool.isEmpty else { return nil }
        let day = Int(now.timeIntervalSince1970 / 86400)
        return pool[(day + offset) % pool.count]
    }

    /// The components by how much happens there: sessions and merged PRs, most first.
    public var constellation: [RecallComponent] {
        components.sorted { ($0.sessions + $0.pulls, $1.name) > ($1.sessions + $1.pulls, $0.name) }
    }

    public var changedSummary: String {
        let new = changed.count(where: { $0.kind == .new }), replaced = changed.count - new
        return "\(new) new decision\(new == 1 ? "" : "s"), \(replaced) superseded"
    }
}

/// A component's page: its decisions (replaced ones last), what is open in it, and the components that share decisions
/// with it.
public struct RecallComponentPage: Sendable {
    public var component: RecallComponent
    public var current: [RecallCard]
    public var replaced: [RecallCard]
    public var open: [NeverTackled]
    public var worksWith: [String]

    public static func load(
        _ name: String,
        scope: RecallAskScope,
        library: RecallLibrary,
        now: Date = Date()
    ) async throws
        -> RecallComponentPage?
    {
        let index = try await library.index(for: scope.org)
        let key = CardExtraction.key(name)
        guard let component = try await index.components(as: scope.org, all: true).first(where: {
            $0.id == key || $0.aliases.contains { CardExtraction.key($0) == key }
        }) else { return nil }
        let cards = try await index.cards(
            component: component.name, as: scope.org, includeSuperseded: true, limit: 200
        )
        let ends = try await index.neverTackled(as: scope.org, now: now).filter { tackled in
            tackled.end.components.contains { CardExtraction.key($0) == component.id }
        }
        var others: [String: Int] = [:]
        for card in cards {
            for other in card.components where CardExtraction.key(other) != component.id {
                others[other, default: 0] += 1
            }
        }
        return RecallComponentPage(
            component: component, current: cards.filter(\.isCurrent), replaced: cards.filter { !$0.isCurrent },
            open: ends, worksWith: others.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
        )
    }
}
