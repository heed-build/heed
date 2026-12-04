import Foundation

/// A field a list can be narrowed by, as the Filter menu offers it and `key:value` types it.
public struct FilterFacet: Hashable, Sendable, Identifiable {
    /// Lowercase, one word: what comes before the colon.
    public let key: String
    /// What the menu calls it.
    public let title: String
    public var id: String { key }

    /// What the completion list says beside the field's name: `a repository`.
    public var detail: String { FacetWords.detail(of: key) }

    public init(_ key: String, _ title: String) {
        self.key = key
        self.title = title
    }
}

/// One kept filter: a facet and the values it allows (any of them).
public struct FilterToken: Hashable, Sendable, Identifiable {
    public var facet: String
    public var values: [String]
    /// The last thing typed, with no space after it yet: its value matches by prefix, so the list narrows as you type.
    public var partial = false
    public var id: String { facet }

    public init(facet: String, values: [String], partial: Bool = false) {
        self.facet = facet
        self.values = values
        self.partial = partial
    }

    /// `repo:docs-toolkit,ingest`, a value with a space in quotes.
    public var text: String { facet + ":" + values.map(FacetQuery.quoted).joined(separator: ",") }
    /// `docs-toolkit, ingest`: what a token's chip says after the facet's name.
    public var valueText: String { values.joined(separator: ", ") }
}

/// What the `/` filter holds: free words that must all match somewhere in a row (exactly as before), phrases in
/// quotes that must match as written, and `facet:value` tokens. A facet with several values reads "any of them";
/// different facets combine with and. Only the facets a view declares are tokens; any other `word:thing` stays a
/// free word, so what matched before still does.
public struct FacetQuery: Equatable, Sendable {
    public enum Part: Equatable, Sendable {
        case word(String)
        case phrase(String)
        case token(FilterToken)
    }

    public private(set) var parts: [Part]

    public init(parts: [Part] = []) { self.parts = parts }

    public init(_ text: String, facets: [FilterFacet]) {
        let known = Set(facets.map(\.key))
        let pieces = Self.pieces(text)
        let typing = text.last.map { !$0.isWhitespace } ?? false
        var parts: [Part] = []
        for (index, raw) in pieces.enumerated() {
            let isLast = index == pieces.count - 1
            if let colon = raw.firstIndex(of: ":") {
                let key = raw[..<colon].lowercased()
                if known.contains(key) {
                    let value = String(raw[raw.index(after: colon)...])
                    let values = Self.splitValues(value)
                    guard !values.isEmpty else { continue }
                    let token = FilterToken(facet: key, values: values, partial: isLast && typing)
                    if let at = parts.firstIndex(where: { $0.token?.facet == key }), let old = parts[at].token {
                        var merged = old
                        merged.values += values
                            .filter { new in !old.values.contains { $0.lowercased() == new.lowercased() } }
                        merged.partial = merged.partial || token.partial
                        parts[at] = .token(merged)
                    } else {
                        parts.append(.token(token))
                    }
                    continue
                }
            }
            if raw.count >= 2, raw.first == "\"", raw.last == "\"" {
                let inner = String(raw.dropFirst().dropLast())
                if !inner.contains("\""), !inner.isEmpty {
                    parts.append(.phrase(inner))
                    continue
                }
            }
            parts.append(.word(raw))
        }
        self.parts = parts
    }

    public var tokens: [FilterToken] { parts.compactMap(\.token) }

    /// The free words and phrases, the way `FilterQuery` would have read them.
    public var words: [String] {
        parts.compactMap { part in
            switch part {
            case let .word(word): word
            case let .phrase(phrase): phrase
            case .token: nil
            }
        }
    }

    /// The text without its tokens: what the field shows beside the token chips.
    public var freeText: String {
        parts.compactMap { part in
            switch part {
            case let .word(word): word
            case let .phrase(phrase): "\"\(phrase)\""
            case .token: nil
            }
        }
        .joined(separator: " ")
    }

    /// The whole query as text, tokens in the order they were typed.
    public var text: String {
        parts.map { part in
            switch part {
            case let .word(word): word
            case let .phrase(phrase): "\"\(phrase)\""
            case let .token(token): token.text
            }
        }
        .joined(separator: " ")
    }

    /// What the field still holds while typing at its end, once the finished tokens show as tokens: the words, and
    /// the token being typed (`repo:` or `repo:si`), with the space after what was typed.
    public static func unfinished(_ text: String, facets: [FilterFacet]) -> String {
        let known = Set(facets.map(\.key))
        let typing = text.last.map { !$0.isWhitespace } ?? false
        let pieces = pieces(text)
        var kept: [String] = []
        for (index, raw) in pieces.enumerated() {
            let isLast = index == pieces.count - 1 && typing
            if !isLast, let colon = raw.firstIndex(of: ":"), known.contains(raw[..<colon].lowercased()),
               !splitValues(String(raw[raw.index(after: colon)...])).isEmpty { continue }
            kept.append(raw)
        }
        if !typing, !kept.isEmpty { kept.append("") }
        return kept.joined(separator: " ")
    }

    public var isEmpty: Bool { parts.isEmpty }

    public func values(of facet: String) -> [String] {
        tokens.first { $0.facet == facet }?.values ?? []
    }

    // MARK: Matching

    /// Whether `fields` hold every free word, and `row` (a row's values by facet) every token.
    public func matches(fields: [String], row: [String: [String]] = [:]) -> Bool {
        matchesWords(fields: fields) && matchesTokens(row)
    }

    public func matchesWords(fields: [String]) -> Bool {
        let wanted = words.map { $0.lowercased() }
        guard !wanted.isEmpty else { return true }
        let haystack = fields.map { $0.lowercased() }
        return wanted.allSatisfy { word in haystack.contains { $0.contains(word) } }
    }

    public func matchesTokens(_ row: [String: [String]]) -> Bool {
        tokens.allSatisfy { token in
            let have = (row[token.facet] ?? []).map { $0.lowercased() }
            return token.values.contains { value in
                let want = value.lowercased()
                return token.partial ? have.contains { $0.hasPrefix(want) } : have.contains(want)
            }
        }
    }

    // MARK: Changing

    /// The query with `value` of `facet` added, or taken off when it is there: what a click in the Filter menu does.
    public func toggling(_ facet: String, _ value: String) -> FacetQuery {
        var next = self
        if let at = next.parts.firstIndex(where: { $0.token?.facet == facet }), var token = next.parts[at].token {
            token.partial = false
            if let found = token.values.firstIndex(where: { $0.lowercased() == value.lowercased() }) {
                token.values.remove(at: found)
            } else {
                token.values.append(value)
            }
            if token.values.isEmpty { next.parts.remove(at: at) } else { next.parts[at] = .token(token) }
        } else {
            next.parts.append(.token(FilterToken(facet: facet, values: [value])))
        }
        return next
    }

    public func removing(_ facet: String) -> FacetQuery {
        var next = self
        next.parts.removeAll { $0.token?.facet == facet }
        return next
    }

    // MARK: Completion

    /// The text after `⇥`: a facet's name completed to `facet:`, or the value being typed completed from `values`
    /// (the longest start they share, else the first). Nil when there is nothing to complete.
    public static func complete(_ text: String, facets: [FilterFacet], values: (String) -> [String]) -> String? {
        guard text.last.map({ !$0.isWhitespace }) ?? false, let raw = pieces(text).last else { return nil }
        let head = String(text.dropLast(raw.count))
        if let colon = raw.firstIndex(of: ":") {
            let key = raw[..<colon].lowercased()
            guard facets.contains(where: { $0.key == key }) else { return nil }
            let value = String(raw[raw.index(after: colon)...])
            let comma = value.lastIndex(of: ",").map { value.index(after: $0) } ?? value.startIndex
            let chosen = String(value[..<comma])
            let typed = unquote(String(value[comma...]))
            let taken = Set(splitValues(chosen).map { $0.lowercased() })
            let options = values(key).filter {
                !taken.contains($0.lowercased()) && $0.lowercased().hasPrefix(typed.lowercased())
            }
            guard let first = options.first else { return nil }
            var pick = first
            if options.count > 1 {
                let common = options.dropFirst().reduce(first) { sharedPrefix($0, $1) }
                if common.count > typed.count { pick = common }
            }
            return head + key + ":" + chosen + (pick == first ? quoted(first) : pick)
        }
        let typed = raw.lowercased()
        guard let facet = facets.first(where: { $0.key.hasPrefix(typed) && $0.key != typed }) else { return nil }
        return head + facet.key + ":"
    }

    private static func sharedPrefix(_ a: String, _ b: String) -> String {
        var out = ""
        for (x, y) in zip(a, b) {
            guard x.lowercased() == y.lowercased() else { break }
            out.append(x)
        }
        return out
    }

    // MARK: Reading text

    /// `"a b"` when the value has a space, comma or quote; else as it is.
    static func quoted(_ value: String) -> String {
        value.contains { $0.isWhitespace || $0 == "," || $0 == "\"" } ? "\"" + value.replacingOccurrences(
            of: "\"",
            with: ""
        ) + "\"" : value
    }

    private static func unquote(_ value: String) -> String {
        value.filter { $0 != "\"" }
    }

    /// The text cut at spaces outside quotes. An unpaired quote is an ordinary character.
    static func pieces(_ text: String) -> [String] {
        let chars = Array(text)
        let quotes = chars.indices.filter { chars[$0] == "\"" }
        let literal = quotes.count % 2 == 1 ? quotes.last : nil
        var out: [String] = []
        var buffer = ""
        var inQuote = false
        for (index, char) in chars.enumerated() {
            if char == "\"", index != literal {
                inQuote.toggle()
                buffer.append(char)
            } else if char.isWhitespace, !inQuote {
                if !buffer.isEmpty { out.append(buffer) }
                buffer = ""
            } else {
                buffer.append(char)
            }
        }
        if !buffer.isEmpty { out.append(buffer) }
        return out
    }

    /// `a,"b c",d`: the values, unquoted.
    static func splitValues(_ text: String) -> [String] {
        var out: [String] = []
        var buffer = ""
        var inQuote = false
        for char in text {
            if char == "\"" {
                inQuote.toggle()
            } else if char == ",", !inQuote {
                if !buffer.isEmpty { out.append(buffer) }
                buffer = ""
            } else {
                buffer.append(char)
            }
        }
        if !buffer.isEmpty { out.append(buffer) }
        return out
    }
}

extension FacetQuery.Part {
    var token: FilterToken? {
        if case let .token(token) = self { token } else { nil }
    }
}

/// How many rows hold each value of a facet: what the Filter menu and the completion list beside a value.
public enum FacetCounts {
    /// Most rows first, then by name. A row with several values counts once for each.
    public static func values(_ rows: [[String: [String]]], facet: String) -> [(value: String, count: Int)] {
        var counts: [String: Int] = [:]
        var names: [String: String] = [:]
        for row in rows {
            for value in Set(row[facet] ?? []) where !value.isEmpty {
                counts[value.lowercased(), default: 0] += 1
                names[value.lowercased()] = names[value.lowercased()] ?? value
            }
        }
        return counts.map { (names[$0.key] ?? $0.key, $0.value) }
            .sorted {
                $0.count != $1.count ? $0.count > $1.count : $0.value.localizedCompare($1.value) == .orderedAscending
            }
    }
}
