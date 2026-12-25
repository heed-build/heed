import HeedCore
import Observation
import SwiftUI

/// The colours the terminal panes draw with, observable, so a view that sits beside a terminal (the plan pane) follows
/// it: a light window with a dark terminal (`[ui] dark_terminal`) gets the dark one, and a Ghostty theme that recolours
/// the 16 recolours it too. Once libghostty has finalised a config its colours are read back (`live`); before that
/// (fixtures, the first moments) they are the scheme's own (`TerminalColors.scheme`).
@MainActor
@Observable
final class TerminalTheme {
    static let shared = TerminalTheme()

    /// `[ui] dark_terminal`: a dark terminal under a light window.
    var darkTerminal = false
    /// The window is dark.
    var windowDark = false
    /// What the terminal reported back; nil until a pane exists.
    var live: TerminalColors?

    var colors: TerminalColors { live ?? .scheme(dark: darkTerminal || windowDark) }
}
