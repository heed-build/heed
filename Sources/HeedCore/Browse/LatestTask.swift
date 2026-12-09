import Foundation

/// One task that matters at a time: starting another cancels the one before it. For work that follows a cursor, where
/// only the row the cursor rests on is worth finishing.
@MainActor
public final class LatestTask {
    private var task: Task<Void, Never>?

    public init() {}

    /// Cancels the task running and starts `work`. `work` checks `Task.isCancelled` after each await.
    public func run(_ work: @escaping @MainActor () async -> Void) {
        task?.cancel()
        task = Task { await work() }
    }

    public func cancel() {
        task?.cancel()
        task = nil
    }
}

/// Where VISUAL began: a row of one list. A range is the rows between it and the cursor of that same list; read from
/// another view, whose cursor is somewhere else, it is no range at all.
public struct VisualAnchor: Equatable, Sendable {
    public var view: String
    public var index: Int

    public init(view: String, index: Int) {
        self.view = view
        self.index = index
    }

    /// The anchor's row when it belongs to `view`, else nil.
    public func index(in view: String) -> Int? { self.view == view ? index : nil }

    /// Whether VISUAL must end when the view becomes `view`: the anchor was set in another one (or there is none).
    public static func endsOnEntering(_ view: String, anchor: VisualAnchor?) -> Bool { anchor?.view != view }
}
