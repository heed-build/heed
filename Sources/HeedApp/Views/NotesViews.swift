import HeedCore
import SwiftUI

/// The repo's How we work tab, under Browse's header: a row that sets whether heed adds notes by itself, the notes
/// with when and why, what is noticed and how close it is, and on the right exactly what agents read. Notes are
/// context for an agent, never permissions: the page says so once and does not repeat it.
struct NotesTabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let page = model.notesPage, let repo = model.notesRepo {
            HStack(alignment: .top, spacing: 0) {
                ListScroll {
                    VStack(alignment: .leading, spacing: 0) {
                        header(repo)
                        settingRow(page.settings)
                        notes(page)
                        noticed(page)
                    }
                    .padding(.horizontal, 24).padding(.vertical, 20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Theme.hairline.frame(width: 1)
                NotesReading(page: page).frame(width: 360)
            }
            .overlay { if model.howWeWork.sheet != nil { NoteSheetView() } }
            .shotRegion(.notesTab)
        } else {
            VStack(spacing: 8) {
                Text(model.notesRepo == nil ? "Pick a repo" : "Reading its notes…")
                    .font(Theme.ui(15, weight: .semibold))
                Text("How we work is kept for one repo at a time: its rail row opens it.")
                    .font(Theme.ui(13)).foregroundStyle(Theme.fg2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func header(_ repo: Repo) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("How we work in \(repo.name)").font(Theme.ui(CalmType.pageTitle))
            Text(
                "Heed notices how this repo is worked on and adds a note by itself. There is nothing to check back on."
            )
            .font(Theme.ui(13)).foregroundStyle(Theme.fg2)
        }
        .padding(.bottom, 16)
    }

    private func settingRow(_ settings: NotesSettings) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Add notes automatically").font(Theme.ui(13.5, weight: .medium))
                Text("When something is seen in this many sessions").font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            }
            Spacer(minLength: 8)
            HStack(spacing: 10) {
                stepGlyph(
                    "minus",
                    "notes.fewer",
                    enabled: settings.afterSessions > NotesSettings.sessionRange.lowerBound
                )
                Text("\(settings.afterSessions)").font(Theme.mono(13, weight: .medium)).frame(minWidth: 24)
                    .padding(.vertical, 3).padding(.horizontal, 6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Theme.raised2))
                stepGlyph("plus", "notes.more", enabled: settings.afterSessions < NotesSettings.sessionRange.upperBound)
            }
            .opacity(settings.autoAdd ? 1 : 0.45)
            NoteSwitch(isOn: settings.autoAdd, command: "notes.auto")
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.raised))
        .padding(.bottom, 22)
    }

    private func stepGlyph(_ symbol: String, _ command: String, enabled: Bool) -> some View {
        IconButton(symbol, symbol == "plus" ? "More" : "Fewer", command: command, size: .inline)
            .disabled(!enabled)
    }

    private func notes(_ page: NotesPage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                HStack(spacing: 6) {
                    Text("Notes").font(Theme.ui(13, weight: .medium)).foregroundStyle(Theme.fg2)
                    Text("· \(page.rows.count)").font(Theme.ui(13)).foregroundStyle(Theme.fg3)
                }
                Spacer()
                NoteButton(title: "Add a note", command: CommandInvocation(name: "notes.add"), key: "notes.add")
            }
            .padding(.bottom, 8)
            if page.rows.isEmpty {
                Text(
                    "Nothing yet. Heed adds a note once it has seen the same thing in \(page.settings.afterSessions) sessions."
                )
                .font(Theme.ui(13)).foregroundStyle(Theme.fg3).padding(.vertical, 14)
            }
            ForEach(Array(page.rows.enumerated()), id: \.element.id) { index, row in
                NoteRowView(row: row, selected: model.howWeWork.cursor == index, repo: page.repo)
            }
        }
        .padding(.bottom, 24)
    }

    @ViewBuilder private func noticed(_ page: NotesPage) -> some View {
        if !page.noticed.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Noticed, not added yet").font(Theme.ui(13, weight: .medium)).foregroundStyle(Theme.fg2)
                    .padding(.bottom, 8)
                ForEach(Array(page.noticed.enumerated()), id: \.element.id) { index, item in
                    NoticedRowView(
                        item: item, selected: model.howWeWork.cursor == page.rows.count + index, repo: page.repo
                    )
                }
            }
        }
    }
}

/// A note: its sentence, when and why heed added it (or that you wrote it), who reads it, and its switch.
private struct NoteRowView: View {
    @Environment(AppModel.self) private var model
    let row: NotesPage.Row
    let selected: Bool
    let repo: String

    var body: some View {
        let target = CommandTarget.row(view: "notes", id: row.id)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.text).font(Theme.ui(14)).foregroundStyle(row.isOn ? Theme.fg : Theme.fg3).lineLimit(2)
                HStack(spacing: 6) {
                    Text(row.byline)
                    if !row.repos
                        .isEmpty
                    {
                        Text("· also in " + row.repos.map { String($0.split(separator: "/").last ?? "") }
                            .joined(separator: ", "))
                    }
                }
                .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(row.audienceLabel).font(Theme.ui(12)).foregroundStyle(Theme.fg2)
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.raised2))
            NoteSwitch(isOn: row.isOn, command: "notes.toggle", target: target)
        }
        .padding(.horizontal, 12).padding(.vertical, 11)
        .heedSelected(selected, radius: Theme.Radius.control)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1).padding(.horizontal, 12) }
        .contentShape(Rectangle())
        .clickRuns(CommandInvocation(name: "notes.edit", target: target))
    }
}

/// A pattern heed has seen, with how many of the sessions it needs, and Add now.
private struct NoticedRowView: View {
    let item: NotesPage.Noticed
    let selected: Bool
    let repo: String

    var body: some View {
        let target = CommandTarget.row(view: "notes", id: item.id)
        HStack(spacing: 14) {
            Text(item.sentence).font(Theme.ui(14)).foregroundStyle(Theme.fg2).lineLimit(2)
            Spacer(minLength: 8)
            Text(item.progress).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.raised2)
                    Capsule().fill(Theme.busy).frame(width: proxy.size.width * item.fraction)
                }
            }
            .frame(width: 150, height: 4)
            NoteButton(
                title: "Add now",
                command: CommandInvocation(name: "notes.addnow", target: target),
                key: "notes.addnow"
            )
        }
        .padding(.horizontal, 12).padding(.vertical, 11)
        .heedSelected(selected, radius: Theme.Radius.control)
        .contentShape(Rectangle())
    }
}

/// What agents read: `CLAUDE.local.md` as Claude has it, and how each kind of agent gets it.
private struct NotesReading: View {
    let page: NotesPage

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("What agents read").font(Theme.ui(13, weight: .semibold)).padding(.bottom, 10)
            VStack(alignment: .leading, spacing: 5) {
                if page.reading.isEmpty {
                    Text("Nothing is written until a note is on.").foregroundStyle(Theme.fg3)
                }
                ForEach(Array(page.reading.enumerated()), id: \.offset) { _, line in
                    Text(line).foregroundStyle(line.hasPrefix("- ") ? Theme.terminalText : Theme.fg2)
                        .lineLimit(2)
                }
            }
            .font(Theme.mono(12)).frame(maxWidth: .infinity, alignment: .leading)
            .padding(14).background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.pane))
            .padding(.bottom, 22)
            Text("How it gets there").font(Theme.ui(13, weight: .semibold)).padding(.bottom, 8)
            delivery(
                "Claude Code", "Written to CLAUDE.local.md in each worktree, kept out of git"
            )
            delivery(
                "Other agents", "Added to the start of the session, so nothing is written to your repo"
            )
            Text("Edits in heed update every worktree. Nothing here is committed.")
                .font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).padding(.top, 10)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).padding(.vertical, 20)
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    private func delivery(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.done)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.ui(13, weight: .medium))
                Text(detail).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
            }
        }
        .padding(.vertical, 7)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 1) }
    }
}

/// A quiet outlined button that runs a command, with its key beside it while keys are shown.
private struct NoteButton: View {
    @Environment(AppModel.self) private var model
    let title: String
    let command: CommandInvocation
    let key: String

    var body: some View {
        HStack(spacing: 6) {
            Text(title).font(Theme.ui(12.5, weight: .medium))
            KeyCap(text: model.keyText(for: key, in: "notes"))
        }
        .padding(.horizontal, 11).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 7).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.hairline2))
        .clickRuns(command)
    }
}

/// A switch, drawn: blue and to the right when on.
struct NoteSwitch: View {
    let isOn: Bool
    let command: String
    var target: CommandTarget?

    var body: some View {
        Capsule().fill(isOn ? Theme.busy : Theme.raised2).frame(width: 38, height: 22)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle().fill(isOn ? Theme.ink : Theme.fg3).frame(width: 16, height: 16).padding(3)
            }
            .clickRuns(CommandInvocation(name: command, target: target))
    }
}

// MARK: The sheet

/// One note: its sentence (INSERT while it is typed), where it is read, who reads it, where it came from.
struct NoteSheetView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let sheet = model.howWeWork.sheet {
            ZStack {
                // hover-exempt: backdrop: a click away dismisses
                Theme.veil.ignoresSafeArea().onTapGesture { model.perform(CommandInvocation(name: "notes.sheet.done")) }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Note · \(sheet.repo.split(separator: "/").last.map(String.init) ?? sheet.repo)")
                        .font(Theme.ui(12.5)).foregroundStyle(Theme.fg2).padding(.bottom, 10)
                    CaretText(input: sheet.box, active: sheet.typing, caret: Theme.busy).font(Theme.ui(14))
                        .frame(maxWidth: .infinity, minHeight: 22, alignment: .topLeading)
                        .padding(.horizontal, 14).padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.raised))
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(sheet.typing ? Theme.busy.opacity(0.6) : Theme.hairline2))
                        .clickRuns(CommandInvocation(name: "notes.sheet.edit"))
                        .padding(.bottom, 14)
                    row("Where") { whereChips(sheet) }
                    if sheet.expanded { others(sheet) }
                    Theme.hairline.frame(height: 1)
                    row("Who reads it") { audience(sheet) }
                    Theme.hairline.frame(height: 1)
                    if let origin = sheet.origin {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Where it came from").font(Theme.ui(13.5, weight: .medium))
                            Text(origin).font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                        }
                        .padding(.vertical, 12)
                    }
                    HStack {
                        Text("Done").font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.primaryText)
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(PrimaryFill(radius: 8))
                            .clickRuns(CommandInvocation(name: "notes.sheet.done"))
                        Spacer()
                        if sheet.noteID != nil {
                            Text("Remove").font(Theme.ui(13)).foregroundStyle(Theme.err)
                                .clickRuns(CommandInvocation(name: "notes.sheet.remove"))
                        }
                    }
                    .padding(.top, 14)
                }
                .padding(22).frame(width: 520)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.card + 2).fill(Theme.section))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card + 2).strokeBorder(Theme.hairline2))
                .shadow(color: .black.opacity(0.4), radius: 24, y: 10)
                .shotRegion(.dialog)
            }
        }
    }

    private func row(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        HStack {
            Text(title).font(Theme.ui(13.5, weight: .medium))
            Spacer(minLength: 8)
            content()
        }
        .padding(.vertical, 12)
    }

    private func chip(_ text: String, selected: Bool = true) -> some View {
        Text(text).font(Theme.ui(12)).foregroundStyle(selected ? Theme.fg : Theme.fg3)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.raised2))
    }

    private func name(_ slug: String) -> String { slug.split(separator: "/").last.map(String.init) ?? slug }

    private func whereChips(_ sheet: NotesModel.Sheet) -> some View {
        HStack(spacing: 6) {
            ForEach(sheet.repos, id: \.self) { chip(name($0)) }
            IconButton("plus", "Add a repo", command: "notes.sheet.repos", size: .inline, tint: Theme.busy)
                .disabled(sheet.others.isEmpty)
        }
    }

    private func others(_ sheet: NotesModel.Sheet) -> some View {
        HStack(spacing: 6) {
            Spacer()
            ForEach(Array(sheet.others.enumerated()), id: \.element) { index, slug in
                HStack(spacing: 4) {
                    KeyCap(text: "\(index + 1)", always: true)
                    chip(name(slug), selected: sheet.repos.contains(slug))
                }
                .opacity(sheet.repos.contains(slug) ? 1 : 0.7)
                .clickRuns(CommandInvocation(name: "notes.sheet.repo", arguments: ["\(index + 1)"]))
            }
        }
        .padding(.bottom, 10)
    }

    private func audience(_ sheet: NotesModel.Sheet) -> some View {
        SegmentedTabs(
            items: [SegmentedItem(id: "every", title: "All agents"), SegmentedItem(id: "claude", title: "Claude")],
            selection: sheet.audience == .everyAgent ? "every" : "claude", select: { id in
                model.perform(CommandInvocation(name: id == "every" ? "notes.sheet.every" : "notes.sheet.claude"))
            }, ax: "notes-audience"
        )
    }
}

// MARK: The rail's card

/// "Added to how we work here": what heed added for you, in the right rail. It sits where the session's other cards
/// are until you act on it or dismiss it. Every control names what it does on hover (and its key):
/// - OK (the weight) accepts the card and hides it for this session; the note stays on and read, nothing is sent.
/// - Edit opens the note's sheet (the sentence, which repos and which agents read it); the note stays on while you
/// edit.
/// - Undo removes the note, and heed does not add the same pattern again (it is how you say it is not how you work).
/// - The cross dismisses (the same as the menu's Dismiss).
/// - "..." opens a menu: the repo's How we work page (every note, what is noticed, what agents read), and Dismiss,
///   which hides the card for this session until it changes while the note stays on and is read.
struct NotesAddedCard: View {
    @Environment(AppModel.self) private var model
    let card: NotesModel.Added

    static let okTitle = "OK: accept and hide this card (the note stays on and agents keep reading it)"
    static let editTitle = "Edit this note: its wording, the repos and the agents that read it"
    static let undoTitle = "Undo: remove this note, and heed will not add it again"
    static let moreTitle = "More: open How we work here, or dismiss this card"

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: "doc.text").font(.system(size: 13)).foregroundStyle(Theme.busy)
                Text(RailCardCopy.noteTitle(sessions: card.sessions)).font(Theme.ui(13.5, weight: .semibold))
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                IconMenu("ellipsis", Self.moreTitle, scope: "sessions", size: .inline, ax: "notes-card-more") {
                    entry("Open How we work here", "notes.open")
                    entry("Dismiss", "notes.card.dismiss")
                }
                IconButton(
                    "xmark", RailCardCopy.dismissNoteTitle, command: "notes.card.dismiss", scope: "sessions",
                    size: .inline, ax: "notes-card-dismiss"
                )
            }
            Text(card.text.isEmpty ? card.line : card.text).font(Theme.ui(12.5)).foregroundStyle(Theme.fg2)
                .lineLimit(3).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                action("OK", Self.okTitle, "notes.card.ok", primary: true)
                action("Edit", Self.editTitle, "notes.card.edit")
                action("Undo", Self.undoTitle, "notes.card.undo")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.hairline))
        .padding(.horizontal, 8).padding(.bottom, 8)
        .shotRegion(.notesCard)
    }

    private func entry(_ title: String, _ command: String) -> some View {
        Button("\(title)  \(model.keyText(for: command, in: "sessions"))") {
            model.perform(CommandInvocation(name: command))
        }
    }

    private func action(_ title: String, _ help: String, _ command: String, primary: Bool = false) -> some View {
        let key = model.keyText(for: command, in: "sessions")
        return HStack(spacing: 6) {
            Text(title)
            KeyCap(text: key)
        }
        .calmButtonLabel(primary ? .primary : .quiet, small: true)
        .clickRuns(CommandInvocation(name: command))
        .help(IconButtonSpec.tooltip(title: help, key: key))
        .accessibilityLabel(help)
    }
}
