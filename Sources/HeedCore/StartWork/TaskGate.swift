import Foundation

/// Whether a session may run tasks in its worktree. A task is a command the repository defines (a mise task, a make
/// target, an npm script, a just recipe, a pinned command run there), and running one executes the repo's own files:
/// for a session that started from an external contributor's work (`SessionOrigin`) heed never does that as a side
/// effect of its own button or key, so the palette, the Run control and the pinned task tabs are off, with the reason.
/// Discovery skips the sources that evaluate files (`TaskDiscovery`); this is the other half: nothing offered is run.
public enum TaskGate {
    /// Why a session's tasks are off, or nil when they are not.
    public static func refusal(origin: SessionOrigin?) -> String? {
        guard let origin else { return nil }
        let work = origin.work
        let whose = work.logins.isEmpty ? "" : " (\(work.who))"
        return "tasks are off here: this session started from an external contributor's work\(whose), and a task runs "
            + "the repository's own scripts. Open the folder in your own terminal if you have read them."
    }

    /// What a session's layout keeps of the pinned task tabs: none for external work (each would start its command in
    /// the contributor's tree).
    public static func pinnedTabs<T>(_ tabs: [T], external: ExternalWork?) -> [T] { external == nil ? tabs : [] }
}
