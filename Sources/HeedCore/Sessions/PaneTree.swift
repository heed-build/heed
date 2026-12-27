import Foundation

/// What runs in a pane. The terminal itself lives in the app; this is the record that survives a relaunch.
public struct PaneSpec: Hashable, Sendable, Codable, Identifiable {
    public enum Role: String, Sendable, Codable {
        /// The shell the agent runs in; the session survives the agent exiting.
        case agent
        case shell
        /// A repo's pinned task (test, build, docs preview); its exit code sets the tab's glyph.
        case task
        /// A dedicated agent for get it green or get it merged (`[pilot] send_to = "tab"`): its own state, closed when
        /// its PR is done, dropped at launch.
        case helper
        /// The session's plan: drawn by heed, no terminal behind it (`AgentPlan`). Layouts that hold a role this build
        /// does not know lose that pane, not the layout (`PaneTree`'s decoding).
        case plan
    }

    public var id: String
    public var role: Role
    public var title: String
    public var directory: String
    /// Typed into the shell once it starts (the agent command, a task's command), in that shell's syntax. Nil for a
    /// plain shell.
    public var command: ShellCommand?
    /// Where its terminal runs: this Mac, or a host over ssh (`directory` is then a path there).
    public var location: Location

    public init(
        id: String = UUID().uuidString, role: Role, title: String, directory: String, command: ShellCommand? = nil,
        location: Location = .local
    ) {
        self.id = id
        self.role = role
        self.title = title
        self.directory = directory
        self.command = command
        self.location = location
    }

    /// `command` keeps the line in sh syntax, as versions before `shellCommand` read it.
    private enum CodingKeys: String, CodingKey { case id, role, title, directory, command, shellCommand, location }

    /// Panes cached before hosts run here, and before commands were kept as structure (their sh line is kept as is).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        role = try container.decode(Role.self, forKey: .role)
        title = try container.decode(String.self, forKey: .title)
        directory = try container.decode(String.self, forKey: .directory)
        command = try container.decodeIfPresent(ShellCommand.self, forKey: .shellCommand)
            ?? container.decodeIfPresent(String.self, forKey: .command).map(ShellCommand.init(line:))
        location = try container.decodeIfPresent(Location.self, forKey: .location) ?? .local
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(role, forKey: .role)
        try container.encode(title, forKey: .title)
        try container.encode(directory, forKey: .directory)
        try container.encodeIfPresent(command?.posix, forKey: .command)
        try container.encodeIfPresent(command, forKey: .shellCommand)
        try container.encode(location, forKey: .location)
    }
}

/// A tab's panes as a binary split tree, vim-style: `<C-w>v` splits the focused pane to the right, `<C-w>s` below.
public indirect enum PaneTree: Hashable, Sendable, Codable {
    public enum Axis: String, Sendable, Codable {
        /// Side by side.
        case horizontal
        /// Stacked.
        case vertical
    }

    case leaf(PaneSpec)
    /// `ratio` is the first side's share of the space beside the divider, dragged or set with `⌃w +` and the like.
    case split(Axis, PaneTree, PaneTree, ratio: Double)

    /// Written as Swift's own coding of the enum wrote it before ratios could change, so older builds read it.
    private enum CodingKeys: String, CodingKey { case leaf, split }
    private enum LeafKeys: String, CodingKey { case pane = "_0" }
    private enum SplitKeys: String, CodingKey {
        case axis = "_0", first = "_1", second = "_2", ratio
    }

    /// A split cached without a ratio, or with one no divider can have, reads as an equal split. A pane that cannot be
    /// read (a role from another build) is dropped, its sibling taking the space; a tree with nothing readable fails.
    public init(from decoder: Decoder) throws {
        guard let tree = try Lenient(from: decoder).tree else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: decoder.codingPath,
                debugDescription: "no readable pane"
            ))
        }
        self = tree
    }

    /// A tree as far as it reads: nil for a leaf that does not (and for a split of two such).
    private struct Lenient: Decodable {
        var tree: PaneTree?

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if container.contains(.leaf) {
                let leaf = try container.nestedContainer(keyedBy: LeafKeys.self, forKey: .leaf)
                tree = (try? leaf.decode(PaneSpec.self, forKey: .pane)).map(PaneTree.leaf)
                return
            }
            let split = try container.nestedContainer(keyedBy: SplitKeys.self, forKey: .split)
            let ratio = try split.decodeIfPresent(Double.self, forKey: .ratio)
            let axis = try split.decode(Axis.self, forKey: .axis)
            let first = try split.decode(Lenient.self, forKey: .first).tree
            let second = try split.decode(Lenient.self, forKey: .second).tree
            switch (first, second) {
            case let (lhs?, rhs?):
                tree = .split(
                    axis,
                    lhs,
                    rhs,
                    ratio: ratio.flatMap { $0 > 0 && $0 < 1 ? $0 : nil } ?? PaneTree.equalRatio
                )
            case let (lhs?, nil): tree = lhs
            case let (nil, rhs?): tree = rhs
            case (nil, nil): tree = nil
            }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .leaf(pane):
            var leaf = container.nestedContainer(keyedBy: LeafKeys.self, forKey: .leaf)
            try leaf.encode(pane, forKey: .pane)
        case let .split(axis, first, second, ratio):
            var split = container.nestedContainer(keyedBy: SplitKeys.self, forKey: .split)
            try split.encode(axis, forKey: .axis)
            try split.encode(first, forKey: .first)
            try split.encode(second, forKey: .second)
            try split.encode(ratio, forKey: .ratio)
        }
    }

    /// Panes in reading order (left to right, top to bottom); their 1-based position is the pane number in the UI.
    public var panes: [PaneSpec] {
        switch self {
        case let .leaf(pane): [pane]
        case let .split(_, first, second, _): first.panes + second.panes
        }
    }

    public func contains(_ id: String) -> Bool { panes.contains { $0.id == id } }

    /// The same tree with pane `id` edited.
    public func updating(_ id: String, _ edit: (inout PaneSpec) -> Void) -> PaneTree {
        switch self {
        case var .leaf(pane):
            guard pane.id == id else { return self }
            edit(&pane)
            return .leaf(pane)
        case let .split(axis, first, second, ratio):
            return .split(axis, first.updating(id, edit), second.updating(id, edit), ratio: ratio)
        }
    }

    /// Splits the pane `id`, putting `new` to its right (horizontal) or below it (vertical).
    public func splitting(_ id: String, axis: Axis, with new: PaneSpec, ratio newRatio: Double? = nil)
        -> PaneTree
    {
        switch self {
        case let .leaf(pane) where pane.id == id:
            .split(axis, self, .leaf(new), ratio: newRatio ?? Self.equalRatio)
        case .leaf:
            self
        case let .split(splitAxis, first, second, ratio):
            .split(
                splitAxis, first.splitting(id, axis: axis, with: new, ratio: newRatio),
                second.splitting(id, axis: axis, with: new, ratio: newRatio), ratio: ratio
            )
        }
    }

    /// Removes pane `id`; its sibling takes the space. Nil when it was the last pane.
    public func removing(_ id: String) -> PaneTree? {
        switch self {
        case let .leaf(pane):
            return pane.id == id ? nil : self
        case let .split(axis, first, second, ratio):
            guard contains(id) else { return self }
            let newFirst = first.removing(id)
            let newSecond = second.removing(id)
            switch (newFirst, newSecond) {
            case let (lhs?, rhs?): return .split(axis, lhs, rhs, ratio: ratio)
            case let (lhs?, nil): return lhs
            case let (nil, rhs?): return rhs
            case (nil, nil): return nil
            }
        }
    }

    public enum Direction: Sendable { case left, right, up, down }

    /// The pane focus moves to from `id` in `direction`: the nearest pane on that side of the enclosing split.
    public func neighbor(of id: String, _ direction: Direction) -> String? {
        let axis: Axis = (direction == .left || direction == .right) ? .horizontal : .vertical
        let forward = direction == .right || direction == .down
        return neighbor(of: id, axis: axis, forward: forward)
    }

    private func neighbor(of id: String, axis: Axis, forward: Bool) -> String? {
        guard case let .split(splitAxis, first, second, _) = self else { return nil }
        let inFirst = first.contains(id)
        let inner = inFirst ? first : second
        if let found = inner.neighbor(of: id, axis: axis, forward: forward) { return found }
        guard splitAxis == axis else { return nil }
        if inFirst, forward { return second.panes.first?.id }
        if !inFirst, !forward { return first.panes.last?.id }
        return nil
    }
}

/// A tab in a session: a name and its pane tree.
public struct PaneTab: Hashable, Sendable, Codable, Identifiable {
    public var id: String
    public var title: String
    public var tree: PaneTree
    public var focused: String
    public var zoomed: Bool

    private enum CodingKeys: String, CodingKey { case id, title, tree, focused, zoomed }

    /// A focus on a pane that was dropped on the way in (`PaneTree`) moves to the first one.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        tree = try container.decode(PaneTree.self, forKey: .tree)
        let focused = try container.decode(String.self, forKey: .focused)
        self.focused = tree.contains(focused) ? focused : tree.panes[0].id
        zoomed = try container.decode(Bool.self, forKey: .zoomed)
    }

    public init(id: String = UUID().uuidString, title: String, tree: PaneTree, focused: String? = nil) {
        self.id = id
        self.title = title
        self.tree = tree
        self.focused = focused ?? tree.panes[0].id
        zoomed = false
    }

    public mutating func split(_ axis: PaneTree.Axis, with pane: PaneSpec) {
        tree = tree.splitting(focused, axis: axis, with: pane)
        focused = pane.id
        zoomed = false
    }

    /// Closes the focused pane. Returns false when it was the tab's last pane (the caller closes the tab).
    public mutating func closeFocused() -> Bool {
        let order = tree.panes.map(\.id)
        guard let remaining = tree.removing(focused) else { return false }
        let index = order.firstIndex(of: focused) ?? 0
        tree = remaining
        let left = remaining.panes
        focused = left[min(max(index - 1, 0), left.count - 1)].id
        zoomed = false
        return true
    }

    public mutating func focus(_ direction: PaneTree.Direction) {
        if let next = tree.neighbor(of: focused, direction) { focused = next }
    }

    /// As `focus`, but where the panes are drawn stacked (`stacked` is the tree as drawn) the move follows the stack:
    /// the pane before or after in reading order (`PanePresentation.stackedNeighbor`).
    public mutating func focus(_ direction: PaneTree.Direction, stacked: PaneTree?) {
        guard let stacked else { return focus(direction) }
        if let next = PanePresentation.stackedNeighbor(of: focused, direction, in: stacked) { focused = next }
    }
}
