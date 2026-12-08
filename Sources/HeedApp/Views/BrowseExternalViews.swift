import HeedCore
import SwiftUI

/// What marks work from an external contributor (`BrowseOrigin`): a glyph and the word on its row, and a banner that
/// stays at the top of its reader. Both say it plainly and add no weight to the list.
struct BrowseExternalMark: View {
    @Environment(AppModel.self) private var model
    let item: BrowseItem

    var body: some View {
        if let info = model.browseOrigin(item).external {
            HStack(spacing: 4) {
                Image(systemName: "person.badge.shield.exclamationmark").font(.system(size: 9.5))
                Text(BrowseOrigin.External.marker).font(Theme.ui(11.5))
            }
            .foregroundStyle(Theme.ask).fixedSize()
            .help("\(info.why). heed reads it and runs nothing from it.")
        }
    }
}

/// The banner at the top of an external item's reader: who, what heed does, and for a pull request how its branch is
/// checked out. Not dismissible: it is a fact about the item.
struct BrowseExternalBanner: View {
    @Environment(AppModel.self) private var model
    let item: BrowseItem

    var body: some View {
        if let info = model.browseOrigin(item).external {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "person.badge.shield.exclamationmark").font(.system(size: 13))
                    .foregroundStyle(Theme.ask)
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(info.banner(item.kind), id: \.self) { line in
                        Text(line).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(Theme.wellFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line))
            .accessibilityElement(children: .combine)
        }
    }
}
