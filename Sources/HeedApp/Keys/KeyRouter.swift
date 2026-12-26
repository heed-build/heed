import AppKit
import HeedCore
import os

/// The one place keys enter the app. A local event monitor sees every key down before any view does, turns it into a
/// `KeyStroke` and asks the mode engine what it means:
///
/// - `.terminal`: the event is returned untouched, so it reaches the focused terminal view (INSERT).
/// - anything else: the event is swallowed and the model acts on it. Outside INSERT a terminal never sees a key.
///
/// Text fields that own the keyboard (the Start work prompt, the filter) set `model.textInputActive`; the router
/// then lets keys through, except Escape, which always returns to the app.
@MainActor
final class KeyRouter {
    private var monitor: Any?
    private var mouseMonitor: Any?
    private var flagsMonitor: Any?
    private var resignObserver: NSObjectProtocol?
    private let host: ModelHost
    private var model: AppModel? { host.current }

    init(host: ModelHost) {
        self.host = host
    }

    func start() {
        guard monitor == nil else { return }
        // Clicks: one in a terminal enters INSERT there (the terminal view reports it); one anywhere else in the main
        // window leaves INSERT, so keys never keep going to a terminal you clicked away from.
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let window = event.window, window.identifier == AppModel.mainWindowID,
                  let frame = window.contentView?.superview
            else { return event }
            let hit = frame.hitTest(frame.convert(event.locationInWindow, from: nil))
            if !Self.isTerminal(hit) {
                MainActor.assumeIsolated { self?.model?.clickedOutsideTerminal() }
            }
            return event
        }
        // ⌃Tab's hold ends when ⌃ is let go (`AppModel.commitRecencyCycle`): a modifier change is no key down, so it is
        // read here. No permission is involved: it is this app's own events. The app losing the keyboard cancels it.
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            if !event.modifierFlags.contains(.control) {
                MainActor.assumeIsolated { self?.model?.commitRecencyCycle() }
            }
            return event
        }
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.model?.cancelRecencyCycle() }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Only the main window is Heed's keyboard; Settings and other windows get their keys untouched.
            // ⌘Q ⌘W ⌘H ⌘M and ⌘N (Start work) are the menu bar's, whatever has focus: a focused terminal would
            // otherwise take them.
            if event.window?.identifier == AppModel.mainWindowID, Self.isMenuShortcut(event),
               NSApp.mainMenu?.performKeyEquivalent(with: event) == true
            {
                return nil
            }
            // The main window, and the standalone Start work panel.
            guard event.window?.identifier == AppModel.mainWindowID
                || event.window?.identifier == StartWorkPanelController.identifier,
                let stroke = KeyStroke(event: event)
            else { return event }
            let swallowed = MainActor.assumeIsolated { self?.deliver(event, stroke) ?? false }
            return swallowed ? nil : event
        }
    }

    /// The standard window and app shortcuts every Mac app answers, ⌘N among them, and nothing else (⌘C, ⌘V stay the
    /// terminal's).
    private static func isMenuShortcut(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags == .command, let key = event.charactersIgnoringModifiers?.lowercased() else { return false }
        return ["q", "w", "h", "m", "n"].contains(key)
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        flagsMonitor = nil
        resignObserver = nil
        monitor = nil
        mouseMonitor = nil
    }

    private static func isTerminal(_ view: NSView?) -> Bool {
        var current = view
        while let candidate = current {
            if TerminalSurfaces.shared.isTerminalView(candidate) { return true }
            current = candidate.superview
        }
        return false
    }

    private static let log = Logger(subsystem: "build.heed.app", category: "keys")

    /// True when the key is swallowed. Routes the key, then enforces the rule behind it: only INSERT sends keys to a
    /// terminal. A key the app left
    /// unused goes on to the first responder, and when that is a terminal outside INSERT (a terminal that kept the
    /// keyboard through a click) the key is swallowed, and the terminal lets go.
    private func deliver(_ event: NSEvent, _ stroke: KeyStroke) -> Bool {
        guard let model else { return false }
        let responder = Self.responder(in: event.window)
        if model.textInputActive, responder == .terminal {
            // A flag left on by a field that closed without clearing it: no field can take this key, so repair it.
            Self.log.error("textInputActive was set while a terminal held the keyboard: cleared")
            model.textInputActive = false
        }
        if route(stroke, responder: responder, window: event.window) {
            releaseTerminalIfNotInsert(event.window, model)
            return true
        }
        let answer = KeyDelivery.resolve(responder, mode: model.mode)
        guard answer.disagrees else { return false }
        Self.log.error("mode \(model.mode.rawValue, privacy: .public) but a terminal holds the keyboard: key swallowed")
        releaseTerminalIfNotInsert(event.window, model)
        return true
    }

    /// Whatever made the mode leave INSERT also takes the terminal's key focus: AppKit keeps the first responder
    /// where it was, so it is taken here and in the pane's update.
    private func releaseTerminalIfNotInsert(_ window: NSWindow?, _ model: AppModel) {
        guard let window, KeyDelivery.shouldRelease(Self.responder(in: window), mode: model.mode) else { return }
        window.makeFirstResponder(nil)
    }

    static func responder(in window: NSWindow?) -> KeyDelivery.Responder {
        guard let first = window?.firstResponder else { return .other }
        if first is NSText { return .textField }
        var current = first as? NSView
        while let view = current {
            if TerminalSurfaces.shared.isTerminalView(view) { return .terminal }
            current = view.superview
        }
        return .other
    }

    /// True when the app used the key; false sends it on to the focused view (the terminal, a text field).
    private func route(_ stroke: KeyStroke, responder: KeyDelivery.Responder, window: NSWindow?) -> Bool {
        guard let model else { return false }
        // Settings shows in this window: a field of its page keeps its typing, and ⎋ in any but the search field
        // gives the keyboard back to the page.
        if model.settingsShown {
            let editor = window?.firstResponder as? NSTextView
            let searchField = (editor?.delegate as? NSTextField)?.identifier?.rawValue == SettingsWindow.searchField
            let typing = responder == .textField
            if model.settingsKey(stroke, typing: typing, searchField: searchField) {
                if typing, stroke == .escape { window?.makeFirstResponder(nil) }
                return true
            }
            if typing { return false }
        }
        // ⌘↩ and ⌘S are the dialog's or the editor's: create, save.
        if model.textInputActive, stroke != .escape, stroke != KeyStroke("CR", .command),
           stroke != KeyStroke("s", .command)
        {
            return false
        }
        return model.handle(stroke)
    }
}

extension KeyStroke {
    /// Maps an AppKit key event to vim notation. Characters come out shifted (`G`, `?`); control and command combos
    /// use the unmodified character (`<C-w>`, `<D-1>`).
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var modifiers: Modifiers = []
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.shift) { modifiers.insert(.shift) }

        if let named = KeyStroke.namedKeyCodes[event.keyCode] {
            self.init(named, modifiers)
            return
        }
        let useUnmodified = modifiers.contains(.control) || modifiers.contains(.command) || modifiers.contains(.option)
        guard let characters = useUnmodified ? event.charactersIgnoringModifiers : event.characters,
              characters.count == 1
        else { return nil }
        self.init(characters, modifiers)
    }

    static let namedKeyCodes: [UInt16: String] = [
        53: "Esc", 36: "CR", 76: "CR", 48: "Tab", 49: "Space", 51: "BS", 117: "Del",
        126: "Up", 125: "Down", 123: "Left", 124: "Right", 115: "Home", 119: "End", 116: "PageUp", 121: "PageDown",
    ]
}
