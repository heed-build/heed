import Foundation

/// The three sizes of the one centred modal (design/system "Modals"): a confirm, a form, a wide tool. Never full-screen
/// and never an edge sheet: a modal always leaves `margin` of the app showing on each side.
public enum ModalSize: Equatable, Sendable {
    /// A confirm or a short question.
    case small
    /// A dialog of fields: Start work, the first run, the approvals sheet.
    case form
    /// A tool or a reference: the diff, the keyboard.
    case wide

    /// The app left showing on each side of the card.
    public static let margin: CGFloat = 24
    /// The window never gives a card less than this, however small it gets.
    public static let floor: CGFloat = 360
    /// The scrim over the inert app: about 70% black.
    public static let scrimOpacity: Double = 0.7

    /// The width wanted when the window has room: small 420, form 880, wide 1260 (1160 to 1260 by the window).
    public var ideal: CGFloat {
        switch self {
        case .small: 420
        case .form: 880
        case .wide: 1260
        }
    }

    /// The card's width in a window `available` points wide.
    public func width(in available: CGFloat) -> CGFloat {
        max(Self.floor, min(ideal, available - 2 * Self.margin))
    }
}
