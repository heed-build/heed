import Foundation

/// One line of Settings › Keys › Bindings: a command, the keys that run it and where they apply.
public struct BindingRow: Equatable, Identifiable, Sendable {
    public var id: String
    /// The command's name (`pilot.green`); empty for a binding config.toml has that heed could not keep.
    public var command: String
    /// What the command does, from the command list.
    public var summary: String
    /// The keys as caps read (`z g`, `⌃w v`).
    public var keys: String
    /// A mode (`normal`, `visual`) or a view's scope (`sessions`).
    public var scope: String
    /// config.toml rebinds or adds it.
    public var changed: Bool
    /// Why a binding config.toml has cannot work (it would shadow another, or names no command); nil when it works.
    public var conflict: String?
}

/// Every binding as it stands, for the Keys page's table: the modes' and the views' keymaps with what config.toml
/// changed marked, and the entries heed could not keep listed as conflicts.
public enum BindingsTable {
    public static func rows(
        keymaps: [Mode: Keymap], scoped: [String: Keymap], overrides: [Mode: [(String, String)]],
        scopedOverrides: [String: [(String, String)]], problems: [Keymaps.Problem]
    ) -> [BindingRow] {
        var rows: [BindingRow] = []
        func changed(_ keys: [KeyStroke], _ command: String, in given: [(String, String)]) -> Bool {
            given.contains { notation, line in
                (try? KeyNotation.parse(notation)) == keys && Commands.current(line) == command
            }
        }
        for mode in Mode.allCases {
            for binding in keymaps[mode]?.bindings ?? [] {
                rows.append(row(
                    binding, scope: mode.rawValue,
                    changed: changed(binding.keys, binding.command, in: overrides[mode] ?? [])
                ))
            }
        }
        for scope in scoped.keys.sorted() {
            for binding in scoped[scope]?.bindings ?? [] {
                rows.append(row(
                    binding, scope: scope,
                    changed: changed(binding.keys, binding.command, in: scopedOverrides[scope] ?? [])
                ))
            }
        }
        for (index, problem) in problems.enumerated() {
            rows.append(BindingRow(
                id: "problem:\(index)", command: "", summary: problem.message, keys: KeyCapText.of(problem.keys),
                scope: scope(of: problem), changed: true, conflict: problem.message
            ))
        }
        return rows
    }

    private static func row(
        _ binding: (keys: [KeyStroke], command: String),
        scope: String,
        changed: Bool
    ) -> BindingRow {
        let name = CommandInvocation(parsing: binding.command).name
        return BindingRow(
            id: "\(scope):\(KeyNotation.format(binding.keys))", command: binding.command,
            summary: Commands.spec(name)?.summary ?? "", keys: KeyCapText.of(binding.keys), scope: scope,
            changed: changed, conflict: nil
        )
    }

    /// A refused entry's scope: the view named in its message (`[keys.sessions]`), else its mode.
    private static func scope(of problem: Keymaps.Problem) -> String {
        guard let start = problem.message.range(of: "[keys."),
              let end = problem.message[start.upperBound...].firstIndex(of: "]")
        else { return problem.mode.rawValue }
        return String(problem.message[start.upperBound ..< end])
    }

    /// The scopes the rows have, modes first (in mode order), then views by name.
    public static func scopes(_ rows: [BindingRow]) -> [String] {
        let modes = Mode.allCases.map(\.rawValue)
        let present = Set(rows.map(\.scope))
        return modes.filter(present.contains) + present.subtracting(modes).sorted()
    }

    /// The rows a filter keeps: every word of `text` in the command's name, its summary or its keys; one `scope`;
    /// `modifiedOnly` the rows config.toml changed.
    public static func filter(_ rows: [BindingRow], text: String, scope: String? = nil, modifiedOnly: Bool = false)
        -> [BindingRow]
    {
        let words = text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        return rows.filter { row in
            if let scope, row.scope != scope { return false }
            if modifiedOnly, !row.changed { return false }
            let haystack = (row.command + " " + row.summary + " " + row.keys + " " + row.scope).lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    /// `6 of 212`.
    public static func count(shown: Int, of total: Int) -> String { "\(shown) of \(total)" }
}
