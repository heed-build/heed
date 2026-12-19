import HeedCore
import SwiftUI

/// The one filter every list shares (design/calm, "Filter control"): one 36 pt control with the search glyph, the
/// kept filters as tokens, the text, a divider and the `+` inside the same shape. The count shows only while there is
/// filter text or a kept filter ("2 of 9"); an idle field has none, the header says how many there are.
/// While it is typed in, a list under it completes fields and then values that exist in the view; the list floats,
/// so it never pushes the rows down. `/` types in it (the status bar mirrors it) and `field:value` becomes a token;
/// each view keeps its own. The text stays one string in the model, so words match as they always did.
struct FacetFilterBar: View {
    /// The control's height: the one number the field, its tokens' row and the `+` share.
    static let height: CGFloat = SessionsControls.height

    @Environment(AppModel.self) private var model
    let view: AppView
    /// A narrow column. The control looks the same; only the note after the count (`suffix`) drops under it.
    var stacked = false
    /// Narrowing the view keeps in its own state and keys (History's outcome, repo, place): shown as tokens too, each
    /// with the way to drop it.
    var kept: [KeptFilter] = []
    /// After the count: `last 30 days`.
    var suffix: String?
    /// What the count counts, said after it in the filter row: `8 ended`, `5 entries`.
    var noun: String?
    /// One piece of a field that has the surface, the glyph and the chips already (Browse's): only the typed text (or
    /// the placeholder) and the count, and no suggestion list: the field draws that under itself.
    var embedded = false
    var placeholder: String?
    /// The `+` in the field. The sessions rail leaves it out: its Filter cell opens the same menu.
    var plus = true
    /// In the Sessions rail's grid (`RailGrid`): the field's text starts at the content edge and it rounds like a well.
    var railGrid = false
    /// The kept filters are chips under the field (`SessionFilterChips`), not tokens in it: the field holds the text.
    var chipsBelow = false
    @State private var menu = false
    @State private var facet: String?

    var body: some View {
        if let scope = model.filterScope(for: view), let query = model.filterQuery(for: view) {
            let typing = model.filtering && model.view == view
            Group {
                if embedded {
                    control(scope, query, typing: typing)
                } else if stacked {
                    VStack(alignment: .leading, spacing: 6) {
                        control(scope, query, typing: typing)
                        if let suffix { Text(suffix).font(Theme.ui(12)).foregroundStyle(Theme.fg3) }
                    }
                } else {
                    HStack(spacing: 10) {
                        control(scope, query, typing: typing)
                        if let suffix { Text(suffix).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).fixedSize() }
                    }
                }
            }
            .shotRegion(.filterPill)
            // Above the rows below it, so the list lands on them.
            .zIndex(10)
        }
    }

    // MARK: Pieces

    private func control(_ scope: FilterScope, _ query: FacetQuery, typing: Bool) -> AnyView {
        let total = model.filterTotal(view)
        let narrowed = !query.isEmpty || !kept.isEmpty
        let said = noun.map { " " + $0 } ?? ""
        let reading = "\(model.filterMatches) of \(total)" + said
        if embedded {
            return AnyView(HStack(spacing: 8) {
                content(scope, query, typing: typing)
                if typing || narrowed { countSlot(reading, widest: "\(total) of \(total)" + said, lit: true) }
            }
            .contentShape(Rectangle())
            .tap { if !typing { model.perform(CommandInvocation(name: "session.filter")) } })
        }
        return AnyView(HStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Theme.fg3)
                ForEach(kept) { keptChip($0) }
                content(scope, query, typing: typing)
            }
            .padding(.leading, railGrid ? CGFloat(RailGrid.contentPad) : 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .tap { if !typing { model.perform(CommandInvocation(name: "session.filter")) } }
            if view == .sessions {
                // The rail shows a count only while something is typed: the header says how many there are. With the
                // chips below, the header's "4 of 15" is the one count.
                if !chipsBelow, let typed = FilterCount.sessions(
                    text: model.sessionFilter,
                    matches: model.filterMatches,
                    total: total
                ) {
                    countSlot(typed, widest: typed, lit: true)
                } else if chipsBelow, !typing, model.sessionFilter.trimmingCharacters(in: .whitespaces).isEmpty {
                    KeyCap(text: model.keyText(for: "session.filter"), always: true).padding(.trailing, 10)
                }
            } else if typing || narrowed {
                // Never idle: a count beside an empty field is a second number for the header's one.
                countSlot(reading, widest: "\(total) of \(total)" + said, lit: true)
            }
            if plus {
                Rectangle().fill(Theme.hairline).frame(width: 1, height: 18)
                addButton
            }
        }
        .frame(height: Self.height)
        .modifier(FieldFrame(
            on: true,
            ring: typing ? Theme.filter : nil,
            radius: railGrid ? CGFloat(RailGrid.wellRadius) : 10
        ))
        .overlay(alignment: .topLeading) {
            if typing, let list = model.filterSuggestions {
                FilterList(list: list)
                    .offset(y: Self.height + 6)
            }
        })
    }

    /// The tokens, then the text. Typing at the end of the text shows the finished tokens as tokens; the rest of the
    /// text is what is still being typed.
    @ViewBuilder private func content(_ scope: FilterScope, _ query: FacetQuery, typing: Bool) -> some View {
        let caret = model.filterCaret
        let atEnd = caret.cursor == caret.text.count
        if typing, atEnd {
            let done = query.tokens.filter { !$0.partial }
            ForEach(done) { chip($0, scope) }
            CaretText(input: EditableText(FacetQuery.unfinished(caret.text, facets: scope.facets)), caret: Theme.filter)
                .lineLimit(1)
                .frame(minWidth: 24, alignment: .leading)
        } else if typing {
            CaretText(input: caret, caret: Theme.filter).lineLimit(1)
        } else {
            if !chipsBelow { ForEach(query.tokens) { chip($0, scope) } }
            if !query.freeText.isEmpty {
                Text(query.freeText).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1)
            } else if chipsBelow || query.tokens.isEmpty, kept.isEmpty {
                Text(placeholder ?? scope.placeholder).font(Theme.ui(13)).foregroundStyle(Theme.fieldPlaceholder)
                    .lineLimit(1)
            }
        }
    }

    private func chip(_ token: FilterToken, _ scope: FilterScope) -> some View {
        let title = scope.facets.first { $0.key == token.facet }?.title.lowercased() ?? token.facet
        return FilterTokenChip(title: title, value: token.valueText) { model.removeFilter(view, token.facet) }
            .tap {
                facet = token.facet
                menu = true
            }
    }

    private func keptChip(_ item: KeptFilter) -> some View {
        FilterTokenChip(title: item.title, value: item.value, remove: item.drop)
    }

    /// The count in a slot as wide as its longest reading ("9 of 9"), so "9" and "2 of 9" take the same room.
    private func countSlot(_ reading: String, widest: String, lit: Bool) -> some View {
        Text(widest).hidden()
            .overlay(alignment: .trailing) { Text(reading).foregroundStyle(lit ? Theme.fg2 : Theme.fg3) }
            .font(Theme.ui(12.5).monospacedDigit())
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10)
    }

    private var addButton: some View {
        IconButton("line.3.horizontal.decrease", "Add a filter, or type field:value. ⇥ completes it.") {
            facet = nil
            menu = true
        }
        .popover(isPresented: $menu, arrowEdge: .bottom) {
            FilterMenu(view: view, facet: $facet).environment(model)
        }
    }
}

/// The field's own surface, or none when a card around it has one.
private struct FieldFrame: ViewModifier {
    let on: Bool
    let ring: Color?
    var radius: CGFloat = 10

    func body(content: Content) -> some View {
        if on { content.fieldSurface(radius: radius, ring: ring) } else { content }
    }
}

/// The completion list under the field: a heading, the lines (field or value, with what it is or how many rows hold
/// it) and the keys. A click takes a line; ⇥ takes the chosen one.
struct FilterList: View {
    @Environment(AppModel.self) private var model
    let list: FilterSuggestions

    var body: some View {
        let chosen = model.chosenFilterIndex(in: list)
        VStack(alignment: .leading, spacing: 0) {
            Text(list.heading).font(Theme.ui(11.5, weight: .medium)).foregroundStyle(Theme.fg2)
                .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 4)
            ForEach(Array(list.items.enumerated()), id: \.element.id) { index, item in
                HStack(spacing: 9) {
                    Text(item.title).font(Theme.mono(12.5)).foregroundStyle(Theme.fg).lineLimit(1)
                    if !item.detail.isEmpty {
                        Text(item.detail).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    if let count = item.count { Text("\(count)").font(Theme.ui(12)).foregroundStyle(Theme.fg3) }
                }
                .padding(.horizontal, 10).frame(height: 30)
                .heedSelected(index == chosen, radius: 7)
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
                .tap { model.acceptFilterSuggestion(item) }
            }
            HStack(spacing: 12) {
                Text("⇥ accept")
                Text("↑↓ choose")
                Text("⌫ remove")
            }
            .font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
            .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 9)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.hairline2))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }
}

/// The `+ Filter` popover: the facets of the view, then the values of the one picked with how many rows hold each.
/// A value toggles; several values of a facet read as any of them.
struct FilterMenu: View {
    @Environment(AppModel.self) private var model
    let view: AppView
    @Binding var facet: String?

    var body: some View {
        if let scope = model.filterScope(for: view), let query = model.filterQuery(for: view) {
            VStack(alignment: .leading, spacing: 2) {
                if let key = facet, let found = scope.facets.first(where: { $0.key == key }) {
                    values(found, query)
                } else {
                    Text("Add a filter").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                    ForEach(scope.facets) { item in
                        row(item.title, on: !query.values(of: item.key).isEmpty, trailing: "›")
                            .tap { facet = item.key }
                    }
                }
            }
            .padding(6)
            .frame(width: 240)
        }
    }

    @ViewBuilder private func values(_ found: FilterFacet, _ query: FacetQuery) -> some View {
        let options = model.filterValues(view, found.key)
        HStack(spacing: 6) {
            Image(systemName: "chevron.left").font(.system(size: 10)).foregroundStyle(Theme.fg3)
            Text(found.title).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .contentShape(Rectangle())
        .tap { facet = nil }
        if options.isEmpty {
            Text("Nothing to pick here yet.").font(Theme.ui(12)).foregroundStyle(Theme.fg3).padding(10)
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(options, id: \.value) { option in
                    let on = query.values(of: found.key).contains { $0.lowercased() == option.value.lowercased() }
                    row(option.value, on: on, trailing: "\(option.count)")
                        .tap { model.toggleFilter(view, found.key, option.value) }
                }
            }
        }
        .frame(maxHeight: 280)
        Text("Several values read as any of them.").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
            .padding(.horizontal, 10).padding(.vertical, 6)
    }

    private func row(_ title: String, on: Bool, trailing: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.fg).opacity(on ? 1 : 0).frame(width: 14)
            Text(title).font(Theme.ui(13)).foregroundStyle(Theme.fg).lineLimit(1)
            Spacer(minLength: 6)
            Text(trailing).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .calmRow()
    }
}

/// A filter the view keeps outside the text (History's outcome, repo and place, set by `t`, `r` and `w`).
struct KeptFilter: Identifiable {
    let title: String
    let value: String
    let drop: () -> Void
    var id: String { title }
}

/// A kept filter as a token: its facet in quiet type, its values, and an ✕ that drops it.
struct FilterTokenChip: View {
    let title: String
    let value: String
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            if !title.isEmpty { Text(title).foregroundStyle(Theme.fg3) }
            Text(value).foregroundStyle(Theme.fg).lineLimit(1)
            IconButton("xmark", "Remove this filter", size: .inline, action: remove)
                .frame(width: 16, height: 16)
        }
        .font(Theme.ui(12))
        .padding(.leading, 8).padding(.trailing, 4)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.raised2))
        .fixedSize()
        .layoutPriority(1)
    }
}
