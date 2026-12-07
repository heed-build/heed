import Foundation

/// One button of an actions dock: a glyph, a label, the named command it runs. Every action is a command, so it has a
/// key (the view reads it from the keymap); the dock never invents one.
public struct DockAction: Identifiable, Hashable, Sendable {
    public var id: String { command + (arguments.isEmpty ? "" : " " + arguments.joined(separator: " ")) }
    public var label: String
    /// An SF Symbol name.
    public var glyph: String
    /// The command's name in `Commands.all`.
    public var command: String
    public var arguments: [String]
    /// Why it cannot run now. The button keeps its fill and its label, wears a lock in place of its glyph and says
    /// this in its tooltip; it is never dimmed.
    public var locked: String?
    /// What its tooltip says besides the command (an offer, a verdict's count); nil: the command's own.
    public var help: String?
    /// It cannot be undone or it removes something: laid out in its own row under a hairline, in red, never first.
    public var destructive: Bool
    /// The keymap scope its key is read from (`browse`, `repos`), when the command's key is that view's own; nil:
    /// the global one.
    public var scope: String?

    public init(
        _ label: String, glyph: String, command: String, arguments: [String] = [], locked: String? = nil,
        help: String? = nil, destructive: Bool = false, scope: String? = nil
    ) {
        self.label = label
        self.glyph = glyph
        self.command = command
        self.arguments = arguments
        self.locked = locked
        self.help = help
        self.destructive = destructive
        self.scope = scope
    }

    public var isLocked: Bool { locked != nil }
}

/// What the tab flush to the dock's top right says: the object's id and its live state, with the mark that goes
/// before them.
public struct DockTab: Equatable, Sendable {
    public enum Mark: Equatable, Sendable {
        /// The working glyph (the app draws the current one).
        case working
        /// A lit dot, static: amber when it is blocked on you, violet when it asks, red when it failed.
        case lit(Tone)
        case none
    }

    public enum Tone: String, Equatable, Sendable { case block, ask, fail }

    public var text: String
    public var mark: Mark
    /// What the tab's tooltip adds (the state's reason, how many subagents).
    public var detail: String?

    public init(text: String, mark: Mark = .none, detail: String? = nil) {
        self.text = text
        self.mark = mark
        self.detail = detail
    }

    /// `pa · working`, `pa · needs you`: the id, then the state in words.
    public static func of(id: String?, state: AgentState, detail: String? = nil) -> DockTab {
        let word: String
        let mark: Mark
        switch state {
        case .working: (word, mark) = ("working", .working)
        case .blocked: (word, mark) = ("needs you", .lit(.block))
        case .asking: (word, mark) = ("needs you", .lit(.ask))
        default: (word, mark) = (state.rawValue, .none)
        }
        return DockTab(text: [id, word].compactMap(\.self).joined(separator: " · "), mark: mark, detail: detail)
    }
}

/// A collapsible chip under the tab line: what it counts and which list it opens inside the dock.
public struct DockChip: Identifiable, Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        /// Green dot.
        case ports
        /// Amber dot.
        case looseEnds
    }

    public var kind: Kind
    public var count: Int
    public var id: String { kind.rawValue }

    public var title: String {
        switch kind {
        case .ports: "\(count) \(count == 1 ? "port" : "ports")"
        case .looseEnds: "\(count) loose \(count == 1 ? "end" : "ends")"
        }
    }

    public init(_ kind: Kind, count: Int) {
        self.kind = kind
        self.count = count
    }
}

/// How an actions dock lays itself out. Pure: the view draws what this says. Boards review3 (section 4), review4 (the
/// Sessions dock), review5 (the tab).
public enum ActionsDockLayout {
    public static let radius: Double = 16
    public static let padding: Double = 12
    public static let gap: Double = 8
    public static let buttonHeight: Double = 30
    public static let inputHeight: Double = 32
    public static let tabHeight: Double = 24
    /// The body's height unless it holds a list.
    public static let maxHeight: Double = 168
    /// What a dock with a list grows to; the list scrolls inside.
    public static let maxGrownHeight: Double = 260

    /// Buttons in a row for `count` buttons: up to 3 in one row, 4 as 2 by 2, 5 or 6 as 3 by 2.
    public static func columns(for count: Int) -> Int {
        switch count {
        case ..<1: 0
        case 1 ... 3: count
        case 4: 2
        default: 3
        }
    }

    /// Whether a button in a row of `count` draws its glyph: three across are about 120 pt each, and the label needs
    /// the room (boards review3, "Every page that has one").
    public static func glyphs(inRow count: Int) -> Bool { count < 3 }

    /// The buttons in rows of equal width, and the destructive ones under a hairline. A destructive action is never
    /// first: with nothing else to act on it is laid out as an ordinary row, with no hairline over it.
    public struct Plan: Equatable, Sendable {
        public var rows: [[DockAction]]
        public var destructive: [DockAction]
        public var hairline: Bool

        public var count: Int { rows.reduce(0) { $0 + $1.count } + destructive.count }
    }

    public static func plan(_ actions: [DockAction]) -> Plan {
        let normal = actions.filter { !$0.destructive }
        let destructive = actions.filter(\.destructive)
        if normal.isEmpty {
            return Plan(rows: chunk(destructive, columns(for: destructive.count)), destructive: [], hairline: false)
        }
        return Plan(
            rows: chunk(normal, columns(for: normal.count)),
            destructive: destructive,
            hairline: !destructive.isEmpty
        )
    }

    private static func chunk(_ actions: [DockAction], _ columns: Int) -> [[DockAction]] {
        guard columns > 0 else { return [] }
        return stride(from: 0, to: actions.count, by: columns).map { Array(actions[$0 ..< min(
            $0 + columns,
            actions.count
        )]) }
    }

    /// The body's height with no list open: the optional input, the button rows, the destructive row under its
    /// hairline, the padding, and `lines` more (the chips under the tab line), clamped to `maxHeight`.
    public static func height(plan: Plan, input: Bool, extra: Double = 0) -> Double {
        var parts: [Double] = []
        if input { parts.append(inputHeight) }
        parts += Array(repeating: buttonHeight, count: plan.rows.count)
        if plan.hairline { parts.append(1) }
        parts += Array(repeating: buttonHeight, count: plan.destructive.count)
        if extra > 0 { parts.append(extra) }
        let content = parts.reduce(0, +) + Double(max(parts.count - 1, 0)) * gap
        return min(content + 2 * padding, maxHeight)
    }

    /// The room a list has when the dock grows: what is left of `maxGrownHeight` under the rest.
    public static func listRoom(plan: Plan, input: Bool, chips: Bool) -> Double {
        let rest = height(plan: plan, input: input, extra: chips ? 24 : 0)
        return max(maxGrownHeight - rest, 0)
    }
}

/// The Sessions dock: Open diff, Second opinion, Tackle loose ends, Park, and what sits under the tab line.
public enum SessionDock {
    /// The four actions, with the commands the keymap names. Tackle loose ends is locked while nothing is left, so the
    /// button and the chip's count agree.
    public static func actions(parked: Bool, looseEnds: Int, opinion: String? = nil) -> [DockAction] {
        [
            DockAction("Open diff", glyph: "plusminus", command: "overlay.diff"),
            DockAction("Second opinion", glyph: "bubbles.and.sparkles", command: "panel.ask", help: opinion),
            DockAction(
                "Tackle loose ends", glyph: "arrow.uturn.backward", command: "helpers.loose",
                locked: looseEnds == 0 ? "Nothing is left on this session" : nil
            ),
            DockAction(parked ? "Unpark" : "Park", glyph: "pause", command: "session.park"),
        ]
    }

    /// What the Second opinion tooltip adds: the offer the panel makes at a milestone, or the verdict's concerns.
    public static func opinionHelp(offer: String?, concerns: Int?) -> String? {
        if let concerns {
            return concerns == 0 ? "Everyone is happy" : "\(concerns) \(concerns == 1 ? "concern" : "concerns")"
        }
        return offer.map { "Offered: \($0)" }
    }

    /// Ports first, then loose ends; a chip with nothing behind it is not drawn.
    public static func chips(ports: Int, looseEnds: Int) -> [DockChip] {
        var out: [DockChip] = []
        if ports > 0 { out.append(DockChip(.ports, count: ports)) }
        if looseEnds > 0 { out.append(DockChip(.looseEnds, count: looseEnds)) }
        return out
    }

    /// The chip that stays open, if it still has something behind it (a list that empties folds itself).
    public static func open(_ kind: DockChip.Kind?, among chips: [DockChip]) -> DockChip.Kind? {
        guard let kind, chips.contains(where: { $0.kind == kind }) else { return nil }
        return kind
    }

    /// A loose end's dot is amber once it is over a week old, quiet before.
    public static func isOld(_ end: SideLooseEnd, now: Date) -> Bool {
        (end.days(now: now) ?? 0) >= 7
    }
}
