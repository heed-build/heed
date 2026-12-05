import HeedCore
import SwiftUI

/// Recall (`gr`): ask your history, and browse what heed remembered of it, one org at a time. A sidebar with the org,
/// Ask, the Knowledge lists and the Lenses, and a page for each (design/calm boards `recall-*`).
struct RecallView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let ui = model.recallUI
        HStack(spacing: Theme.gap) {
            RecallSidebar().frame(width: 290).section()
            switch ui.page {
            case .ask:
                RecallAskPage().section()
                RecallEvidencePanel().frame(width: 410).section()
            case .browse:
                RecallHomePage().section()
            case .components:
                if ui.openedComponent != nil {
                    RecallComponentPageView().section()
                } else {
                    RecallComponentsList().section()
                }
            case .gotchas:
                RecallGotchas().section()
            case .decisions, .neverTackled, .revisit, .changed, .howYouWork:
                if ui.openedComponent != nil {
                    RecallComponentPageView().section()
                } else {
                    RecallList().frame(width: 560).section()
                    RecallDetail().section()
                }
            }
        }
        .onAppear { model.enterRecall() }
    }
}

// MARK: Sidebar

private struct RecallSidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let ui = model.recallUI
        VStack(alignment: .leading, spacing: 0) {
            orgCard(ui).padding(.horizontal, 12).padding(.top, 12)
            VStack(alignment: .leading, spacing: 2) {
                row(.ask, ui)
                row(.browse, ui)
                group("Knowledge")
                row(.components, ui)
                row(.decisions, ui)
                row(.gotchas, ui)
                group("Lenses")
                row(.neverTackled, ui)
                row(.revisit, ui)
                row(.changed, ui)
                row(.howYouWork, ui)
            }
            .padding(.horizontal, 10).padding(.top, 14)
            Spacer(minLength: 0)
            Text("Agents read the same memory through the same rules. Only heed writes to it.")
                .font(Theme.ui(12)).foregroundStyle(Theme.fg3).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18).padding(.bottom, 18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func orgCard(_ ui: RecallModel) -> some View {
        let home = ui.home
        return HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    OrgTile(org: ui.orgTitle, color: OrgPalette.automatic(for: ui.orgTitle), size: 16)
                    Text(ui.orgTitle).font(Theme.ui(14, weight: .semibold)).foregroundStyle(Theme.fg)
                }
                Text(summary(home, ui)).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if ui.orgs.count > 1 {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.fg2).frame(width: 26, height: 26)
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.hairline2))
                    .clickRuns(CommandInvocation(name: "recall.org.next"))
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))
    }

    private func summary(_ home: RecallHome?, _ ui: RecallModel) -> String {
        guard let home else { return "Reading what heed remembered…" }
        var text = "\(home.sessions) sessions · \(home.standing.count(where: { $0.org == home.org })) standing decisions."
        if !ui.onlyOrg, !home.publicFrom.isEmpty {
            text += " Plus public facts from \(home.publicFrom.map(MindmapInstance.title).joined(separator: ", "))."
        }
        return text
    }

    private func group(_ title: String) -> some View {
        Text(title).font(Theme.ui(12)).foregroundStyle(Theme.fg3)
            .padding(.horizontal, 10).padding(.top, 14).padding(.bottom, 4)
    }

    private func row(_ page: RecallModel.Page, _ ui: RecallModel) -> some View {
        let selected = ui.page == page
        let count = ui.count(page)
        let open = page == .neverTackled && (count ?? 0) > 0
        return HStack(spacing: 8) {
            Text(page.title).font(Theme.ui(14, weight: selected ? .medium : .regular))
                .foregroundStyle(selected ? Theme.fg : Theme.fg2)
            if open { Circle().fill(Theme.busy).frame(width: 6, height: 6) }
            Spacer(minLength: 0)
            if let count { Text("\(count)").font(Theme.ui(12.5)).foregroundStyle(Theme.fg4) }
        }
        .padding(.horizontal, 12).frame(height: 34)
        .calmRow(selected: selected)
        .clickRuns(CommandInvocation(name: "recall.page", arguments: [page.rawValue]))
    }
}

// MARK: Pieces

/// "private · acme" or "public · globex": where a fact may go, and whose it is.
struct RecallOriginChip: View {
    let origin: RecallOrigin
    let org: String

    var body: some View {
        CalmChip(text: "\(origin.rawValue) · \(MindmapInstance.title(org))")
    }
}

/// How sure heed is: settled (green) or seen once (amber), and whose words it rests on.
struct RecallConfidenceChip: View {
    let card: RecallCard

    var body: some View {
        if card.confidence == .settled {
            CalmChip(text: "settled", tint: Theme.done)
        } else {
            CalmChip(text: "seen once", tint: Theme.block)
        }
    }
}

struct RecallEmpty: View {
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(Theme.ui(15, weight: .semibold)).foregroundStyle(Theme.fg)
            Text(text).font(Theme.ui(13)).foregroundStyle(Theme.fg3).multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct RecallGotchas: View {
    var body: some View {
        RecallEmpty(
            title: "No gotchas yet",
            text: "A gotcha is a failure heed saw twice. Heed does not derive them yet; the decisions and loose ends are."
        )
    }
}

// MARK: Home

private struct RecallHomePage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let ui = model.recallUI
        ListScroll {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("What do you want to remember?").font(Theme.ui(28, weight: .bold)).foregroundStyle(Theme.fg)
                    Text("Ask your history, or wander through it.").font(Theme.ui(14)).foregroundStyle(Theme.fg2)
                }
                RecallAskBox(large: true)
                if let home = ui.home {
                    suggestions(home)
                    stats(home)
                    HStack(alignment: .top, spacing: 14) {
                        remember(home, ui).frame(maxWidth: .infinity)
                        constellation(home).frame(maxWidth: .infinity)
                    }
                } else {
                    Text(ui.problem ?? "Reading what heed remembered…").font(Theme.ui(13)).foregroundStyle(Theme.fg3)
                }
            }
            .padding(.horizontal, 30).padding(.vertical, 28)
        }
    }

    private func suggestions(_ home: RecallHome) -> some View {
        let names = home.constellation.map(\.name)
        var questions: [String] = []
        if names.indices.contains(0) { questions.append("Why does the \(names[0]) work this way?") }
        if names.indices.contains(1) { questions.append("What did we try and drop around \(names[1])?") }
        questions.append("What changed since last week?")
        if names.indices.contains(2) { questions.append("What is still open on \(names[2])?") }
        return FlowLayout(spacing: 10, lineSpacing: 10) {
            ForEach(questions, id: \.self) { question in
                Text(question).font(Theme.ui(13)).foregroundStyle(Theme.fg2)
                    .padding(.horizontal, 14).frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.raised))
                    .clickRuns(CommandInvocation(name: "recall.follow", arguments: [question]))
            }
        }
    }

    private func stats(_ home: RecallHome) -> some View {
        HStack(spacing: 14) {
            stat(
                "\(home.standing.count(where: { $0.org == home.org }))",
                "Standing decisions",
                "across \(home.components.count) components"
            )
            stat("\(home.changed.count)", "Changed this week", home.changedSummary)
            stat(
                "\(home.revisit.count)",
                "Worth revisiting",
                "older than \(RecallHome.revisitDays) days and not touched since",
                tint: home.revisit.isEmpty ? Theme.fg : Theme.block
            )
        }
    }

    private func stat(_ number: String, _ title: String, _ detail: String, tint: Color = Theme.fg) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(number).font(Theme.ui(30, weight: .bold)).foregroundStyle(tint)
            Text(title).font(Theme.ui(14, weight: .medium)).foregroundStyle(Theme.fg)
            Text(detail).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised.opacity(0.5)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))
    }

    @ViewBuilder private func remember(_ home: RecallHome, _ ui: RecallModel) -> some View {
        let scope = ui.scope
        let card = home.rememberWhen(now: Clock.now, offset: ui.rememberOffset)
        VStack(alignment: .leading, spacing: 10) {
            if let card {
                HStack(spacing: 6) {
                    Image(systemName: "clock").font(.system(size: 11))
                    Text("Remember when · \(Clock.relative(card.validFrom))").font(Theme.ui(12.5))
                }
                .foregroundStyle(Theme.fg3)
                Text("You decided: \(card.text).").font(Theme.ui(17, weight: .semibold)).foregroundStyle(Theme.fg)
                    .fixedSize(horizontal: false, vertical: true)
                if !card.why.isEmpty {
                    Text(card.why).font(Theme.ui(13.5)).foregroundStyle(Theme.fg2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Still standing since \(RecallDay.text(card.validFrom))."
                    + (card.components.isEmpty ? "" : " It touches \(card.components.joined(separator: ", ")).")
                )
                .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                HStack(spacing: 6) {
                    RecallOriginChip(origin: card.origin, org: card.org)
                    RecallConfidenceChip(card: card)
                }
                HStack(spacing: 14) {
                    if let name = card.components.first {
                        Text("Open it").calmButtonLabel(.secondary, small: true)
                            .clickRuns(CommandInvocation(name: "recall.component", arguments: [name]))
                    }
                    Text("Another").font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                        .clickRuns(CommandInvocation(name: "recall.another"))
                }
                .padding(.top, 2)
            } else {
                Text("Remember when").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                Text(scope.org.isEmpty ? "" : "Nothing from a month or more ago still stands yet.")
                    .font(Theme.ui(13.5)).foregroundStyle(Theme.fg2)
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised.opacity(0.5)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))
    }

    private func constellation(_ home: RecallHome) -> some View {
        let open = Set(home.neverTackled.flatMap(\.end.components).map { CardExtraction.key($0) })
        let busiest = Double(max(home.constellation.first.map { $0.sessions + $0.pulls } ?? 1, 1))
        return VStack(alignment: .leading, spacing: 12) {
            Text("Components, by how much happens there").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(home.constellation) { component in
                    let weight = Double(component.sessions + component.pulls) / busiest
                    HStack(spacing: 6) {
                        Text(component.name).font(Theme.ui(13 + 3 * weight, weight: .medium)).foregroundStyle(Theme.fg)
                        if open.contains(component.id) { Circle().fill(Theme.block).frame(width: 6, height: 6) }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9 + 3 * weight)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.raised))
                    .clickRuns(CommandInvocation(name: "recall.component", arguments: [component.name]))
                }
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised.opacity(0.5)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline))
    }
}

// MARK: The ask box

/// The box a question is typed in, with the scope token and the Only <org> switch. On the home it is large and the
/// switch sits under it.
struct RecallAskBox: View {
    @Environment(AppModel.self) private var model
    var large = false
    @FocusState private var focused: Bool

    var body: some View {
        let ui = model.recallUI
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if large { Image(systemName: "magnifyingglass").font(.system(size: 14)).foregroundStyle(Theme.fg3) }
                field(ui)
                if let component = ui.component {
                    HStack(spacing: 6) {
                        Text("component").foregroundStyle(Theme.fg3)
                        Text(component).foregroundStyle(Theme.fg2)
                        Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.fg3)
                            .clickRuns(CommandInvocation(name: "recall.scope.clear"))
                    }
                    .font(Theme.ui(12)).padding(.horizontal, 10).frame(height: 26)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.raised2))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.hairline2))
                }
                HStack(spacing: 6) {
                    Image(systemName: ui.onlyOrg ? "lock" : "lock.open").font(.system(size: 11))
                    Text("Only \(ui.orgTitle)").font(Theme.ui(13, weight: .medium))
                }
                .foregroundStyle(ui.onlyOrg ? Theme.fg : Theme.fg3)
                .clickRuns(CommandInvocation(name: "recall.only"))
                KeyCap(text: model.keyText(for: "recall.ask", in: "recall"))
            }
            .padding(.horizontal, 16).frame(height: large ? 56 : 50)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    ui.typing != nil ? Theme.paneActive : Theme.hairline2,
                    lineWidth: ui.typing != nil ? 1.5 : 1
                ))
            .contentShape(Rectangle())
            // hover-exempt: text field: a click starts typing
            .onTapGesture { if ui.typing == nil { model.perform(CommandInvocation(name: "recall.ask")) } }
            if !large {
                Text(onlyLine(ui)).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
            }
        }
    }

    private func onlyLine(_ ui: RecallModel) -> String {
        ui.onlyOrg
            ? "Only \(ui.orgTitle) is on: nothing from other orgs is searched, not even public facts. Off, it adds public facts from your other orgs and says so."
            : "Only \(ui.orgTitle) is off: public facts from your other orgs are included and labelled with their org."
    }

    @ViewBuilder private func field(_ ui: RecallModel) -> some View {
        let placeholder = "Ask your history…"
        if let text = ui.typing {
            if ShotMode.active {
                Text(text.isEmpty ? placeholder : text).font(Theme.ui(14))
                    .foregroundStyle(text.isEmpty ? Theme.fg3 : Theme.fg).frame(
                        maxWidth: .infinity,
                        alignment: .leading
                    )
            } else {
                TextField(placeholder, text: Binding(
                    get: { model.recallUI.typing ?? "" }, set: { model.recallUI.typing = $0 }
                ))
                .textFieldStyle(.plain).font(Theme.ui(14)).focused($focused)
                .onSubmit { model.submitRecallTyping() }
                .onAppear { focused = true }
            }
        } else {
            Text(placeholder).font(Theme.ui(14)).foregroundStyle(Theme.fieldPlaceholder).frame(
                maxWidth: .infinity,
                alignment: .leading
            )
        }
    }
}
