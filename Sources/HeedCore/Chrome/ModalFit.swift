import CoreGraphics

/// How tall a modal's body is. A card hugs its content and scrolls only when the window cannot show all of it: a scroll
/// view takes every point it is offered, so one put around a short body makes the card as tall as the window and leaves
/// the content floating in it. The body is measured at its natural height and this decides what the card gives it.
public enum ModalFit {
    /// What the card's header, footer and the margins around it take of the window's height.
    public static let chrome: CGFloat = 140
    /// The least a body is given, however short the window.
    public static let floor: CGFloat = 120

    /// The most a body may be tall in a card allowed `cardMaxHeight`.
    public static func available(cardMaxHeight: CGFloat) -> CGFloat {
        max(floor, cardMaxHeight - chrome)
    }

    /// The height the body takes: its own, up to `available`.
    public static func height(content: CGFloat, available: CGFloat) -> CGFloat {
        max(0, min(content, available))
    }

    /// Whether the body must scroll: only when it is taller than what is available.
    public static func scrolls(content: CGFloat, available: CGFloat) -> Bool {
        content > available
    }
}
