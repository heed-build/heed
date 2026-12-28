import Foundation

// The right rail below the width where its 320 pt column fits (design round 2, `narrow-zen`): a 44 pt strip of glyphs
// with a flyout per card from 720, a bottom drawer under it, and what the status bar keeps of the rail's summary in
// each case. All of it is pure, so the rules are tested apart from the views.

/// How the right rail is on screen.
public enum RailForm: String, Equatable, Sendable {
    /// The 320 pt column (`Inspector`), from 1180 pt of content.
    case full
    /// The 44 pt strip of glyphs on the right edge; each glyph opens its card as a flyout.
    case strip
    /// The handle above the status bar, which opens a drawer.
    case drawer
    /// Nothing: the rail is hidden (`zi`), there is no session to show it for, or the window is quiet or Mini.
    case none
}

/// Which side of the strip and drawer boundary the window is on (720 pt, with the ladder's own play).
public enum RailBand: Equatable, Sendable {
    case wide, narrow
}

public enum NarrowRail {
    /// The content width the full column needs: the Inspector draws from here (as it always did).
    public static let fullFrom = 1180.0
    /// The window width the strip starts at: under it the drawer takes over.
    public static let stripFrom = 720.0
    /// The strip's own width, and the gap that separates it from the terminal's island.
    public static let stripWidth = 44.0

    /// The side of 720 a window of `windowWidth` is on. Crossed upward at 732 and downward at 708: the ladder's 24 pt
    /// of
    /// play (`SizeLadder.hysteresis`), so a drag that hovers on 720 does not flicker between a strip and a drawer.
    public static func band(windowWidth: Double, previous: RailBand?) -> RailBand {
        let half = SizeLadder.hysteresis / 2
        switch previous {
        case nil: return windowWidth >= stripFrom ? .wide : .narrow
        case .wide?: return windowWidth >= stripFrom - half ? .wide : .narrow
        case .narrow?: return windowWidth >= stripFrom + half ? .wide : .narrow
        }
    }

    /// The form of the rail in a window. `contentWidth` is the room under the title strip (what the Inspector's own
    /// rule always read); `railOn` is `zi`'s state; a chat has nothing for the narrow forms to hold.
    public static func form(
        contentWidth: Double, band: RailBand, railOn: Bool, quiet: Bool, size: SizeClass, hasSession: Bool,
        isChat: Bool = false
    ) -> RailForm {
        if quiet || size == .mini { return .none }
        if contentWidth >= fullFrom { return railOn ? .full : (hasSession ? .strip : .none) }
        guard railOn, hasSession, !isChat else { return .none }
        return band == .wide ? .strip : .drawer
    }

    /// What the status bar keeps of the rail's summary beside the form on screen. The strip shows the two facts that
    /// carry
    /// a dot, so the bar keeps only those; the drawer's handle sits one line above the bar and says the same, so the
    /// bar
    /// keeps none; the full column has its own cards; and with no form on screen the bar says all of it.
    public enum BarKeeps: Equatable, Sendable {
        case nothing, pair, whole
    }

    public static func barKeeps(_ form: RailForm) -> BarKeeps {
        switch form {
        case .full, .drawer: .nothing
        case .strip: .pair
        case .none: .whole
        }
    }
}

// MARK: Facts

/// The state of a session's pull requests as the strip's dot and the handle's mark say it: the worst of them.
public enum RailPRState: Int, Comparable, Sendable {
    /// Open and nothing to say (no dot).
    case quiet
    case green
    case running
    case changes
    case failing

    public static func < (lhs: RailPRState, rhs: RailPRState) -> Bool { lhs.rawValue < rhs.rawValue }

    /// The dot that says it: red failing, amber changes requested or running, green fine; none for a quiet one.
    public var dot: RailTone? {
        switch self {
        case .failing: .fail
        case .changes, .running: .attention
        case .green: .ok
        case .quiet: nil
        }
    }

    /// One PR's state from the ranking heed already uses (`PilotStatus`, the one a row's PR mark reads).
    public static func of(_ status: PilotStatus) -> RailPRState? {
        switch status {
        case .stuck, .stalled, .conflicted, .failing: .failing
        case .changes: .changes
        case .pending, .feeding: .running
        case .green, .passing: .green
        case .draft, .paused, .unwatched: .quiet
        case .closed: nil
        }
    }

    /// The worst of several (a merged or closed one says nothing, so it is skipped by the caller passing nil).
    public static func worst(_ states: [RailPRState]) -> RailPRState? { states.max() }
}

/// What the rail has to say about the session in view, as numbers and a state: the input of the strip's dots, the
/// handle's chips and the bar's summary.
public struct RailFacts: Equatable, Sendable {
    /// Sessions that need you (asking or blocked).
    public var asking = 0
    /// The worst state among the session's open PRs; nil when it has none.
    public var pull: RailPRState?
    /// Open PRs the session tracks.
    public var pullCount = 0
    /// How many of them need you (failing, changes requested).
    public var pullsNeedingYou = 0
    /// The most pressing PR in words: `#44 failing: lint`.
    public var pullWords: String?
    public var issues = 0
    public var ports = 0
    public var looseEnds = 0
    /// Changes were requested on one of the PRs: the review glyph the whole summary adds.
    public var changesRequested = false
    /// The session in view asks you or is blocked on you: the dot on its Summary glyph.
    public var sessionAsks = false

    public init(
        asking: Int = 0, pull: RailPRState? = nil, pullCount: Int = 0, pullsNeedingYou: Int = 0,
        pullWords: String? = nil, issues: Int = 0, ports: Int = 0, looseEnds: Int = 0, changesRequested: Bool = false,
        sessionAsks: Bool = false
    ) {
        self.changesRequested = changesRequested
        self.sessionAsks = sessionAsks
        self.asking = asking
        self.pull = pull
        self.pullCount = pullCount
        self.pullsNeedingYou = pullsNeedingYou
        self.pullWords = pullWords
        self.issues = issues
        self.ports = ports
        self.looseEnds = looseEnds
    }
}

/// The colour a mark may wear: purple asks you, red fails, amber needs you, the rest are plain.
public enum RailTone: String, Equatable, Sendable {
    case ask, fail, attention, plain
    /// Fine: the green dot of a passing PR.
    case ok
}

// MARK: The strip

public struct RailStripItem: Equatable, Identifiable, Sendable {
    /// What a click does: open a card as a flyout, or run the dock's action.
    public enum Kind: String, CaseIterable, Sendable {
        case summary, pulls, issues, ports, looseEnds, diff, opinion, tackle, park
        public var opensFlyout: Bool {
            self == .summary || self == .pulls || self == .issues || self == .ports || self == .looseEnds
        }
    }

    public var kind: Kind
    public var id: String { kind.rawValue }
    public var glyph: String
    public var title: String
    /// The command a click runs (a flyout's is `rail.flyout` with the kind as its argument).
    public var command: String
    public var arguments: [String]
    /// A dot on the glyph, red, amber, green or (the session asks you) purple; nil: none.
    public var dot: RailTone?
    /// A small number beside the glyph.
    public var count: Int?
    /// Why the action cannot run now.
    public var locked: String?
}

public enum RailStrip {
    /// The one point size of every glyph in the strip (medium weight, the stroke the symbols draw at it), so the
    /// collapse glyph, the cards and the dock actions share an optical size and a centre.
    public static let glyphSize = 16.0

    /// What a symbol is drawn at: `glyphSize`, widened for the few symbols whose drawing fills less of its box (the
    /// branch mark of a PR is a third smaller than a panel or a list at the same point size).
    public static func drawnSize(_ glyph: String) -> Double {
        glyphSize * (optical[glyph] ?? 1)
    }

    static let optical: [String: Double] = ["arrow.triangle.pull": 1.2, "smallcircle.filled.circle": 1.1]

    /// The glyphs, in order: the cards that have something (Summary and the PRs always), then the dock's actions
    /// after a gap. A fact with nothing to say draws no glyph.
    public static func items(_ facts: RailFacts, parked: Bool) -> [RailStripItem] {
        func flyout(
            _ kind: RailStripItem.Kind, _ glyph: String, _ title: String, dot: RailTone? = nil, count: Int? = nil
        ) -> RailStripItem {
            RailStripItem(
                kind: kind, glyph: glyph, title: title, command: "rail.flyout", arguments: [kind.rawValue], dot: dot,
                count: count
            )
        }
        var out = [flyout(.summary, "text.alignleft", "Summary", dot: facts.sessionAsks ? .ask : nil)]
        let pullDot = facts.pull?.dot
        out.append(flyout(
            .pulls, "arrow.triangle.pull", "Pull requests", dot: pullDot,
            count: facts.pullCount > 1 ? facts.pullCount : nil
        ))
        if facts.issues > 0 { out.append(flyout(.issues, "smallcircle.filled.circle", "Issues", count: facts.issues)) }
        if facts.ports > 0 { out.append(flyout(.ports, "dot.radiowaves.left.and.right", "Ports", count: facts.ports)) }
        if facts.looseEnds > 0 {
            out.append(flyout(.looseEnds, "flag", "Loose ends", dot: .attention, count: facts.looseEnds))
        }
        out.append(RailStripItem(
            kind: .diff, glyph: "plusminus", title: "Open diff", command: "overlay.diff", arguments: []
        ))
        out.append(RailStripItem(
            kind: .opinion, glyph: "bubbles.and.sparkles", title: "Second opinion", command: "panel.ask", arguments: []
        ))
        out.append(RailStripItem(
            kind: .tackle, glyph: "arrow.uturn.backward", title: "Tackle loose ends", command: "helpers.loose",
            arguments: [], locked: facts.looseEnds == 0 ? "Nothing is left on this session" : nil
        ))
        out.append(RailStripItem(
            kind: .park, glyph: "pause", title: parked ? "Unpark" : "Park", command: "session.park", arguments: []
        ))
        return out
    }

    /// The glyphs a flyout can open, in order: what j and k step through (the actions are not in it).
    public static func flyouts(_ items: [RailStripItem]) -> [RailStripItem.Kind] {
        items.filter(\.kind.opensFlyout).map(\.kind)
    }

    /// The kind `steps` along from `current`, wrapping; the first (or last) when none is open.
    public static func step(from current: RailStripItem.Kind?, by steps: Int, in kinds: [RailStripItem.Kind])
        -> RailStripItem.Kind?
    {
        guard !kinds.isEmpty else { return nil }
        guard let current, let at = kinds.firstIndex(of: current) else { return steps >= 0 ? kinds.first : kinds.last }
        return kinds[((at + steps) % kinds.count + kinds.count) % kinds.count]
    }
}

// MARK: The drawer

/// The three places the drawer rests at.
public enum DrawerSnap: String, CaseIterable, Equatable, Sendable {
    /// A 30 pt handle above the status bar.
    case rest
    /// The handle and the next-up card under it (`NextUp`, 124 pt): a real split, the terminal is resized and keeps its
    /// last lines.
    case card
    /// A sheet over the terminal area with the same card and the queue under it: the terminal is not resized.
    case full
}

public enum RailDrawer {
    public static let handleHeight = 30.0
    /// The card snap: the handle, the 124 pt card and the island's inset under it. Fixed: the drawer never scrolls.
    public static let cardSnapHeight = handleHeight + NextUp.cardHeight + RailGrid.inset
    /// The most of the area the card snap may take, so a short window keeps a terminal.
    public static let cardShare = 0.6

    /// The card snap's height in an area `area` tall (the terminal's room and the drawer's together).
    public static func card(area: Double) -> Double { min(cardSnapHeight, max(handleHeight, area * cardShare)) }

    /// What the layout gives the drawer: the terminal gives way only at half. At full the drawer lies over the
    /// terminal.
    public static func reserve(_ snap: DrawerSnap, area: Double) -> Double {
        snap == .card ? card(area: area) : handleHeight
    }

    /// What the drawer is drawn at.
    public static func height(_ snap: DrawerSnap, area: Double) -> Double {
        switch snap {
        case .rest: handleHeight
        case .card: card(area: area)
        case .full: max(area, handleHeight)
        }
    }

    /// Where a drag released at `height` settles: the nearest snap point.
    public static func snap(releasedAt height: Double, area: Double) -> DrawerSnap {
        DrawerSnap.allCases
            .min { abs(self.height($0, area: area) - height) < abs(self.height($1, area: area) - height) }
            ?? .rest
    }

    /// The drawer's height while the pointer drags it: from where it was, never under the handle or over the area.
    public static func dragged(from start: Double, by translation: Double, area: Double) -> Double {
        min(max(start - translation, handleHeight), max(area, handleHeight))
    }

    /// `zr`: closed opens at the card, open closes.
    public static func toggled(_ snap: DrawerSnap) -> DrawerSnap { snap == .rest ? .card : .rest }

    /// `f` in the open drawer: the card grows to the sheet, the sheet falls back to the card; at rest there is nothing
    /// to grow.
    public static func fullToggled(_ snap: DrawerSnap) -> DrawerSnap {
        switch snap {
        case .rest: .rest
        case .card: .full
        case .full: .card
        }
    }
}

// MARK: The handle

/// One chip on the drawer's handle: a glyph and a number, and a word only when exactly one thing needs you.
public struct HandleChip: Equatable, Identifiable, Sendable {
    public enum Kind: String, Sendable { case asks, pull, looseEnds, ports }

    public var kind: Kind
    public var id: String { kind.rawValue }
    public var glyph: String
    public var count: Int?
    /// `asks`, `failing`, `changes`: the one short word of a line with one thing to say.
    public var word: String?
    /// The PR chip's mark after the glyph: the check state.
    public var state: RailPRState?
    /// The colour of the chip that needs you; the others are plain.
    public var tone: RailTone
    /// The whole sentence, for the tooltip and the accessibility label.
    public var sentence: String
}

public enum RailHandle {
    /// How many chips fit: four where there is room for the ports, three at 560 and 480, two at 400 and under.
    public static func capacity(width: Double) -> Int { width >= 640 ? 4 : width >= 480 ? 3 : 2 }

    /// The chips for `facts` in a window `width` wide, most urgent first: asks, what is failing or asks for changes,
    /// the PR, then the loose ends and the ports. Only the most urgent chip that needs you is coloured.
    public static func chips(_ facts: RailFacts, width: Double) -> [HandleChip] {
        struct Ranked { var rank: Int; var chip: HandleChip; var needsYou: Bool }
        var ranked: [Ranked] = []
        if facts.asking > 0 {
            let words = facts.asking == 1 ? "1 session asks you" : "\(facts.asking) sessions ask you"
            ranked.append(Ranked(
                rank: 0,
                chip: HandleChip(
                    kind: .asks, glyph: "questionmark.circle", count: facts.asking, word: nil, state: nil, tone: .plain,
                    sentence: words
                ),
                needsYou: true
            ))
        }
        if let pull = facts.pull {
            let needs = pull == .failing || pull == .changes
            let lead = facts.pullWords ?? "a pull request"
            let sentence = facts.pullCount > 1
                ? "\(facts.pullCount) pull requests, \(facts.pullsNeedingYou) need you. Most pressing: \(lead)"
                : "Pull request: \(lead)"
            ranked.append(Ranked(
                rank: needs ? 1 : 2,
                chip: HandleChip(
                    kind: .pull, glyph: "arrow.triangle.pull", count: facts.pullCount > 1 ? facts.pullCount : nil,
                    word: nil, state: pull, tone: .plain, sentence: sentence
                ),
                needsYou: needs
            ))
        }
        if facts.looseEnds > 0 {
            ranked.append(Ranked(
                rank: 3,
                chip: HandleChip(
                    kind: .looseEnds, glyph: "flag", count: facts.looseEnds, word: nil, state: nil, tone: .plain,
                    sentence: facts.looseEnds == 1 ? "1 loose end left on this session"
                        : "\(facts.looseEnds) loose ends left on this session"
                ),
                needsYou: true
            ))
        }
        if facts.ports > 0 {
            ranked.append(Ranked(
                rank: 4,
                chip: HandleChip(
                    kind: .ports, glyph: "dot.radiowaves.left.and.right", count: facts.ports, word: nil, state: nil,
                    tone: .plain,
                    sentence: facts.ports == 1 ? "1 port listening from this session's terminals"
                        : "\(facts.ports) ports listening from this session's terminals"
                ),
                needsYou: false
            ))
        }
        ranked.sort { $0.rank < $1.rank }
        // What needs you decides the colour and the word, before the cut: a chip that does not fit still counts.
        let needing = ranked.filter(\.needsYou)
        var shown = Array(ranked.prefix(capacity(width: width)))
        for index in shown.indices where shown[index].chip.kind == needing.first?.chip.kind {
            var chip = shown[index].chip
            switch chip.kind {
            case .asks: chip.tone = .ask
            case .pull: chip.tone = facts.pull == .failing ? .fail : .attention
            case .looseEnds: chip.tone = .attention
            case .ports: break
            }
            if needing.count == 1 {
                switch chip.kind {
                case .asks: chip.word = "asks"
                case .pull: chip.word = facts.pull == .failing ? "failing" : "changes"
                case .looseEnds, .ports: break
                }
            }
            shown[index].chip = chip
        }
        return shown.map(\.chip)
    }

    /// What the handle says when it has no chip: the sentence of its tooltip.
    public static let emptySentence = "Nothing needs you here. Open the rail"
}

// MARK: The bar

/// What the status bar draws of the summary, for the form on screen (`NarrowRail.barKeeps`): a PR glyph with its
/// check state, the review, the ports and the loose ends. A fact with nothing to say draws no glyph.
public struct RailBarSummary: Equatable, Sendable {
    public enum Item: String, CaseIterable, Sendable { case pull, review, ports, looseEnds }

    public var items: [Item]
    public var facts: RailFacts

    public init(facts: RailFacts, keeps: NarrowRail.BarKeeps) {
        self.facts = facts
        var items: [Item] = []
        if keeps != .nothing {
            if facts.pull != nil { items.append(.pull) }
            if keeps == .whole {
                if facts.changesRequested { items.append(.review) }
                if facts.ports > 0 { items.append(.ports) }
            }
            if facts.looseEnds > 0 { items.append(.looseEnds) }
        }
        self.items = items
    }

    public var isEmpty: Bool { items.isEmpty }
}

// MARK: The quiet bar

/// The status bar under 720 pt (round 5): the mode, the session key and one dim crumb. The drawer's handle above it
/// already carries what needs you, so the stepper, the sync well, the diff, the hints and the position are left out.
public enum QuietBar {
    /// `repo / branch`; the repo alone when the branch is unknown or empty.
    public static func crumb(repo: String, branch: String?) -> String {
        guard let branch, !branch.isEmpty else { return repo }
        return "\(repo) / \(branch)"
    }
}
