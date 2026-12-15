import Foundation

/// Browse's commands act on Browse's list, reader and rail. Run from another view (`:browse.fix` in Sessions) they
/// acted on what Browse last showed, which the view in front does not. Which commands need Browse in front.
public enum BrowseViewGuard {
    /// The views drawn inside Browse's chrome (its rail and header): the rail's commands work in them.
    static let chrome: Set<String> = [
        "browse", "repos", "notes", "watch", "autopilot", "where", "autopilotrepo", "done",
    ]

    /// The commands that bring Browse in front themselves.
    static let arrives: Set<String> = [
        "view.browse", "browse.foryou", "browse.scope", "browse.filter.add", "browse.query.save",
    ]

    /// The commands of the rail: scopes, saved queries, orgs. They work wherever the rail shows.
    static let rail: Set<String> = [
        "browse.scope.next", "browse.scope.prev", "browse.scope.toggle", "browse.query.next", "browse.query.prev",
        "browse.query.rename", "browse.query.delete", "browse.query.up", "browse.query.down", "browse.view.new",
        "browse.query.count", "browse.org.open", "browse.scope.own", "browse.repos.order", "browse.repos.refresh",
    ]

    /// Whether `command` must have Browse in front before it runs. `view` is the `AppView` raw value.
    public static func needsBrowse(command: String, view: String) -> Bool {
        guard command.hasPrefix("browse."), !arrives.contains(command), view != "browse" else { return false }
        if rail.contains(command) { return !chrome.contains(view) }
        return true
    }
}
