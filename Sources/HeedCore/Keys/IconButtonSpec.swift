import CoreGraphics

/// The numbers and words of heed's one icon button (`Sources/HeedApp/Theme/IconButton.swift` draws it). Pure, so a test
/// pins them: three sizes, one weight, and a tooltip that always names the key a command is bound to.
public enum IconButtonSpec {
    public enum Size: CaseIterable, Sendable {
        /// Inside a chip, tab, row or banner.
        case inline
        /// The header of a rail, card, pane or modal.
        case regular
        /// A page header.
        case prominent
    }

    /// The square a button occupies, and the whole of its hit target.
    public static func frame(_ size: Size) -> CGFloat {
        switch size {
        case .inline: 24
        case .regular: 28
        case .prominent: 32
        }
    }

    /// The glyph's point size (always medium weight).
    public static func glyph(_ size: Size) -> CGFloat {
        switch size {
        case .inline: 11
        case .regular: 13
        case .prominent: 14
        }
    }

    public static func radius(_ size: Size) -> CGFloat {
        size == .inline ? 6 : 8
    }

    /// The tooltip: the title, then the key of the command it runs as the keymap has it now. No key, or an unbound
    /// one (empty), leaves the title alone.
    public static func tooltip(title: String, key: String?) -> String {
        guard let key, !key.isEmpty else { return title }
        return "\(title) (\(key))"
    }
}
