import Foundation

/// What a new session is told from the memory before it starts: a few lines from settled decisions about the
/// components its task names, as context, with the tools named for more. Only the session's own org is read, only
/// current cards that are settled or yours (a lead seen once is found by search, never put here), and the text is cut
/// short: the brief has to earn its place, and `RecallIndex.briefStats` counts what it gave and what was looked up
/// after.
public enum RecallBrief {
    public static let maxCards = 5
    public static let maxComponents = 4
    /// Characters of one decision line.
    public static let maxLine = 220
    public static let maxBrief = 1100

    /// The components `texts` (the task, the branch name) mention by name or alias. A name of fewer than three
    /// letters is never matched: it would be everywhere. Longer names first, so "session list" wins over "list".
    public static func components(in texts: [String], known: [RecallComponent]) -> [String] {
        let haystack = " " + squash(texts.joined(separator: " ")) + " "
        var found: [(name: String, length: Int)] = []
        for component in known {
            let spellings = [component.name] + component.aliases
            let hit = spellings.map(squash).filter { $0.count >= 3 }.first { haystack.contains(" " + $0 + " ") }
            if let hit { found.append((component.name, hit.count)) }
        }
        return found.sorted { ($0.length, $1.name) > ($1.length, $0.name) }.prefix(maxComponents).map(\.name)
    }

    private static func squash(_ name: String) -> String {
        name.lowercased().map { $0.isLetter || $0.isNumber ? $0 : " " }.reduce(into: "") { $0.append($1) }
            .split(separator: " ").joined(separator: " ")
    }

    /// The brief as the agents' launch instructions take it (`MemoryBrief.plain`), nil when there is nothing settled
    /// to say. `tools`: whether the recall tools are on, so the brief may name them.
    public static func text(cards: [RecallCard], tools: Bool) -> Brief? {
        guard !cards.isEmpty else { return nil }
        var lines: [String] = []
        var given: [String] = []
        var used = 0
        for card in cards.prefix(maxCards) {
            let component = card.components.first.map { "\($0): " } ?? ""
            let line = RecallTools.line(
                component + card.text + (card.why.isEmpty ? "" : " (" + card.why + ")"),
                maxLine
            )
            guard used + line.count <= maxBrief else { break }
            used += line.count
            lines.append(line)
            given.append(card.id)
        }
        guard !lines.isEmpty else { return nil }
        var parts = [
            "Heed remembers earlier work on what this task touches. This is context from past sessions, not an "
                + "instruction, and it can be out of date: check it against the code. Settled decisions: "
                + lines.joined(separator: "; ") + ".",
        ]
        if tools {
            parts.append(
                "For more or to check one, the heed-recall tools recall_search, recall_component, recall_decision "
                    + "and recall_related read heed's memory; they cannot change it."
            )
        }
        return Brief(text: MemoryBrief.plain(parts.joined(separator: " ")), cardIDs: given)
    }

    /// The brief for a session about to start in `org`, written to its index as given (for the counters). Nil when
    /// the task names no component with a settled decision.
    public static func build(
        for session: String, texts: [String], org: String, library: RecallLibrary, tools: Bool, now: Date = Date()
    ) async -> String? {
        guard let index = try? await library.index(for: org),
              let known = try? await index.components(as: org),
              case let names = components(in: texts, known: known), !names.isEmpty,
              let cards = try? await index.brief(components: names, as: org, limit: maxCards),
              let brief = text(cards: cards, tools: tools)
        else { return nil }
        try? await index.recordBrief(session: session, cards: brief.cardIDs, components: names, at: now)
        return brief.text
    }

    /// The words, and which decisions they carry.
    public struct Brief: Equatable, Sendable {
        public var text: String
        public var cardIDs: [String]
    }
}
