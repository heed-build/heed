import HeedCore
import SwiftUI

/// What marks work from an external contributor (`BrowseOrigin`): a glyph and the word on its row, and a banner that
/// stays at the top of its reader. Both say it plainly and add no weight to the list.
struct BrowseExternalMark: View {
    @Environment(AppModel.self) private var model
    let item: BrowseItem

    var body: some View {
        if let info = model.browseOrigin(item).external {
            ExternalMark(help: "\(info.why). heed reads it and runs nothing from it.")
        }
    }
}

/// The glyph and the word, wherever work from an external contributor shows: a Browse row, a session in the rail and
/// its header, a goal's task, a Watch row. One look, so it reads the same everywhere.
struct ExternalMark: View {
    let help: String
    var word = BrowseOrigin.External.marker
    /// Violet in Browse, where it is a chip; a session's row draws it grey so violet stays "asking".
    var tint: Color = Theme.ask

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "person.badge.shield.exclamationmark").font(.system(size: 9.5))
            Text(word).font(Theme.ui(11.5))
        }
        .foregroundStyle(tint).fixedSize()
        .help(help)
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

/// The note at the top of a session's rail when it started from work by an external contributor: what heed did about
/// it then, and what it does on a reopen. Quiet: it is a fact about the session, not a thing to answer.
struct ExternalOriginNote: View {
    let origin: SessionOrigin

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            ExternalMark(help: "heed holds the setup back for work like this.")
            Text(
                "Started from work by \(origin.work.who). heed ran none of its installs or setup, and a reopen runs "
                    + "none either."
            )
            .font(Theme.ui(12)).foregroundStyle(Theme.fg2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(Theme.wellFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line))
        .accessibilityElement(children: .combine)
    }
}

/// What Start work says under the prompt when the work it starts from, or links, is an external contributor's: before
/// anything starts, what will not run, and where the way back is.
struct StartWorkExternalNotice: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            ExternalMark(help: "heed holds the setup back for work like this.", word: "")
            VStack(alignment: .leading, spacing: 2) {
                Text(text).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                Text("What was skipped is listed on the card over the agent, with Run anyway… (it asks first).")
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
