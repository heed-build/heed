import HeedCore
import SwiftUI

// The one icon button. A control whose face is a glyph and nothing else is an `IconButton` (or an `IconMenu` when it
// opens a menu), never an `Image` with a tap on it: `IconButtonGuardTests` fails the second. Size, weight, radius,
// hover, press, disabled and the tooltip are decided here, not per site.
//
// - Sizes (`IconButtonSpec`): inline 24 / 11 pt for chips, rows and banners; regular 28 / 13 pt for the header of a
//   rail, card, pane or modal; prominent 32 / 14 pt for a page header. Medium weight, no circles. The frame is the
//   whole hit target.
// - Styles: `.quiet` has no chrome until the pointer is over it; `.bordered` is the primary action of a row (the raised
//   fill and a hairline). Bordered is for one control a row; everything else is quiet.
// - The title is required, so a button cannot ship without a tooltip. With a `command` the tooltip is "title (key)",
//   the key as the live keymap has it.

typealias IconSize = IconButtonSpec.Size

enum IconStyle { case quiet, bordered }

/// What a glyph button looks like with no action: the symbol at its size, in a frame and, when bordered, a fill and a
/// hairline. A menu's label wears it too.
struct IconGlyph: View {
    let symbol: String
    var size: IconSize = .regular
    var style: IconStyle = .quiet
    var tint: Color?
    var busy = false
    var spinning = false

    var body: some View {
        let radius = IconButtonSpec.radius(size)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let side = IconButtonSpec.frame(size)
        Group {
            if busy {
                ProgressView().controlSize(.mini).scaleEffect(0.8)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: IconButtonSpec.glyph(size), weight: .medium))
                    .symbolEffect(.rotate, isActive: spinning)
            }
        }
        .foregroundStyle(tint ?? (style == .bordered ? Theme.fg2 : Theme.fg3))
        .frame(width: side, height: side)
        .background {
            if let tint { shape.fill(tint.opacity(0.14)) } else if style == .bordered { shape.fill(Theme.raised) }
        }
        .overlay { if style == .bordered { shape.strokeBorder(Theme.hairline2, lineWidth: 1) } }
        .contentShape(Rectangle())
    }
}

/// Press, disabled and hover for every icon button: the shared wash (over the fill when bordered), dimmed to 0.6
/// while pressed and 0.4 while disabled, and the focus ring where the button owns the keyboard.
struct IconButtonStyle: ButtonStyle {
    var size: IconSize = .regular
    var style: IconStyle = .quiet

    func makeBody(configuration: Configuration) -> some View {
        IconButtonBody(configuration: configuration, size: size, style: style)
    }

    struct IconButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let size: IconSize
        let style: IconStyle
        @Environment(\.isEnabled) private var enabled
        @Environment(\.isFocused) private var focused

        var body: some View {
            let radius = IconButtonSpec.radius(size)
            configuration.label
                .heedHover(radius: radius, placement: style == .bordered ? .over : .behind)
                .heedFocusRing(focused, radius: radius)
                .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
        }
    }
}

struct IconButton: View {
    @Environment(AppModel.self) private var model
    let symbol: String
    let title: String
    var command: String?
    var arguments: [String] = []
    var scope: String?
    var target: CommandTarget?
    var size: IconSize = .regular
    var style: IconStyle = .quiet
    var tint: Color?
    var busy = false
    var spinning = false
    var axName: String?
    var action: (() -> Void)?

    /// `command` names the key shown in the tooltip; with no `action` a click runs it as the key would.
    init(
        _ symbol: String, _ title: String, command: String? = nil, arguments: [String] = [], scope: String? = nil,
        target: CommandTarget? = nil, size: IconSize = .regular, style: IconStyle = .quiet, tint: Color? = nil,
        busy: Bool = false,
        spinning: Bool = false, ax: String? = nil, action: (() -> Void)? = nil
    ) {
        self.symbol = symbol
        self.title = title
        self.command = command
        self.arguments = arguments
        self.scope = scope
        self.target = target
        self.size = size
        self.style = style
        self.tint = tint
        self.busy = busy
        self.spinning = spinning
        axName = ax
        self.action = action
    }

    var body: some View {
        Button {
            if let action {
                action()
            } else if let command {
                model.clickHint(CommandInvocation(name: command, arguments: arguments, target: target))
            }
        } label: {
            IconGlyph(symbol: symbol, size: size, style: style, tint: tint, busy: busy, spinning: spinning)
        }
        .buttonStyle(IconButtonStyle(size: size, style: style))
        .help(IconButtonSpec.tooltip(title: title, key: command.map(key)))
        .accessibilityLabel(title)
        .modifier(OptionalAXID(id: axName))
    }

    private func key(_ command: String) -> String {
        scope.map { model.keyText(for: command, in: $0) } ?? model.keyText(for: command)
    }
}

/// A button that opens a menu, in the same face. In a shot the system menu does not render offscreen, so the glyph
/// stands in.
struct IconMenu<Content: View>: View {
    @Environment(AppModel.self) private var model
    let symbol: String
    let title: String
    var command: String?
    var scope: String?
    var size: IconSize = .regular
    var style: IconStyle = .quiet
    var tint: Color?
    var axName: String?
    @ViewBuilder var content: () -> Content

    init(
        _ symbol: String, _ title: String, command: String? = nil, scope: String? = nil, size: IconSize = .regular,
        style: IconStyle = .quiet, tint: Color? = nil, ax: String? = nil, @ViewBuilder content: @escaping () -> Content
    ) {
        self.symbol = symbol
        self.title = title
        self.command = command
        self.scope = scope
        self.size = size
        self.style = style
        self.tint = tint
        axName = ax
        self.content = content
    }

    var body: some View {
        let glyph = IconGlyph(symbol: symbol, size: size, style: style, tint: tint)
        Group {
            if ShotMode.active {
                glyph
            } else {
                Menu(content: content) { glyph }
                    .menuStyle(.button).buttonStyle(IconButtonStyle(size: size, style: style))
                    .menuIndicator(.hidden).fixedSize()
            }
        }
        .help(IconButtonSpec.tooltip(
            title: title,
            key: command
                .map { command in scope.map { model.keyText(for: command, in: $0) } ?? model.keyText(for: command) }
        ))
        .accessibilityLabel(title)
        .modifier(OptionalAXID(id: axName))
    }
}

private struct OptionalAXID: ViewModifier {
    let id: String?

    @ViewBuilder func body(content: Content) -> some View {
        if let id { content.axID(id) } else { content }
    }
}
