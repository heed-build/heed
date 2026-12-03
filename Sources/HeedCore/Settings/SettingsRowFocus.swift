import Foundation

// The Settings window's keyboard: which row has the quiet ring, and what `h` `l` `space` do to it. The app reports
// the rows it drew (top to bottom) with the control each one holds; this decides the move and the value to write, so
// the keys never need to know how a control looks.

/// What a row's control is, for the keys: enough to compute the next value without drawing anything.
public enum SettingsRowControl: Equatable, Sendable {
    /// Nothing the keys change (a text field, a list, a button).
    case none
    /// A switch.
    case toggle(path: [String], isOn: Bool)
    /// A short choice (segments or a menu): the names config.toml takes, in order, and the one it holds now. An empty
    /// name is the key removed (heed's default).
    case choice(path: [String], options: [String], current: String)
    /// A number with a step; `places` 0 writes an integer.
    case stepper(path: [String], value: Double, step: Double, range: ClosedRange<Double>, places: Int)

    /// The hint the status card shows while a row with this control has the ring.
    public var hint: StatusHint? {
        switch self {
        case .none: nil
        case .toggle: StatusHint("space", "toggle")
        case .choice, .stepper: StatusHint("h l", "change")
        }
    }
}

/// One row of the page as drawn: a stable key, its label (the status card's crumb) and its control.
public struct SettingsRowSpec: Equatable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var control: SettingsRowControl

    public init(id: String, label: String, control: SettingsRowControl = .none) {
        self.id = id
        self.label = label
        self.control = control
    }
}

/// A value to write: `value` nil removes the key (heed's default).
public struct SettingsRowWrite: Equatable, Sendable {
    public var path: [String]
    public var value: TOMLValue?

    public init(path: [String], value: TOMLValue?) {
        self.path = path
        self.value = value
    }
}

/// The rows of the page shown and the one the ring is on. Moving keeps the ring inside the list; rows that vanish
/// (a page turned, a filter) drop the ring rather than leave it on nothing.
public struct SettingsRowFocus: Equatable, Sendable {
    public private(set) var rows: [SettingsRowSpec] = []
    public private(set) var focused: String?

    public init() {}

    public init(rows: [SettingsRowSpec], focused: String? = nil) {
        self.rows = rows
        self.focused = focused.flatMap { id in rows.contains { $0.id == id } ? id : nil }
    }

    /// The rows the page drew, top to bottom. The ring stays on its row while that row is still there.
    public mutating func update(_ rows: [SettingsRowSpec]) {
        guard rows != self.rows else { return }
        self.rows = rows
        if let focused, !rows.contains(where: { $0.id == focused }) { self.focused = nil }
    }

    public var index: Int? { focused.flatMap { id in rows.firstIndex { $0.id == id } } }

    public var current: SettingsRowSpec? { index.map { rows[$0] } }

    /// `j` (1) and `k` (-1): the row below or above. With no ring yet, `j` lands on the first row and `k` on the last.
    /// The ring stops at either end.
    public mutating func move(by offset: Int) {
        guard !rows.isEmpty else { return }
        guard let index else {
            focused = (offset > 0 ? rows.first : rows.last)?.id
            return
        }
        focused = rows[min(max(index + offset, 0), rows.count - 1)].id
    }

    /// `gg` and `G`.
    public mutating func jump(toEnd: Bool) {
        focused = (toEnd ? rows.last : rows.first)?.id
    }

    /// Puts the ring on a row (a click), or takes it off.
    public mutating func focus(_ id: String?) {
        focused = id.flatMap { id in rows.contains { $0.id == id } ? id : nil }
    }

    public mutating func clear() { focused = nil }

    /// `l` (1) and `h` (-1) on the row: the next or previous option, or one step. Nothing at the ends of a choice and
    /// nothing on a row that has no such control.
    public func change(by offset: Int) -> SettingsRowWrite? {
        switch current?.control {
        case let .choice(path, options, current)?:
            guard let at = options.firstIndex(of: current) else { return nil }
            let next = at + offset
            guard options.indices.contains(next) else { return nil }
            return choiceWrite(path, options[next])
        case let .stepper(path, value, step, range, places)?:
            let scale = pow(10, Double(places))
            let next = ((value + step * Double(offset)) * scale).rounded() / scale
            guard range.contains(next), next != value else { return nil }
            return SettingsRowWrite(path: path, value: places == 0 ? .integer(Int(next)) : .float(next))
        case .toggle?, SettingsRowControl.none?, nil:
            return nil
        }
    }

    /// `⏎` or `space`: a switch flips, a choice goes to its next option (round to the first), a stepper steps up.
    public func toggle() -> SettingsRowWrite? {
        switch current?.control {
        case let .toggle(path, isOn)?:
            return SettingsRowWrite(path: path, value: .bool(!isOn))
        case let .choice(path, options, current)?:
            guard let at = options.firstIndex(of: current), options.count > 1 else { return nil }
            return choiceWrite(path, options[(at + 1) % options.count])
        case .stepper?:
            return change(by: 1)
        case SettingsRowControl.none?, nil:
            return nil
        }
    }

    private func choiceWrite(_ path: [String], _ name: String) -> SettingsRowWrite {
        SettingsRowWrite(path: path, value: name.isEmpty ? nil : .string(name))
    }

    /// `2 of 7`: where the ring is; with none, how many rows the page has.
    public var position: String {
        if let index { return "\(index + 1) of \(rows.count)" }
        return rows.isEmpty ? "" : "\(rows.count) setting\(rows.count == 1 ? "" : "s")"
    }
}
