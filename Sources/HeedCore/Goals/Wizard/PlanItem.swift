import Foundation

/// One item of the plan, as the planner writes it and the Plan step shows it: a title on one line, and under it (tap to
/// expand) what it is, what it waits for, what it touches, how it is tested, and what the planner is unsure of. Items
/// are
/// the plan itself: `WizardPlan.steps` is only their titles, kept so `GOAL.md` and everything that read the plan as a
/// list of lines go on working.
public struct PlanItem: Hashable, Sendable, Codable, Identifiable {
    /// Stable across planner rounds (`p1`, `p2`…): the plan's `after` lines, the item's score and the split's parts
    /// refer to it.
    public var id: String
    public var title: String
    /// What the item is, in a sentence or two.
    public var summary: String
    /// How big, when the planner said.
    public var size: PartSize?
    /// The ids of the items it waits for.
    public var after: [String]
    /// What it touches: folders, files, modules.
    public var touches: [String]
    /// How it is tested.
    public var tests: [String]
    /// What the planner is not sure of about this item; nil when it is sure.
    public var unsure: String?
    /// The phase it belongs to (`Foundations`, `Build`, `Verify`); nil: none named.
    public var phase: String?
    /// The planner's own confidence in the item, 0-10; nil when it gave none. A review's score replaces it
    /// (`PlanScores`).
    public var confidence: Double?

    public init(
        id: String, title: String, summary: String = "", size: PartSize? = nil, after: [String] = [],
        touches: [String] = [], tests: [String] = [], unsure: String? = nil, phase: String? = nil,
        confidence: Double? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.size = size
        self.after = after
        self.touches = touches
        self.tests = tests
        self.unsure = unsure.flatMap { $0.isEmpty ? nil : $0 }
        self.phase = phase.flatMap { $0.isEmpty ? nil : $0 }
        self.confidence = confidence.map { min(max($0, 0), 10) }
    }

    /// More than a title: something worth a second block in `GOAL.md`.
    var hasDetail: Bool {
        !summary.isEmpty || !after.isEmpty || !touches.isEmpty || !tests.isEmpty || unsure != nil || size != nil
            || phase != nil
    }

    /// The planner is unsure of something here.
    public var isUnsure: Bool { unsure != nil }

    /// An item as the planner wrote it, read leniently: `title` or `name`, `description` or `summary`, `after` as a
    /// list or a comma-separated string (ids, or the titles of earlier items), `confidence` as a number, a string or a
    /// fraction of 1. Nil without a title.
    static func from(_ object: [String: Any], index: Int) -> PlanItem? {
        func text(_ keys: String...) -> String {
            for key in keys {
                if let value = object[key] as? String {
                    let line = GoalDoc.oneLine(value)
                    if !line.isEmpty { return line }
                }
            }
            return ""
        }
        func list(_ keys: String...) -> [String] {
            for key in keys {
                if let items = object[key] as? [Any] {
                    return items.compactMap { ($0 as? String).map(GoalDoc.oneLine) }.filter { !$0.isEmpty }
                }
                if let value = object[key] as? String, !value.isEmpty {
                    return value.split(separator: ",").map { GoalDoc.oneLine(String($0)) }.filter { !$0.isEmpty }
                }
            }
            return []
        }
        let title = text("title", "name")
        guard !title.isEmpty else { return nil }
        var confidence: Double?
        if let number = (object["confidence"] as? NSNumber)?.doubleValue
            ?? (object["confidence"] as? String).flatMap({ Double($0.filter { $0.isNumber || $0 == "." }) })
        {
            confidence = ((number > 0 && number <= 1 ? number * 10 : number) * 10).rounded() / 10
        }
        let id = text("id")
        return PlanItem(
            id: id.isEmpty ? "p\(index + 1)" : id, title: title, summary: text("description", "summary", "what"),
            size: PartSize(word: text("size")), after: list("after", "dependsOn", "waitsFor"),
            touches: list("touches", "files", "paths"), tests: list("tests", "testing"),
            unsure: text("unsure", "uncertain", "unsureOf").nilIfEmpty, phase: text("phase").nilIfEmpty,
            confidence: confidence
        )
    }

    /// Items from a plan object's `items`, or from its older `steps` (one item per line). Ids are unique and `after`
    /// names ids: a title in `after` becomes the id of the item with that title, an unknown name is dropped.
    static func list(from object: [String: Any]) -> [PlanItem] {
        var items: [PlanItem] = []
        if let raw = object["items"] as? [Any] {
            items = raw.enumerated().compactMap { offset, entry in
                if let object = entry as? [String: Any] { return PlanItem.from(object, index: offset) }
                if let text = entry as? String, !GoalDoc.oneLine(text).isEmpty {
                    return PlanItem(id: "p\(offset + 1)", title: GoalDoc.oneLine(text))
                }
                return nil
            }
        } else if let steps = object["steps"] as? [Any] {
            items = steps.compactMap { ($0 as? String).map(GoalDoc.oneLine) }.filter { !$0.isEmpty }
                .enumerated().map { PlanItem(id: "p\($0.offset + 1)", title: $0.element) }
        }
        return normalised(items)
    }

    /// Unique ids (a repeat gets `-2`), `after` resolved to ids and pointing only at other items.
    static func normalised(_ items: [PlanItem]) -> [PlanItem] {
        var items = items
        var seen: Set<String> = []
        for index in items.indices {
            var id = items[index].id
            var n = 2
            while seen.contains(id) {
                id = "\(items[index].id)-\(n)"
                n += 1
            }
            seen.insert(id)
            items[index].id = id
        }
        let byTitle = Dictionary(items.map { ($0.title.lowercased(), $0.id) }) { first, _ in first }
        let ids = Set(items.map(\.id))
        for index in items.indices {
            items[index].after = items[index].after.compactMap { name in
                if ids.contains(name) { return name }
                return byTitle[name.lowercased()]
            }
            .filter { $0 != items[index].id }
            var unique: [String] = []
            for id in items[index].after where !unique.contains(id) {
                unique.append(id)
            }
            items[index].after = unique
        }
        return items
    }

    /// The item as the planner's prompt and `GOAL.md` show it, in a few lines.
    func lines(number: Int) -> [String] {
        var lines = ["\(number). \(title)" + (size.map { " [\($0.rawValue)]" } ?? "") + " (\(id))"]
        if !summary.isEmpty { lines.append("   what: \(summary)") }
        if !after.isEmpty { lines.append("   after: " + after.joined(separator: ", ")) }
        if !touches.isEmpty { lines.append("   touches: " + touches.joined(separator: ", ")) }
        if !tests.isEmpty { lines.append("   tests: " + tests.joined(separator: ", ")) }
        if let phase { lines.append("   phase: \(phase)") }
        if let unsure { lines.append("   unsure: \(unsure)") }
        return lines
    }
}

/// A reviewer the planner suggests for the plan, with the reason it would want one: up to three, each one line.
public struct PlanReviewerSuggestion: Hashable, Sendable, Codable {
    public var kind: ReviewerKind
    public var why: String

    public init(kind: ReviewerKind, why: String) {
        self.kind = kind
        self.why = why
    }

    /// Most the planner may suggest.
    public static let most = 3

    /// Read from the planner's `reviewers`: `{"kind": "security", "why": "…"}` or a bare kind; kinds in any of the
    /// usual spellings (`security`, `plan critic`, `docs`, `tests`); unknown ones, repeats and a custom kind (it needs
    /// your instructions) are dropped; at most three.
    static func list(_ raw: Any?) -> [PlanReviewerSuggestion] {
        var found: [PlanReviewerSuggestion] = []
        for entry in raw as? [Any] ?? [] {
            var word = ""
            var why = ""
            if let text = entry as? String { word = text } else if let object = entry as? [String: Any] {
                word = (object["kind"] ?? object["reviewer"] ?? object["name"]) as? String ?? ""
                why = GoalDoc.oneLine((object["why"] ?? object["reason"]) as? String ?? "")
            }
            guard let kind = kind(word), kind != .custom, !found.contains(where: { $0.kind == kind }) else { continue }
            found.append(PlanReviewerSuggestion(kind: kind, why: why))
            if found.count == most { break }
        }
        return found
    }

    static func kind(_ word: String) -> ReviewerKind? {
        let key = word.lowercased().filter(\.isLetter)
        if let exact = ReviewerKind.allCases
            .first(where: { $0.rawValue.lowercased().filter(\.isLetter) == key }) { return exact }
        switch key {
        case "plan", "critic", "plancritic": return .planCritic
        case "code", "impl", "implementation", "implementationreviewer": return .implementation
        case "perf", "performance": return .perfProber
        case "sec", "security", "securityreviewer": return .security
        case "test", "tests", "testing", "testarchitect": return .testArchitect
        case "docs", "documentation", "docsreader": return .docsReader
        case "ux": return .uxEvaluator
        case "dx": return .dxEvaluator
        default: return nil
        }
    }
}

/// Scores for the plan's items: a review's objections tagged to an item score it (as a reviewer is scored); an item no
/// review looked at yet shows the planner's own confidence, saying so.
public enum PlanScores {
    /// The item's score. `objections`: the plan reviewers' objections; those with `item == id` count. `reviewed`: a
    /// plan
    /// review ran on this version, an item without an objection shows the planner's confidence, never an invented 10.
    public static func score(_ item: PlanItem, objections: [Objection], reviewed: Bool) -> GoalScore? {
        let mine = objections.filter { $0.item == item.id }
        // Reviewers' objections are a real score. An item nobody objected to has no number of its own from them (a
        // reviewer that says nothing is not a ten), so it shows the planner's confidence, or none.
        if !mine.isEmpty { return GoalScore.reviewer(mine) }
        guard let confidence = item.confidence else { return nil }
        let basis = reviewed
            ? "the planner's own confidence; no reviewer objected."
            : "the planner's own confidence, not reviewed yet."
        return GoalScore(value: GoalScore.rounded(confidence), basis: basis)
    }

    /// Every item's score, by id; items with none are left out.
    public static func scores(_ plan: WizardPlan, objections: [Objection], reviewed: Bool) -> [String: GoalScore] {
        var scores: [String: GoalScore] = [:]
        for item in plan.items {
            if let score = score(item, objections: objections, reviewed: reviewed) { scores[item.id] = score }
        }
        return scores
    }

    /// The plan's number: the mean of its item scores, a tenth rounded; nil with none.
    public static func overall(_ scores: [String: GoalScore]) -> Double? {
        scores.isEmpty ? nil : GoalScore.rounded(scores.values.reduce(0) { $0 + $1.value } / Double(scores.count))
    }
}

/// Whether the plan is ready to start work: the inline prompt at the foot of the planner's chat says it in three
/// states, `working` (a turn runs), `notReady` with the reasons (Start anyway is offered), and `met` (the bars are
/// met; Keep planning is offered). Pure.
public enum PlanReadiness: Hashable, Sendable {
    case working
    case notReady([Reason])
    case met

    public enum Reason: Hashable, Sendable {
        case noPlan
        /// The plan has no items yet.
        case noItems
        /// A meter is behind: what the planner asks about next.
        case coverage(Completeness.Dimension)
        /// Items under the bar: how many.
        case items(Int)
        /// Lenses under their bar, by title.
        case bars([String])
        /// The planner has not said the plan is complete, and nothing scored it.
        case plannerOpen

        public var text: String {
            switch self {
            case .noPlan: "there is no plan yet"
            case .noItems: "the plan has no items yet"
            case let .coverage(dimension): "\(dimension.label) is still thin"
            case let .items(count): "\(count) item\(count == 1 ? "" : "s") under the bar"
            case let .bars(titles): titles.joined(separator: ", ") + " under the bar"
            case .plannerOpen: "the planner is not done asking"
            }
        }
    }

    /// An item's score under this is under the bar.
    public static let itemBar = 6.0

    public var isMet: Bool { self == .met }

    public var reasons: [Reason] { if case let .notReady(reasons) = self { reasons } else { [] } }

    /// `working`: a turn is running. `plannerComplete`: what the planner said last. `lenses`: the done-when's bars
    /// (the plan lens among them) with their scores so far.
    public static func of(
        plan: WizardPlan?, working: Bool, completeness: Completeness?, plannerComplete: Bool?,
        scores: [String: GoalScore] = [:], lenses: [GoalScore.Lens] = []
    ) -> PlanReadiness {
        if working { return .working }
        guard let plan else { return .notReady([.noPlan]) }
        var reasons: [Reason] = []
        if plan.items.isEmpty { reasons.append(.noItems) }
        if let completeness, !completeness.enough { reasons.append(.coverage(completeness.weakest)) }
        let low = plan.items.count { (scores[$0.id]?.value ?? 10) < itemBar }
        if low > 0 { reasons.append(.items(low)) }
        let under = lenses.filter { !$0.met }.map(\.lens.title)
        if !under.isEmpty { reasons.append(.bars(under)) }
        if completeness == nil, plannerComplete != true { reasons.append(.plannerOpen) }
        return reasons.isEmpty ? .met : .notReady(reasons)
    }
}

/// One reviewer's line at the foot of the Plan stage: who, the score it gave the plan (once it read it), and what it
/// said in a line. A suggestion the planner made and you have not taken yet is a line too, without a score.
public struct PlanReviewerLine: Hashable, Sendable, Identifiable {
    public var kind: ReviewerKind
    public var invited: Bool
    public var score: Double?
    /// What it said (its summary), or why the planner suggests it.
    public var text: String
    /// A review is running on the plan now.
    public var reading: Bool

    public var id: String { kind.rawValue }

    public init(kind: ReviewerKind, invited: Bool, score: Double? = nil, text: String = "", reading: Bool = false) {
        self.kind = kind
        self.invited = invited
        self.score = score
        self.text = text
        self.reading = reading
    }

    /// The lines: the reviewers on the plan (invited, else the plan critic that always reads it), then the planner's
    /// suggestions you have not taken. At most three of the first kind may be invited.
    public static func lines(
        invited: [ReviewerKind], suggestions: [PlanReviewerSuggestion], reviewers: [ReviewerState]
    ) -> [PlanReviewerLine] {
        var seated = invited
        if !seated.contains(.planCritic) { seated.insert(.planCritic, at: 0) }
        var lines = seated.map { kind -> PlanReviewerLine in
            let state = reviewers.first { $0.config.kind == kind }
            let why = suggestions.first { $0.kind == kind }?.why ?? ""
            return PlanReviewerLine(
                kind: kind, invited: true, score: state?.score?.value,
                text: state.map { $0.summary.isEmpty ? "not read yet" : GoalDoc.oneLine($0.summary) } ?? why,
                reading: state?.running ?? false
            )
        }
        lines += suggestions.filter { !seated.contains($0.kind) }
            .map { PlanReviewerLine(kind: $0.kind, invited: false, text: $0.why) }
        return lines
    }

    /// Whether another reviewer may be invited: fewer than three invited.
    public static func canInvite(_ invited: [ReviewerKind]) -> Bool { invited.count < PlanReviewerSuggestion.most }

    /// The kinds the picker offers: every one but a custom reviewer and those on the plan already, the planner's
    /// suggestions first.
    public static func offered(
        invited: [ReviewerKind], suggestions: [PlanReviewerSuggestion]
    ) -> [ReviewerKind] {
        let taken = Set(invited + [.planCritic])
        let first = suggestions.map(\.kind).filter { !taken.contains($0) }
        let rest = ReviewerKind.allCases.filter { $0 != .custom && !taken.contains($0) && !first.contains($0) }
        return first + rest
    }
}
