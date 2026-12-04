import Foundation

/// What a filter field offers while it is typed in (design/calm, "Filter control"): the fields of the view first,
/// then the values that exist in it with how many rows hold each. One engine, whichever list asks; each list
/// supplies its own fields and its own value provider through a `FilterSchema`.
public struct FilterSchema {
    public var facets: [FilterFacet]
    /// The values of one field and how many rows hold each, as the view shows them now.
    public var values: (String) -> [(value: String, count: Int)]
    /// What was picked before, newest first, as `field:value`. It ranks suggestions; it never adds any.
    public var recent: [String]

    public init(
        facets: [FilterFacet],
        recent: [String] = [],
        values: @escaping (String) -> [(value: String, count: Int)]
    ) {
        self.facets = facets
        self.recent = recent
        self.values = values
    }
}

/// One line of the completion list.
public struct FilterSuggestion: Hashable, Identifiable {
    public enum Kind: Hashable { case field, value }

    public let kind: Kind
    public let facet: String
    /// What the line says: `repo:` for a field, the value for a value.
    public let title: String
    /// Quiet text after the title: what a field is, or nothing.
    public let detail: String
    /// Rows holding a value; nil for a field.
    public let count: Int?
    /// What replaces the word being typed when this line is accepted.
    public let insertion: String
    public var id: String { kind == .field ? "field:" + facet : "value:" + insertion }
}

/// The list under the field: a heading (`Fields`, or the name of the field whose values follow) and its lines.
public struct FilterSuggestions: Equatable {
    public let heading: String
    public let items: [FilterSuggestion]
}

public enum FilterCompletion {
    /// The most lines the list shows.
    public static let limit = 8

    /// What to offer for `text`, or nil when nothing fits (the words typed so far are just words).
    public static func suggestions(_ text: String, schema: FilterSchema) -> FilterSuggestions? {
        let typingWord = text.last.map { !$0.isWhitespace } ?? false
        guard typingWord, let raw = FacetQuery.pieces(text).last else { return fields(
            typed: "",
            schema: schema,
            text: text
        ) }
        if let colon = raw.firstIndex(of: ":") {
            let key = raw[..<colon].lowercased()
            guard let facet = schema.facets.first(where: { $0.key == key }) else { return nil }
            return values(of: facet, raw: raw, colon: colon, schema: schema)
        }
        return fields(typed: raw.lowercased(), schema: schema, text: text)
    }

    /// `text` with the word being typed replaced by what `suggestion` inserts.
    public static func accepting(_ suggestion: FilterSuggestion, in text: String) -> String {
        let typingWord = text.last.map { !$0.isWhitespace } ?? false
        guard typingWord, let raw = FacetQuery.pieces(text).last else { return text + suggestion.insertion }
        return String(text.dropLast(raw.count)) + suggestion.insertion
    }

    /// `text` without its last token, when the text ends in one and a space: what ⌫ does in an empty word. Nil when
    /// ⌫ should edit the text as it is.
    public static func removingLastToken(_ text: String, facets: [FilterFacet]) -> String? {
        guard text.last?.isWhitespace == true, let raw = FacetQuery.pieces(text).last,
              let colon = raw.firstIndex(of: ":"),
              facets.contains(where: { $0.key == raw[..<colon].lowercased() }),
              raw.index(after: colon) < raw.endIndex
        else { return nil }
        guard let range = text.range(of: raw, options: .backwards) else { return nil }
        return String(text[..<range.lowerBound])
    }

    /// A pick remembered for ranking: `field:value`, newest first, no repeats, bounded.
    public static func remembering(_ pick: String, in recent: [String], bound: Int = 40) -> [String] {
        let lowered = pick.lowercased()
        return Array(([lowered] + recent.filter { $0 != lowered }).prefix(bound))
    }

    // MARK: Fields

    private static func fields(typed: String, schema: FilterSchema, text: String) -> FilterSuggestions? {
        let used = Set(FacetQuery(text, facets: schema.facets).tokens.map(\.facet))
        var ranked: [(rank: [Int], item: FilterSuggestion)] = []
        for (order, facet) in schema.facets.enumerated() where !used.contains(facet.key) {
            let tier: Int
            if typed.isEmpty || facet.key.hasPrefix(typed) {
                tier = 0
            } else if facet.title.lowercased().hasPrefix(typed) || facet.key.contains(typed) {
                tier = 1
            } else {
                continue
            }
            let item = FilterSuggestion(
                kind: .field, facet: facet.key, title: facet.key + ":", detail: facet.detail, count: nil,
                insertion: facet.key + ":"
            )
            ranked.append(([tier, recency(of: facet.key, in: schema.recent), order], item))
        }
        // A value typed without its field (`stal`) is offered as the token it would make.
        if typed.count >= 2 {
            var shortcuts: [(rank: [Int], item: FilterSuggestion)] = []
            for facet in schema.facets where !used.contains(facet.key) {
                for option in schema.values(facet.key) where option.value.lowercased().hasPrefix(typed) {
                    let item = FilterSuggestion(
                        kind: .value, facet: facet.key, title: option.value, detail: facet.key, count: option.count,
                        insertion: facet.key + ":" + FacetQuery.quoted(option.value) + " "
                    )
                    shortcuts.append((
                        [
                            2,
                            recency(of: facet.key + ":" + option.value.lowercased(), in: schema.recent, exact: true),
                            -option.count,
                        ],
                        item
                    ))
                }
            }
            ranked += pairs(shortcuts).prefix(3)
        }
        let items = ordered(ranked)
        guard !items.isEmpty else { return nil }
        return FilterSuggestions(heading: "Fields", items: Array(items.prefix(limit)))
    }

    // MARK: Values

    private static func values(
        of facet: FilterFacet, raw: String, colon: String.Index, schema: FilterSchema
    ) -> FilterSuggestions? {
        let value = String(raw[raw.index(after: colon)...])
        let comma = value.lastIndex(of: ",").map { value.index(after: $0) } ?? value.startIndex
        let chosen = String(value[..<comma])
        let typed = value[comma...].filter { $0 != "\"" }.lowercased()
        let taken = Set(FacetQuery.splitValues(chosen).map { $0.lowercased() })
        var ranked: [(rank: [Int], item: FilterSuggestion)] = []
        for option in schema.values(facet.key) where !taken.contains(option.value.lowercased()) {
            let name = option.value.lowercased()
            let tier: Int
            if typed.isEmpty || name.hasPrefix(typed) {
                tier = 0
            } else if name.contains(typed) {
                tier = 1
            } else {
                continue
            }
            let item = FilterSuggestion(
                kind: .value, facet: facet.key, title: option.value, detail: "", count: option.count,
                insertion: facet.key + ":" + chosen + FacetQuery.quoted(option.value) + " "
            )
            ranked.append((
                [tier, recency(of: facet.key + ":" + name, in: schema.recent, exact: true), -option.count],
                item
            ))
        }
        let items = ordered(ranked)
        guard !items.isEmpty else { return nil }
        return FilterSuggestions(heading: facet.title, items: Array(items.prefix(limit)))
    }

    /// By rank, then by name, so equal ranks never swap between calls.
    private static func pairs(
        _ ranked: [(rank: [Int], item: FilterSuggestion)]
    ) -> [(rank: [Int], item: FilterSuggestion)] {
        ranked.sorted {
            $0.rank == $1.rank
                ? $0.item.title.localizedCompare($1.item.title) == .orderedAscending
                : $0.rank.lexicographicallyPrecedes($1.rank)
        }
    }

    private static func ordered(_ ranked: [(rank: [Int], item: FilterSuggestion)]) -> [FilterSuggestion] {
        pairs(ranked).map(\.item)
    }

    /// How recently a field (or `field:value`) was picked: its place in the list, or past the end.
    private static func recency(of key: String, in recent: [String], exact: Bool = false) -> Int {
        let found = recent.firstIndex { exact ? $0 == key : $0.hasPrefix(key + ":") }
        return found ?? Int.max
    }
}
