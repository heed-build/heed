import AppKit
import HeedCore

/// The Settings window's keys: the `settings` scope's bindings, run through `perform` like any key. The window reads
/// them (the main window never sees Settings' keys); the rows' values are written through `setConfig`, as a click on
/// the control would.
extension AppModel {
    /// A key pressed while Settings shows in the main window, before the engine's `settings` scope sees it. True:
    /// used (it does not go on). `typing`: a text field has the keyboard, which keeps every key but ⎋ (the search
    /// field's ⎋ is its own: it clears the search).
    func settingsKey(_ stroke: KeyStroke, typing: Bool, searchField: Bool) -> Bool {
        // Configure… over the page keeps its fields' typing; the rest of its keys are `handleKey`'s.
        guard configure == nil else { return false }
        // Personas lays out its own list and sheets, and reads its own scope's keys.
        let personas = settingsShownPage == .personas && settingsQuery.isEmpty
        if typing {
            if personas, !searchField, personaSettingsKey(stroke, typing: true) { return true }
            guard stroke == .escape, !searchField else { return false }
            return true
        }
        return personas && personaSettingsKey(stroke, typing: false)
    }

    func performSettingsKey(_ command: CommandInvocation) {
        switch command.name {
        case "settings.row":
            settingsRows.move(by: Int(command.arguments.first ?? "") ?? 1)
        case "settings.row.edge":
            settingsRows.jump(toEnd: command.arguments.first == "last")
        case "settings.change":
            apply(settingsRows.change(by: Int(command.arguments.first ?? "") ?? 1))
        case "settings.toggle":
            apply(settingsRows.toggle())
        case "settings.search":
            settingsFindAsked = true
        case "settings.keys":
            settingsKeysShown.toggle()
        case "settings.close":
            if settingsKeysShown {
                settingsKeysShown = false
            } else if !settingsQuery.isEmpty {
                settingsQuery = ""
            } else {
                closeSettings()
            }
        default:
            break
        }
    }

    private func apply(_ write: SettingsRowWrite?) {
        guard let write else { return }
        if let value = write.value { setConfig(write.path, value) } else { unsetConfig(write.path) }
    }
}
