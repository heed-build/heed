import HeedCore
import SwiftUI

// The right stack of an Insights or Recall page (boards review3 sections 6 and 7): the object's own island, a clamped
// island of the rest, and the actions dock at the foot. The islands take the height of what they hold; the clamped
// one stops above the dock and scrolls, fading where it is cut.
//
//     InsightsStack(actions: InsightsDock.ledger(...), dock: { ActionsDock(...) { _ in EmptyView() } }) {
//         the entry's island content
//     } clamped: {
//         Decisions, Numbers, Files
//     }

/// The stack's width, the same as the Sessions dock's body (boards: 400).
enum InsightsStackLayout {
    static let width: CGFloat = 400
    /// The room the clamped island leaves under it for the dock: the tab, the body and the gap above them.
    static func reserve(for actions: [DockAction]) -> CGFloat {
        CGFloat(ActionsDockLayout.tabHeight
            + ActionsDockLayout.height(plan: ActionsDockLayout.plan(actions), input: false)) + Theme.gap
    }
}

struct InsightsStack<Entry: View, Clamped: View, Dock: View>: View {
    let actions: [DockAction]
    @ViewBuilder var dock: Dock
    @ViewBuilder var entry: Entry
    @ViewBuilder var clamped: Clamped

    var body: some View {
        VStack(spacing: Theme.gap) {
            entry
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .island()
            ClampedIsland { clamped }
        }
        .padding(.bottom, InsightsStackLayout.reserve(for: actions))
        .frame(maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) { dock }
        .frame(width: InsightsStackLayout.width)
    }
}

/// An island that is as tall as what it holds, up to what the stack offers it, and scrolls beyond that. Where content
/// is cut at the foot it fades, so a cut line never reads as a whole one.
struct ClampedIsland<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var natural: CGFloat = 0
    @State private var shown: CGFloat = 0

    private var overflowing: Bool { natural > shown + 1 && shown > 0 }

    var body: some View {
        ListScroll {
            VStack(alignment: .leading, spacing: 14) { content }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: NaturalHeight.self, value: proxy.size.height)
                })
        }
        .frame(maxHeight: natural > 0 ? natural : nil)
        .background(GeometryReader { proxy in
            Color.clear.preference(key: ShownHeight.self, value: proxy.size.height)
        })
        .onPreferenceChange(NaturalHeight.self) { natural = $0 }
        .onPreferenceChange(ShownHeight.self) { shown = $0 }
        .mask {
            VStack(spacing: 0) {
                Rectangle()
                if overflowing {
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 36)
                }
            }
        }
        .island()
        .axID("insights-clamped")
    }
}

private struct NaturalHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct ShownHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

extension ActionsDock where Under == EmptyView {
    /// A dock with nothing under its tab line: the Insights and Recall pages.
    init(tab: DockTab?, actions: [DockAction], target: CommandTarget? = nil) {
        self.init(tab: tab, actions: actions, target: target, tabAction: nil, under: { _ in EmptyView() })
    }
}

/// A heading inside a stack island: its title, and at the right a quiet note (a count, a total).
struct StackTitle: View {
    let title: String
    var note: String?

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(Theme.ui(CalmType.sectionTitle)).foregroundStyle(Theme.fg)
            Spacer(minLength: 8)
            if let note { Text(note).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1) }
        }
    }
}

/// A page's detail island with the dock under it: for a detail that scrolls as one island (a Mindmap node, a Standup
/// report, an Audit action, a call). The island takes the height the dock leaves.
struct DockedIsland<Content: View>: View {
    let tab: DockTab?
    let actions: [DockAction]
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: Theme.gap) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .island()
            ActionsDock(tab: tab, actions: actions)
        }
    }
}
