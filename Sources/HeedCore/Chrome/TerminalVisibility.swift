import Foundation

/// Whether a terminal pane can be seen at all, as pure logic. The terminal layer reads the facts off AppKit and passes
/// them here, so the rule is one place and tests cover every combination. A pane that cannot be seen is told so
/// (`ghostty_surface_set_occlusion`), which makes Ghostty release its swap chain and stop its display link: about
/// 25 to 48 MB and a render loop per pane, measured.
public enum TerminalVisibility {
    /// - Parameters:
    ///   - attached: the pane's view is in a window (heed unmounts the panes of sessions that are not on screen).
    ///   - windowVisible: the window's occlusion state says some part of it is visible (not covered, not on another
    ///     Space, not minimized, not hidden).
    ///   - minimized: the window sits in the Dock.
    ///   - appHidden: the app was hidden (⌘H).
    public static func isVisible(attached: Bool, windowVisible: Bool, minimized: Bool, appHidden: Bool) -> Bool {
        attached && windowVisible && !minimized && !appHidden
    }
}
