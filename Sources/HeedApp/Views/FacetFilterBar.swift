import HeedCore
import SwiftUI

/// The one filter every list shares (design/calm, "Filtering"): a field, the kept filters as tokens, a `+ Filter`
/// menu (facets, then values with counts) and "n of m". `/` types in the field (the status bar mirrors it) and
/// `field:value` becomes a token; each view keeps its own. The text stays one string in the model, so words match as
/// they always did.
struct FacetFilterBar: View {
    @Environment(AppModel.self) private var model
    let view: AppView
    /// A narrow column: the field and the button on one line, the tokens and the count under them.
    var stacked = false
    /// Narrowing the view keeps in its own state and keys (History's outcome, repo, place): shown as tokens too, each
    /// with the way to drop it.
    var kept: [KeptFilter] = []
    /// After the count: `last 30 days`.
    var suffix: String?
    @State private var menu = false
    @State private var facet: String?

    var body: some View {
        if let scope = model.filterScope(for: view), let query = model.filterQuery(for: view) {
            let typing = model.filtering && model.view == view
            let active = !query.isEmpty || typing || !kept.isEmpty
            let chips = query.tokens
            Group {
                if stacked {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            field(scope, query, typing: typing)
                            addButton(scope, query)
                        }
                        if !chips.isEmpty || active {
                            FlowLayout(spacing: 6, lineSpacing: 6) {
                                ForEach(kept) { keptChip($0) }
                                ForEach(chips) { chip($0, scope) }
                                if active { count }
                            }
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        field(scope, query, typing: typing)
                        ForEach(kept) { keptChip($0) }
                        ForEach(chips) { chip($0, scope) }
                        addButton(scope, query)
                        if active { count }
                    }
                }
            }
            .shotRegion(.filterPill)
        }
    }

    // MARK: Pieces

    private func field(_ scope: FilterScope, _ query: FacetQuery, typing: Bool) -> some View {
        CalmField(ring: typing ? Theme.filter : nil) {
            if typing {
                CaretText(input: model.filterCaret, caret: Theme.filter).lineLimit(1)
            } else if !query.freeText.isEmpty {
                Text(query.freeText).foregroundStyle(Theme.fg).lineLimit(1)
            } else {
                Text(scope.placeholder).foregroundStyle(Theme.fg3).lineLimit(1)
            }
        }
        .frame(minWidth: stacked ? 0 : 200, maxWidth: .infinity)
        .tap { if !typing { model.perform(CommandInvocation(name: "session.filter")) } }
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

    private func addButton(_: FilterScope, _: FacetQuery) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "plus").font(.system(size: 11, weight: .medium))
            Text("Filter").font(Theme.ui(12.5))
        }
        .foregroundStyle(Theme.fg2)
        .padding(.horizontal, 11)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline2))
        .fixedSize()
        .tap {
            facet = nil
            menu = true
        }
        .popover(isPresented: $menu, arrowEdge: .bottom) {
            FilterMenu(view: view, facet: $facet).environment(model)
        }
        .help("Add a filter, or type field:value. ⇥ completes it.")
    }

    private var count: some View {
        Text("\(model.filterMatches) of \(model.filterTotal(view))" + (suffix.map { " · \($0)" } ?? ""))
            .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).fixedSize()
    }
}

/// The `+ Filter` popover: the facets of the view, then the values of the one picked with how many rows hold each.
/// A value toggles; several values of a facet read as any of them.
private struct FilterMenu: View {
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
        HStack(spacing: 7) {
            Text(title).foregroundStyle(Theme.fg3)
            Text(value).foregroundStyle(Theme.fg).lineLimit(1)
            Image(systemName: "xmark").font(.system(size: 8, weight: .semibold)).foregroundStyle(Theme.fg3)
                .padding(4).contentShape(Rectangle())
                .tap(remove)
                .help("Remove this filter")
        }
        .font(Theme.ui(12.5))
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline))
        .fixedSize()
    }
}
