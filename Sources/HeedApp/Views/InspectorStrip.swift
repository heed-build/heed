import HeedCore
import SwiftUI

/// The right rail while `zi` hides it: a slim strip of glyphs, a dot on the ones with news, and the collapse glyph that
/// brings the rail back (board rail-f). What is hiding stays visible; a click on a glyph opens the rail.
struct InspectorStrip: View {
    static let width: CGFloat = 64

    @Environment(AppModel.self) private var model

    var body: some View {
        let news = model.railNews
        VStack(spacing: 2) {
            Image(systemName: "sidebar.right").font(.system(size: 13))
                .foregroundStyle(Theme.fg3)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
                .tap(radius: 8) { model.toggleInspector() }
                .help("Expand (\(model.keyText(for: "inspector.toggle")))")
                .axID("inspector-strip-toggle")
                .padding(.bottom, 6)
            if model.currentSession?.chat == nil {
                glyph("text.alignleft", "Summary", news: news.summary)
                glyph("arrow.triangle.branch", "Pull requests", news: news.pulls)
                glyph("smallcircle.filled.circle", "Issues", news: news.issues)
                glyph("bolt", "Helpers", news: news.helpers)
            } else {
                glyph("bubble.left", "Chat", news: false)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 10)
        .frame(width: Self.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .flatIsland()
        .axID("inspector-strip")
    }

    private func glyph(_ symbol: String, _ title: String, news: Bool) -> some View {
        Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(Theme.fg3)
            .frame(maxWidth: .infinity).frame(height: 40)
            .overlay(alignment: .topTrailing) {
                if news { Circle().fill(Theme.filter).frame(width: 6, height: 6).padding(.top, 8).padding(.trailing, 9)
                }
            }
            .contentShape(Rectangle())
            .tap(radius: 9) { model.toggleInspector() }
            .help(news ? "\(title): news. Show the rail" : "\(title). Show the rail")
            .padding(.horizontal, 8)
    }
}
