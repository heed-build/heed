import AppKit
import HeedCore
import Observation

/// Puts the window's close, minimise and zoom buttons on the top bar's centre line (`TitleBarGeometry` has the
/// numbers) and keeps them there: the system lays them out for its own, shorter titlebar again on resize, full screen,
/// appearance change and restore. The titlebar view itself is made the bar's height, so the native drag area and the
/// double-click to zoom or minimise (the system's setting) cover the whole bar.
@MainActor
@Observable
final class TitleBarButtons {
    static let shared = TitleBarButtons()

    /// In full screen macOS hides the buttons, and the tabs close up.
    private(set) var fullScreen = false

    @ObservationIgnored private weak var window: NSWindow?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var appearance: NSKeyValueObservation?

    func attach(_ window: NSWindow) {
        guard self.window !== window else { return apply() }
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        self.window = window
        fullScreen = window.styleMask.contains(.fullScreen)
        let names: [Notification.Name] = [
            NSWindow.didResizeNotification, NSWindow.didEndLiveResizeNotification,
            NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification,
            NSWindow.didChangeScreenNotification, NSWindow.didBecomeKeyNotification,
            NSWindow.didDeminiaturizeNotification, NSWindow.didExposeNotification,
        ]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(
                forName: name, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    if name == NSWindow.didEnterFullScreenNotification { self?.fullScreen = true }
                    if name == NSWindow.didExitFullScreenNotification { self?.fullScreen = false }
                    self?.apply()
                }
            })
        }
        appearance = window.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor in self?.apply() }
        }
        apply()
        // The system lays the buttons out once more after the window is shown; place them after that too.
        DispatchQueue.main.async { [weak self] in self?.apply() }
    }

    private func apply() {
        guard let window, !window.styleMask.contains(.fullScreen),
              let close = window.standardWindowButton(.closeButton),
              let bar = close.superview,
              let container = bar.superview
        else { return }
        let width = container.frame.width
        let height = container.superview?.frame.height ?? window.frame.height
        let frame = TitleBarGeometry.titlebarFrame(windowWidth: width, windowHeight: height)
        let target = NSRect(x: frame.x, y: frame.y, width: frame.width, height: frame.height)
        if container.frame != target { container.frame = target }
        if bar.frame.size != target.size { bar.frame = NSRect(origin: .zero, size: target.size) }
        let kinds: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
        for (index, kind) in kinds.enumerated() {
            guard let button = window.standardWindowButton(kind) else { continue }
            let origin = TitleBarGeometry.buttonOrigin(index)
            let point = NSPoint(x: origin.x, y: origin.y)
            if button.frame.origin != point { button.setFrameOrigin(point) }
        }
    }
}
