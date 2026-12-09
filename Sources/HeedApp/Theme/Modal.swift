import HeedCore
import SwiftUI

// The one modal (design/system "Modals"). A centred card over a scrim, the app behind it inert. Header: the title on
// the left; on the right the mode chip when the dialog owns a mode, then a close glyph. Footer: the dialog's own key
// hints on the left (keys always shown: a dialog is about its keys), the secondary then the primary action on the
// right. Esc closes through the dialog's own command, as it always has. Menus, popovers and tooltips are not modals:
// they stay anchored to what opened them.
//
//   HeedModal(title: "Start work", chip: ModalChip("INSERT", Theme.done), size: .form, hints: hints, onClose: cancel) {
//       fields
//   } actions: {
//       Button("Cancel") {}.buttonStyle(.calm(.secondary)); Button("Start") {}.buttonStyle(.calm(.primary))
//   }

/// The mode a dialog owns, in its colour.
struct ModalChip {
    let text: String
    let color: Color

    init(_ text: String, _ color: Color) {
        self.text = text
        self.color = color
    }
}

/// The scrim and the card, centred. `onClose` runs for the close glyph and, with `dismissOnScrim`, for a click on the
/// scrim.
struct HeedModal<Trailing: View, Content: View, Actions: View>: View {
    let title: String
    var subtitle: String?
    var chip: ModalChip?
    var size: ModalSize = .form
    var hints: [StatusHint] = []
    var dismissOnScrim = true
    var scrolls = true
    /// The card is as tall as the window allows and its content fills it (the diff), instead of as tall as its content.
    var fillsHeight = false
    let onClose: () -> Void
    let trailing: Trailing
    let content: Content
    let actions: Actions

    init(
        title: String, subtitle: String? = nil, chip: ModalChip? = nil, size: ModalSize = .form,
        hints: [StatusHint] = [], dismissOnScrim: Bool = true, scrolls: Bool = true, onClose: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content,
        @ViewBuilder actions: () -> Actions
    ) {
        self.title = title
        self.subtitle = subtitle
        self.chip = chip
        self.size = size
        self.hints = hints
        self.dismissOnScrim = dismissOnScrim
        self.scrolls = scrolls
        self.onClose = onClose
        self.trailing = trailing()
        self.content = content()
        self.actions = actions()
    }

    /// This modal with its card filling the window's height.
    func filling() -> Self {
        var copy = self
        copy.fillsHeight = true
        return copy
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.opacity(ModalSize.scrimOpacity)
                    .contentShape(Rectangle())
                    // hover-exempt: the scrim: a click away closes, it is not a control
                    .onTapGesture { if dismissOnScrim { onClose() } }
                ModalCard(
                    title: title, subtitle: subtitle, chip: chip, hints: hints, scrolls: scrolls && !fillsHeight,
                    maxHeight: geometry.size.height - 2 * ModalSize.margin, fillsHeight: fillsHeight,
                    onClose: onClose, trailing: { trailing }, content: { content }, actions: { actions }
                )
                .frame(width: size.width(in: geometry.size.width))
            }
        }
    }
}

extension HeedModal where Trailing == EmptyView {
    init(
        title: String, subtitle: String? = nil, chip: ModalChip? = nil, size: ModalSize = .form,
        hints: [StatusHint] = [], dismissOnScrim: Bool = true, scrolls: Bool = true, onClose: @escaping () -> Void,
        @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions
    ) {
        self.init(
            title: title, subtitle: subtitle, chip: chip, size: size, hints: hints, dismissOnScrim: dismissOnScrim,
            scrolls: scrolls, onClose: onClose, trailing: { EmptyView() }, content: content, actions: actions
        )
    }
}

extension HeedModal where Actions == EmptyView {
    init(
        title: String, subtitle: String? = nil, chip: ModalChip? = nil, size: ModalSize = .form,
        hints: [StatusHint] = [], dismissOnScrim: Bool = true, scrolls: Bool = true, onClose: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title, subtitle: subtitle, chip: chip, size: size, hints: hints, dismissOnScrim: dismissOnScrim,
            scrolls: scrolls, onClose: onClose, trailing: trailing, content: content, actions: { EmptyView() }
        )
    }
}

extension HeedModal where Trailing == EmptyView, Actions == EmptyView {
    init(
        title: String, subtitle: String? = nil, chip: ModalChip? = nil, size: ModalSize = .form,
        hints: [StatusHint] = [], dismissOnScrim: Bool = true, scrolls: Bool = true, onClose: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title, subtitle: subtitle, chip: chip, size: size, hints: hints, dismissOnScrim: dismissOnScrim,
            scrolls: scrolls, onClose: onClose, trailing: { EmptyView() }, content: content, actions: { EmptyView() }
        )
    }
}

/// The card alone, with no scrim: what `HeedModal` centres, and what Start work draws in its own panel over other apps.
struct ModalCard<Trailing: View, Content: View, Actions: View>: View {
    let title: String
    var subtitle: String?
    var chip: ModalChip?
    var hints: [StatusHint] = []
    var scrolls = true
    /// The most the card may be tall; `nil` lets it be as tall as its content.
    var maxHeight: CGFloat?
    var fillsHeight = false
    let onClose: () -> Void
    let trailing: Trailing
    let content: Content
    let actions: Actions

    init(
        title: String, subtitle: String? = nil, chip: ModalChip? = nil, hints: [StatusHint] = [], scrolls: Bool = true,
        maxHeight: CGFloat? = nil, fillsHeight: Bool = false, onClose: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions
    ) {
        self.fillsHeight = fillsHeight
        self.title = title
        self.subtitle = subtitle
        self.chip = chip
        self.hints = hints
        self.scrolls = scrolls
        self.maxHeight = maxHeight
        self.onClose = onClose
        self.trailing = trailing()
        self.content = content()
        self.actions = actions()
    }

    private static var radius: CGFloat { 16 }

    var body: some View {
        VStack(spacing: 0) {
            header
            Theme.hairline.frame(height: 1)
            if scrolls, let maxHeight {
                // As tall as the content, and scrolling only when the window is shorter than that.
                ModalBody(available: ModalFit.available(cardMaxHeight: maxHeight)) { content }
            } else if fillsHeight {
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                content
            }
            if !hints.isEmpty || Actions.self != EmptyView.self {
                Theme.hairline.frame(height: 1)
                footer
            }
        }
        .frame(height: fillsHeight ? maxHeight : nil)
        .island(radius: Self.radius, material: .thick)
        .shadow(color: Theme.shadow(0.5), radius: 30)
        // A click on the card where nothing answers it stays in the card: it never reaches the scrim.
        .contentShape(Rectangle())
        // hover-exempt: shield: keeps a click in the dialog
        .onTapGesture {}
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text(title).font(Theme.ui(CalmType.modalTitle)).foregroundStyle(Theme.fg).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle { Text(subtitle).font(Theme.ui(13)).foregroundStyle(Theme.fg3).lineLimit(1) }
            Spacer(minLength: 12)
            trailing
            if let chip { ModePill(text: chip.text, color: chip.color).axID("modal-mode") }
            Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.fg2)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Theme.raised))
                .contentShape(Circle())
                .tap(radius: 14) { onClose() }
                .help("Close")
                .axID("modal-close")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .frame(minHeight: 60)
    }

    private var footer: some View {
        HStack(spacing: 18) {
            ForEach(Array(hints.enumerated()), id: \.offset) { _, hint in
                HStack(spacing: 7) {
                    HStack(spacing: 3) {
                        ForEach(Array(hint.key.split(separator: " ").enumerated()), id: \.offset) { _, part in
                            KeyCap(text: String(part), always: true)
                        }
                    }
                    Text(hint.label).foregroundStyle(Theme.fg3)
                }
                .fixedSize()
            }
            Spacer(minLength: 12)
            HStack(spacing: 10) { actions }
        }
        .font(Theme.ui(12.5))
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }
}

extension ModalCard where Trailing == EmptyView {
    init(
        title: String, subtitle: String? = nil, chip: ModalChip? = nil, hints: [StatusHint] = [], scrolls: Bool = true,
        maxHeight: CGFloat? = nil, onClose: @escaping () -> Void, @ViewBuilder content: () -> Content,
        @ViewBuilder actions: () -> Actions
    ) {
        self.init(
            title: title, subtitle: subtitle, chip: chip, hints: hints, scrolls: scrolls, maxHeight: maxHeight,
            fillsHeight: false, onClose: onClose, trailing: { EmptyView() }, content: content, actions: actions
        )
    }
}

/// A modal's body at its own height: measured, and put in a scroll only when it is taller than `available`. The scroll
/// view is never there for a short body, because it would take all the height it is offered (`ModalFit`).
private struct ModalBody<Content: View>: View {
    let available: CGFloat
    @ViewBuilder let content: Content
    @State private var measured: CGFloat = 0

    var body: some View {
        let natural = content
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measured = $0 }
        if ModalFit.scrolls(content: measured, available: available) {
            ListScroll { natural }
                .scrollIndicators(.never)
                .frame(height: ModalFit.height(content: measured, available: available))
        } else {
            natural
        }
    }
}
