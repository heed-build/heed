import Foundation

/// Reads an agent's plan out of what its hook sent. The exact JSON is not documented by the agents, so every read is
/// tolerant: a field that is missing, extra or of another kind is skipped, and a payload that is not a plan is nothing
/// (nil), never an error.
public enum PlanCapture {
    public static let maxSteps = 60
    public static let maxTitle = 240

    /// Claude Code's `TodoWrite`, from its `PostToolUse` hook: `tool_input.todos`, each with `content`, `status`
    /// (`pending`, `in_progress`, `completed`) and `activeForm`.
    public static func todoWrite(_ input: [String: Any]) -> PlanReport? {
        guard input["tool_name"] as? String == "TodoWrite", let args = object(input["tool_input"]),
              let todos = args["todos"] as? [Any]
        else { return nil }
        let steps: [PlanReport.Step] = todos.prefix(maxSteps).compactMap { item in
            guard let todo = item as? [String: Any] else { return nil }
            let text = (todo["content"] as? String) ?? (todo["activeForm"] as? String)
            guard let title = clean(text) else { return nil }
            return PlanReport.Step(title: title, state: state(todo["status"] as? String))
        }
        guard !steps.isEmpty else { return nil }
        return PlanReport(source: PlanSource.todoWrite, steps: steps, shape: shape(args))
    }

    /// Claude Code's `ExitPlanMode`, from its `PreToolUse` hook: `tool_input.plan`, markdown. The steps are its
    /// numbered list when it has one, else its top-level bullets. A plan with neither is not read.
    public static func exitPlanMode(_ input: [String: Any]) -> PlanReport? {
        guard input["tool_name"] as? String == "ExitPlanMode", let args = object(input["tool_input"]),
              let plan = args["plan"] as? String
        else { return nil }
        let steps = markdownSteps(plan)
        guard !steps.isEmpty else { return nil }
        return PlanReport(source: PlanSource.exitPlanMode, steps: steps, shape: shape(args))
    }

    /// A tool's arguments, as the hook gives them: an object, or the same object as a JSON string.
    static func object(_ value: Any?) -> [String: Any]? {
        if let dictionary = value as? [String: Any] { return dictionary }
        if let text = value as? String, let data = text.data(using: .utf8),
           let parsed = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        {
            return parsed
        }
        return nil
    }

    /// What an agent calls a step's status, as ours. Anything unknown is a step not started.
    static func state(_ status: String?) -> PlanStepState {
        switch status?.lowercased().replacingOccurrences(of: "-", with: "_") {
        case "completed", "complete", "done": .done
        case "in_progress", "inprogress", "active", "running": .current
        default: .next
        }
    }

    static func clean(_ text: String?) -> String? {
        guard let text else { return nil }
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        return trimmed.count > maxTitle ? String(trimmed.prefix(maxTitle - 1)) + "…" : trimmed
    }

    /// The numbered items of a markdown plan, else its top-level bullets; `[x]` marks one done.
    static func markdownSteps(_ markdown: String) -> [PlanReport.Step] {
        var numbered: [PlanReport.Step] = []
        var bullets: [PlanReport.Step] = []
        var fenced = false
        for raw in markdown.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(raw)
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                fenced.toggle()
                continue
            }
            guard !fenced, let item = listItem(line) else { continue }
            guard let title = clean(strip(item.text)) else { continue }
            let step = PlanReport.Step(title: title, state: item.checked ? .done : .next)
            if item.numbered { numbered.append(step) } else { bullets.append(step) }
        }
        return Array((numbered.isEmpty ? bullets : numbered).prefix(maxSteps))
    }

    private static func listItem(_ line: String) -> (text: String, numbered: Bool, checked: Bool)? {
        // Top level only: a nested item is indented by two or more.
        let indent = line.prefix { $0 == " " }.count
        guard indent <= 1 else { return nil }
        var rest = Substring(line.dropFirst(indent))
        var numbered = false
        if let first = rest.first, "-*+".contains(first), rest.dropFirst().first == " " {
            rest = rest.dropFirst(2)
        } else {
            let digits = rest.prefix { $0.isNumber }
            guard !digits.isEmpty, digits.count <= 3, let mark = rest.dropFirst(digits.count).first,
                  mark == "." || mark == ")", rest.dropFirst(digits.count + 1).first == " "
            else { return nil }
            rest = rest.dropFirst(digits.count + 2)
            numbered = true
        }
        var checked = false
        for box in ["[ ] ", "[x] ", "[X] "] where rest.hasPrefix(box) {
            checked = box != "[ ] "
            rest = rest.dropFirst(4)
        }
        return (String(rest), numbered, checked)
    }

    /// `**Do the thing** then more` reads as `Do the thing then more`.
    private static func strip(_ text: String) -> String {
        text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
    }

    // MARK: Shape

    /// A payload's shape: key names and the kind of each value, never a value (step text can name files and people).
    /// Arrays show their first element's shape. For the log, to confirm what an agent really sends.
    public static func shape(_ value: Any?, depth: Int = 0) -> String {
        guard depth < 5 else { return "…" }
        switch value {
        case let dictionary as [String: Any]:
            let keys = dictionary.keys.sorted().prefix(24)
            return "{" + keys.map { "\($0):\(shape(dictionary[$0], depth: depth + 1))" }.joined(separator: ",") + "}"
        case let array as [Any]:
            return "[" + (array.first.map { shape($0, depth: depth + 1) } ?? "") + "]x\(array.count)"
        case is String: return "string"
        case let number as NSNumber:
            return CFGetTypeID(number) == CFBooleanGetTypeID() ? "bool" : "number"
        case is NSNull, nil: return "null"
        default: return "other"
        }
    }
}
