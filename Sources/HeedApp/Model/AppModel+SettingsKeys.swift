import AppKit
import HeedCore

/// The Settings window's keys: the `settings` scope's bindings, run through `perform` like any key. The window reads
/// them (the main window never sees Settings' keys); the rows' values are written through `setConfig`, as a click on
/// the control would.
extension AppModel {
    /// A key pressed in the Settings window. True: used (it does not go on). `typing`: a text field has the keyboard,
    /// which keeps every key but ⎋.
    func settingsKey(_ stroke: KeyStroke, typing: Bool, searchField: Bool) -> Bool {
        // Configure… over the window, and Personas (its page reads its own keys), keep theirs.
        guard configure == nil else { return false }
        if typing {
            guard stroke == .escape, !searchField else { return false }
            return true
        }
        if settingsShownPage == .personas, settingsQuery.isEmpty { return false }
        let keys = settingsPendingKeys + [stroke]
        switch engine.scopedKeymaps["settings"]?.lookup(keys) {
        case let .command(line)?:
            settingsPendingKeys = []
            perform(CommandInvocation(parsing: line))
            return true
        case .prefix?:
            settingsPendingKeys = keys
            return true
        default:
            let had = !settingsPendingKeys.isEmpty
            settingsPendingKeys = []
            return had
        }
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
                closeSettings?()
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
