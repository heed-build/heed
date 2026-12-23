import AppKit
import HeedCore

/// The AppKit side of Zen's window: reading and setting the frame, the pin (floating level), and nothing else. The
/// decisions are `ZenWindowState` and `ZenWindow` in HeedCore; this only applies them.
@MainActor
enum ZenWindowShim {
    private static var window: NSWindow? {
        NSApp.windows.first { $0.identifier == AppModel.mainWindowID }
    }

    /// What the window's collection behaviour was before the pin changed it, so unpinning puts it back.
    private static var behaviourBeforePin: NSWindow.CollectionBehavior?

    static var frame: ZenRect? { window.map { rect($0.frame) } }

    /// The visible frame (below the menu bar, above the Dock) of the screen the window is on, else the main screen.
    static var visible: ZenRect? {
        (window?.screen ?? NSScreen.main).map { rect($0.visibleFrame) }
    }

    static func setFrame(_ frame: ZenRect, animated: Bool) {
        guard let window else { return }
        let target = NSRect(x: frame.x, y: frame.y, width: frame.width, height: frame.height)
        // 200 ms, as the design has it; no animation under Reduce Motion.
        let animate = animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if animate {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                window.animator().setFrame(target, display: true)
            }
        } else {
            window.setFrame(target, display: true)
        }
    }

    /// Floating above other apps' windows, and over a full-screen app's Space. Untested on a Mac: see the Zen docs.
    static func setPinned(_ pinned: Bool) {
        guard let window else { return }
        if pinned {
            if behaviourBeforePin == nil { behaviourBeforePin = window.collectionBehavior }
            window.level = .floating
            var behaviour = window.collectionBehavior
            behaviour.remove(.fullScreenPrimary)
            behaviour.formUnion([.canJoinAllSpaces, .fullScreenAuxiliary])
            window.collectionBehavior = behaviour
        } else {
            window.level = .normal
            if let before = behaviourBeforePin { window.collectionBehavior = before }
            behaviourBeforePin = nil
        }
    }

    private static func rect(_ frame: NSRect) -> ZenRect {
        ZenRect(x: frame.origin.x, y: frame.origin.y, width: frame.size.width, height: frame.size.height)
    }
}
