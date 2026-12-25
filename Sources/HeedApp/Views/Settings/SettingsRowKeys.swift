import AppKit
import HeedCore
import SwiftUI

// What lets the Settings keys work on any page: each row says where it is and what its control is (preferences the
// window collects into `SettingsRowFocus`), and draws the quiet ring when it is the one the keys are on.

extension EnvironmentValues {
    /// The row a control sits in (`SettingsSearchSpot.key`), for the control to say what it is.
    @Entry var settingsRowID: String?
    /// The row the keys are on.
    @Entry var settingsFocusedRow: String?
}

/// A row as drawn: its key, its label, and where it is in the scrolled pane.
struct SettingsRowMark: Equatable {
    let key: String
    let label: String
    let minY: CGFloat
}

struct SettingsRowMarksKey: PreferenceKey {
    static let defaultValue: [SettingsRowMark] = []

    static func reduce(value: inout [SettingsRowMark], nextValue: () -> [SettingsRowMark]) {
        value += nextValue()
    }
}

/// What each row's control is, by row key.
struct SettingsControlsKey: PreferenceKey {
    static let defaultValue: [String: SettingsRowControl] = [:]

    static func reduce(value: inout [String: SettingsRowControl], nextValue: () -> [String: SettingsRowControl]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// The row reports itself: its key and label, and its place in the pane.
    func settingsRowMark(key: String, label: String) -> some View {
        background {
            GeometryReader { geometry in
                Color.clear.preference(key: SettingsRowMarksKey.self, value: [SettingsRowMark(
                    key: key, label: label, minY: geometry.frame(in: .named(SettingsView.scrollSpace)).minY
                )])
            }
        }
    }

    /// A control says what it is, for the row it sits in.
    func settingsControl(_ control: SettingsRowControl) -> some View {
        modifier(SettingsControlReport(control: control))
    }
}

private struct SettingsControlReport: ViewModifier {
    @Environment(\.settingsRowID) private var row
    let control: SettingsRowControl

    func body(content: Content) -> some View {
        if let row {
            content.preference(key: SettingsControlsKey.self, value: [row: control])
        } else {
            content
        }
    }
}

/// The one quiet focus ring: a lifted fill and a grey edge, inset in the card so it clears the rows around it. A click
/// on the row puts the keys on it.
struct SettingsRowRing: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.settingsFocusedRow) private var focused
    let key: String

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        content
            .background {
                if focused == key {
                    Sunken(radius: 10).padding(.horizontal, 4).padding(.vertical, 3)
                }
            }
            .overlay {
                if focused == key {
                    shape.strokeBorder(Theme.fg4, lineWidth: 1.5).padding(.horizontal, 4).padding(.vertical, 3)
                        .allowsHitTesting(false)
                }
            }
            .simultaneousGesture(TapGesture().onEnded { model.settingsRows.focus(key) })
    }
}

/// What marks the Settings window's search field among its text fields: ⎋ in it clears the search.
enum SettingsWindow {
    static let searchField = "settings.search"
}

/// The Settings window, held weakly for its keys.
@MainActor final class WindowBox {
    weak var window: NSWindow?
}

/// Hands the window a view is in to `found`, once it has one.
struct WindowReader: NSViewRepresentable {
    let found: (NSWindow?) -> Void

    func makeNSView(context _: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in found(view?.window) }
        return view
    }

    func updateNSView(_ view: NSView, context _: Context) {
        DispatchQueue.main.async { [weak view] in found(view?.window) }
    }
}

/// The Settings window's status card: the mode pill, where you are, at most two hints and the position.
struct SettingsStatusBar: View {
    let card: SettingsStatus.Card

    var body: some View {
        // The same two columns as the main bar: what Settings has to say needs only the left and the right.
        HStack(spacing: 0) {
            HStack(spacing: 16) {
                ModePill(text: card.pill, color: color)
                StatusSeparator()
                Text(card.crumb).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
                    .lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: CGFloat(StatusBarLadder.gap))
            HStack(spacing: 22) {
                ForEach(Array(card.hints.enumerated()), id: \.offset) { _, hint in
                    HStack(spacing: 6) {
                        if !hint.key.isEmpty { StatusKeycap(text: hint.key) }
                        Text(hint.label)
                    }
                    .lineLimit(1).fixedSize()
                }
                if !card.position.isEmpty { Text(card.position).foregroundStyle(Theme.fg2) }
            }
            .opacity(StatusCard.hintOpacity)
        }
        .padding(.horizontal, CGFloat(StatusBarLadder.padding))
        .font(Theme.ui(12.5))
        .foregroundStyle(Theme.fg3)
        .frame(height: CGFloat(Gutters.stripHeight))
        .padding(.top, CGFloat(Gutters.islandsToStrip - Gutters.gap))
        .axID("settings-status")
    }

    private var color: Color {
        switch card.pill {
        case "FILTER": Theme.filter
        case "HINT": Theme.hint
        default: Theme.modeColor(ModeName.normal)
        }
    }
}
