import AppKit
import HeedCore
import SwiftUI

/// `gd` over a session: commits, files grouped by repo, and the diff (design/screens/Diff.png).
struct DiffOverlayView: View {
    @Environment(AppModel.self) private var model
    /// The diff body's visible width: the comment box spans it, not the longest line.
    @State private var bodyWidth: CGFloat = 800
    /// Where each row of the unified diff is drawn, for a drag to find the rows it passes over.
    @State private var rowFrames = DiffRowFrames()

    var body: some View {
        GeometryReader { geometry in
            // The shared modal, as tall as the window allows: the header names the mode (ZOOM) and closes, the keys of
            // the diff are at the foot. Over the session, which stays where it was and inert.
            HeedModal(
                title: "Changes", chip: ModalChip(model.modeName.pill, Theme.modeColor(model.modeName)), size: .wide,
                hints: modalHints(width: geometry.size.width),
                onClose: { model.perform(CommandInvocation(name: "overlay.close")) },
                trailing: { headerStatus }
            ) {
                card(width: ModalSize.wide.width(in: geometry.size.width))
            }
            .filling()
        }
    }

    /// The diff's own keys, as bound, at the foot.
    private func modalHints(width: CGFloat) -> [StatusHint] {
        // The list of files has its own: move, open, leave.
        if model.diffShowsList {
            return [
                StatusHint("j k", "move"), StatusHint("↩", "open"),
                StatusHint(model.keyText(for: "overlay.close", in: "diff"), "close"),
            ]
        }
        // A narrow window has room for the first two: the hunk and the file keys.
        let all = allModalHints
        return width < 640 ? Array(all.prefix(2)) : all
    }

    private var allModalHints: [StatusHint] {
        func key(_ command: String) -> String { model.keyText(for: command, in: "diff") }
        return [
            StatusHint("\(key("diff.hunk.next")) \(key("diff.hunk.prev"))", "hunk"),
            StatusHint("\(key("diff.file.next")) \(key("diff.file.prev"))", "file"),
            StatusHint(key("diff.ask"), "note on this hunk"),
            StatusHint(key("diff.ask.now"), "ask the agent now"),
            StatusHint(key("diff.copy"), "copy path:line"),
            StatusHint(key("diff.edit"), "open in editor"),
            StatusHint("v", "select lines"),
        ]
    }

    private func card(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                toolbar
                HStack(spacing: 0) {
                    if DiffFileList.hasSidebar(cardWidth: Double(width)) {
                        sidebar.shotRegion(.diffFiles)
                        content
                    } else if model.diffShowsList {
                        fileList.shotRegion(.diffFiles)
                    } else {
                        content
                    }
                }
            }
            if model.diffSourceMenu {
                // Anywhere else in the modal closes the menu, as ⎋ does.
                Color.clear.contentShape(Rectangle())
                    // hover-exempt: a backdrop that dismisses, not a button
                    .onTapGesture { model.perform(CommandInvocation(name: "diff.source.menu")) }
                sourceMenu.padding(.leading, 20).padding(.top, 50)
            }
        }
    }

    /// Open threads and the batch, beside the mode chip.
    @ViewBuilder private var headerStatus: some View {
        let threads = model.diffThreadCounts.open
        if threads > 0 {
            HStack(spacing: 5) {
                Image(systemName: "bubble.left").font(.system(size: 11))
                Text("\(threads) open thread\(threads == 1 ? "" : "s")").font(Theme.ui(12, weight: .medium))
            }
            .foregroundStyle(Theme.fg2)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
            .axID("diff-open-threads")
        }
        let queued = model.batchCount
        if queued > 0 {
            HStack(spacing: 5) {
                Image(systemName: "text.bubble").font(.system(size: 11))
                Text("\(queued) in the batch").font(Theme.ui(12, weight: .medium))
            }
            .foregroundStyle(Theme.block)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.block.opacity(0.16)))
            Text("Send \(queued) to the agent").calmButtonLabel(.primary)
                .clickRuns(CommandInvocation(name: "diff.send"))
                .axID("diff-send")
        }
    }

    /// What the modal shows: the source and the scope, under the header.
    private var toolbar: some View {
        // One row where it fits; under about 600 pt (a narrow window) the scope tabs go on a row of their own.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                sourceButton
                scopeTabs
                if model.diffLoading { Text("loading…").foregroundStyle(Theme.fg3) }
                Spacer()
            }
            .frame(height: 46)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    sourceButton
                    if model.diffLoading { Text("loading…").foregroundStyle(Theme.fg3) }
                    Spacer()
                }
                scopeTabs
            }
            .padding(.vertical, 8)
        }
        .font(Theme.ui(12))
        .padding(.horizontal, 20)
        .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
    }

    private var scopeTabs: some View {
        HStack(spacing: 0) {
            ForEach(DiffScope.cycle, id: \.self) { scope in
                segment(scope.title, on: model.diffSource == .worktree && model.diffScope == scope)
                    .clickRuns(CommandInvocation(name: "diff.scope", arguments: [scope.argument]))
            }
            if case let .commit(sha) = model.diffScope, model.diffSource == .worktree {
                segment(sha, on: true)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.raised))
        .fixedSize()
        .axID("diff-scope")
    }

    /// The scope menu's button: what the modal shows now, and a caret.
    private var sourceButton: some View {
        let title = switch model.diffSource {
        case .worktree: "Worktree"
        case let .pull(ref): "Pull request #\(ref.number)"
        case .allPulls: "All open PRs"
        }
        return HStack(spacing: 8) {
            Text(title).font(Theme.ui(12.5, weight: .medium)).foregroundStyle(Theme.fg)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.fg2)
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(model.diffSourceMenu ? Theme.raised2 : Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline2))
        .fixedSize()
        .clickRuns(CommandInvocation(name: "diff.source.menu"))
        .axID("diff-source")
    }

    /// The worktree, each open pull request the session opened, all of them: what the diff, the files and the notes
    /// follow.
    private var sourceMenu: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("This session").font(Theme.ui(11.5, weight: .medium)).foregroundStyle(Theme.fg3)
                .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 8)
            ForEach(model.diffSourceOptions) { option in
                let on = option.source == model.diffSource
                HStack(spacing: 12) {
                    Image(systemName: option.source.isWorktree ? "folder" : "arrow.triangle.pull")
                        .font(.system(size: 13)).foregroundStyle(Theme.fg2).frame(width: 18)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(option.title).font(Theme.ui(13, weight: .medium)).foregroundStyle(Theme.fg)
                        Text(option.detail).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3).lineLimit(1)
                    }
                    Spacer(minLength: 12)
                    if !option.status.isEmpty {
                        Text(option.status).font(Theme.ui(11.5))
                            .foregroundStyle(option.statusIsProblem ? Theme.err : Theme.fg2)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .heedSelected(on, radius: 8)
                .padding(.horizontal, 6)
                .clickRuns(CommandInvocation(name: "diff.source", arguments: [option.source.argument]))
            }
            Text("A comment on a PR can go to the agent or to GitHub.")
                .font(Theme.ui(11.5)).foregroundStyle(Theme.fg2)
                .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 12)
        }
        .frame(width: 460)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Theme.hairline2))
        .shadow(color: Theme.shadow(0.5), radius: 18)
        .axID("diff-source-menu")
    }

    private var splitToggle: CommandInvocation { CommandInvocation(name: "diff.split") }

    private func segment(_ label: String, on: Bool) -> some View {
        Text(label)
            .font(Theme.ui(12, weight: on ? .semibold : .regular))
            .foregroundStyle(on ? Theme.fg : Theme.fg2)
            .padding(.horizontal, 12)
            .frame(height: 24)
            .heedSelected(on, radius: 7)
            .fixedSize()
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.diffSource == .worktree {
                HStack(spacing: 6) {
                    SectionHeader(title: "Commits")
                    KeyHint("diff.commit", scope: "diff") { EmptyView() }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                // A click shows that commit alone, or the whole branch again.
                commitRow("all", "\(model.diffCommits.count) commits vs base", on: !isCommitScope)
                    .clickRuns(isCommitScope ? CommandInvocation(name: "diff.commit", arguments: ["all"]) : nil)
                ForEach(model.diffCommits) { commit in
                    let on = model.diffScope == .commit(commit.sha)
                    commitRow(commit.sha, commit.subject, on: on)
                        .clickRuns(on ? nil : CommandInvocation(name: "diff.commit", arguments: [commit.sha]))
                }
            }
            HStack(spacing: 6) {
                SectionHeader(title: "Files")
                Text("· \(model.diffFiles.count)").font(Theme.ui(10.5, weight: .semibold)).foregroundStyle(Theme.fg3)
            }
            .padding(.horizontal, 14).padding(.top, model.diffSource == .worktree ? 18 : 14).padding(.bottom, 8)
            ListScroll {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(model.diffFiles.enumerated()), id: \.element.id) { index, file in
                        if index == 0 || model.diffFiles[index - 1].repo != file.repo, let repo = file.repo {
                            RepoChip(repo: repo).padding(.horizontal, 14).padding(.vertical, 6)
                        }
                        HStack(spacing: 8) {
                            Text(file.status.rawValue).font(Theme.mono(11, weight: .bold))
                                .foregroundStyle(statusColor(file.status))
                            Circle().fill(file.staged ? Theme.done : .clear).overlay(Circle().strokeBorder(Theme.done))
                                .frame(width: 7, height: 7)
                            Text((file.path as NSString).lastPathComponent).font(Theme.mono(12)).lineLimit(1)
                            Spacer()
                            let queued = file.queuedNotes(model.sessionNotes)
                            if queued > 0 {
                                Text("\(queued) note\(queued == 1 ? "" : "s")").font(Theme.ui(10.5, weight: .medium))
                                    .foregroundStyle(Theme.block).padding(.horizontal, 6).padding(.vertical, 1)
                                    .background(RoundedRectangle(cornerRadius: 4).fill(Theme.block.opacity(0.16)))
                            }
                            Text("+\(file.additions)").font(Theme.mono(11)).foregroundStyle(Theme.done)
                            if file
                                .deletions >
                                0 { Text("−\(file.deletions)").font(Theme.mono(11)).foregroundStyle(Theme.err) }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .heedSelected(index == model.diffFileIndex, radius: 6)
                        .modifier(DiffRowHover(pointer: true))
                        .tap { model.clickDiffFile(index) }
                        .help(file.path)
                        .rightClickMenu { model.rightClickDiff(file: index, row: nil) } _: {
                            model.diffMenu(file: index, row: nil)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            if model.diffSource == .worktree { HStack(spacing: 12) {
                HStack(spacing: 4) {
                    Circle().fill(Theme.done).frame(width: 7, height: 7)
                    Text("staged")
                }
                HStack(spacing: 4) {
                    Circle().strokeBorder(Theme.done).frame(width: 7, height: 7)
                    Text("not staged")
                }
            }
            .font(Theme.ui(11.5))
            .foregroundStyle(Theme.fg3)
            .padding(14)
            }
        }
        .frame(width: 290)
        .background(Theme.bg2)
        .overlay(alignment: .trailing) { Theme.line.frame(width: 1) }
    }

    /// Below 900 pt the files are a screen of their own: path (its directory dimmed), what happened, +/− and a thin
    /// bar of the change; ↩ or a click opens the file's diff, ⎋ comes back here.
    private var fileList: some View {
        let rows = DiffFileList.rows(model.diffFiles)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                SectionHeader(title: "Files")
                Text("· \(rows.count)").font(Theme.ui(10.5, weight: .semibold)).foregroundStyle(Theme.fg3)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 8)
            if rows.isEmpty {
                Text(model.diffLoading ? "Loading the diff…" : "No changes in this scope.")
                    .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ListScroll {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            let file = model.diffFiles[index]
                            if index == 0 || model.diffFiles[index - 1].repo != file.repo, let repo = file.repo {
                                RepoChip(repo: repo).padding(.horizontal, 12).padding(.vertical, 6)
                            }
                            fileListRow(row, file: file, selected: index == model.diffFileIndex)
                                .modifier(DiffRowHover(pointer: true))
                                .tap { model.clickDiffFile(index) }
                                .help(file.path)
                                .rightClickMenu { model.rightClickDiff(file: index, row: nil) } _: {
                                    model.diffMenu(file: index, row: nil)
                                }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 12)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .axID("diff-file-list")
    }

    private func fileListRow(_ row: DiffFileList.Row, file: FileDiff, selected: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: DiffFileList.glyph(row.status))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(statusColor(row.status))
                .frame(width: 18)
            // The directory dimmed, the name in full colour; a long path loses the front of its directory.
            (Text(row.directory).foregroundStyle(Theme.fg3) + Text(row.name).foregroundStyle(Theme.fg))
                .font(Theme.mono(12))
                .lineLimit(1).truncationMode(.head)
                .frame(maxWidth: .infinity, alignment: .leading)
            let queued = file.queuedNotes(model.sessionNotes)
            if queued > 0 {
                Image(systemName: "text.bubble").font(.system(size: 10)).foregroundStyle(Theme.block)
            }
            if file.staged {
                Circle().fill(Theme.done).frame(width: 6, height: 6)
            }
            Text(row.statsText).font(Theme.mono(11)).foregroundStyle(Theme.fg2).lineLimit(1).fixedSize()
            changeBar(row.bar)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 36)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heedSelected(selected, radius: 8)
        .contentShape(Rectangle())
    }

    /// The thin bar: green for what was added, red for what was deleted, in a 30 pt track.
    private func changeBar(_ bar: DiffFileList.ChangeBar) -> some View {
        let width = 30.0
        return ZStack(alignment: .leading) {
            Capsule().fill(Theme.fg3.opacity(0.22))
            HStack(spacing: 0) {
                Rectangle().fill(Theme.done).frame(width: width * bar.added)
                Rectangle().fill(Theme.err).frame(width: width * bar.deleted)
            }
            .clipShape(Capsule())
        }
        .frame(width: width, height: 4)
    }

    private var isCommitScope: Bool {
        if case .commit = model.diffScope { true } else { false }
    }

    private func commitRow(_ sha: String, _ subject: String, on: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(sha).font(Theme.mono(11.5)).foregroundStyle(Theme.fg3).frame(width: 56, alignment: .leading)
            Text(subject).font(Theme.mono(11.5)).lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heedSelected(on, radius: 6)
    }

    private func statusColor(_ status: FileDiff.Status) -> Color {
        switch status {
        case .added: Theme.done
        case .deleted: Theme.err
        case .modified, .renamed: Theme.block
        }
    }

    @ViewBuilder private var content: some View {
        if let file = model.currentDiffFile {
            let rows = model.diffRows
            let notes = file.noteCounts(model.sessionNotes)
            let cards = model.diffCards
            let threads = model.diffThreadLayout(for: file)
            let threadsByHunk = Dictionary(
                grouping: threads.byRow.flatMap { row, found in found.map { (file.rows[row].hunk, $0) } },
                by: \.0
            ).mapValues { $0.map(\.1) }
            let draft = model.diffNote.flatMap { $0.fileID == file.id ? $0 : nil }
            VStack(alignment: .leading, spacing: 0) {
                fileHeader(file)
                if file.binary {
                    Text("Binary file").foregroundStyle(Theme.fg3).padding(18)
                    Spacer()
                } else {
                    ScrollViewReader { proxy in
                        ListScroll(model.diffSplit ? .vertical : [.vertical, .horizontal]) {
                            ListStack(alignment: .leading, spacing: 0) {
                                if !threads.onFile.isEmpty {
                                    Text("Comments on lines this diff does not show")
                                        .font(Theme.ui(11.5, weight: .medium)).foregroundStyle(Theme.fg3)
                                        .padding(.leading, 70).padding(.top, 10).padding(.bottom, 2)
                                    ForEach(threads.onFile) { card in
                                        ThreadCardView(card: card).frame(width: model.diffSplit ? nil : bodyWidth)
                                    }
                                }
                                if model.diffSplit {
                                    ForEach(Array(file.hunks.enumerated()), id: \.offset) { index, hunk in
                                        hunkHeader(hunk.header, isCursor: false, notes: notes[index] ?? 0)
                                        ForEach(
                                            Array(DiffParser.splitRows(hunk).enumerated()),
                                            id: \.offset
                                        ) { _, pair in
                                            HStack(spacing: 0) {
                                                SplitHalf(line: pair.left, side: .old).frame(
                                                    maxWidth: .infinity,
                                                    alignment: .leading
                                                )
                                                Theme.line.frame(width: 1)
                                                SplitHalf(line: pair.right, side: .new).frame(
                                                    maxWidth: .infinity,
                                                    alignment: .leading
                                                )
                                            }
                                        }
                                        // The split view has no per-line rows: its cards and composer sit under the
                                        // hunk.
                                        ForEach(cards.values.flatMap { $0 }
                                            .filter { file.hunkOfCard($0) == index })
                                        { card in
                                            NoteCardView(card: card, pull: file.pull)
                                        }
                                        ForEach(threadsByHunk[index] ?? []) { card in ThreadCardView(card: card) }
                                        if let draft, draft.hunk == index { NoteComposer(draft: draft) }
                                    }
                                } else {
                                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                                        Group {
                                            switch row {
                                            case let .header(hunk, text): hunkHeader(
                                                    text,
                                                    isCursor: index == model.diffRow,
                                                    notes: notes[hunk] ?? 0
                                                )
                                                .modifier(DiffRowHover(pointer: true))
                                                .help("Click to select the hunk")
                                            case let .line(_, line): UnifiedLine(
                                                    line: line,
                                                    isCursor: index == model.diffRow,
                                                    commentLabel: file
                                                        .pull == nil ? "Add a note" : "Add a note or PR comment",
                                                    compose: { model.composeDiffNote(row: index) }
                                                )
                                                .modifier(DiffRowHover(pointer: false))
                                            }
                                        }
                                        .overlay {
                                            if selection?.contains(index) == true {
                                                Theme.block.opacity(0.18).allowsHitTesting(false)
                                            }
                                        }
                                        .tap { click(row, at: index) }
                                        .simultaneousGesture(TapGesture(count: 2).onEnded {
                                            model.clickDiffLine(index, open: true)
                                        })
                                        .onGeometryChange(for: CGRect.self) {
                                            $0.frame(in: .named(DiffRowFrames.space))
                                        } action: { rowFrames.rows[index] = $0 }
                                        .rightClickMenu {
                                            model.rightClickDiff(file: model.diffFileIndex, row: index)
                                        } _: {
                                            model.diffMenu(file: model.diffFileIndex, row: index)
                                        }
                                        .id(index)
                                        ForEach(cards[index] ?? []) { card in
                                            NoteCardView(card: card, pull: file.pull).frame(width: bodyWidth)
                                        }
                                        ForEach(threads.byRow[index] ?? []) { card in
                                            ThreadCardView(card: card).frame(width: bodyWidth)
                                        }
                                        if let draft, draft.row == index {
                                            NoteComposer(draft: draft).frame(width: bodyWidth)
                                        }
                                    }
                                }
                            }
                            .coordinateSpace(.named(DiffRowFrames.space))
                            .simultaneousGesture(
                                DragGesture(minimumDistance: 4, coordinateSpace: .named(DiffRowFrames.space))
                                    .onChanged { drag in
                                        guard !model.diffSplit, let start = rowFrames.row(at: drag.startLocation.y),
                                              let end = rowFrames.row(at: drag.location.y)
                                        else { return }
                                        model.dragDiff(from: start, to: end)
                                    }
                                    // A drag that began on the gutter's + ends in the composer, under the last line.
                                    .onEnded { drag in
                                        guard !model.diffSplit, drag.startLocation.x <= 28,
                                              let start = rowFrames.row(at: drag.startLocation.y),
                                              let end = rowFrames.row(at: drag.location.y)
                                        else { return }
                                        model.composeDiffNote(row: start, to: end)
                                    }
                            )
                            .padding(.bottom, 20)
                        }
                        .defaultScrollAnchor(.topLeading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { bodyWidth = $0 }
                        .onChange(of: model.diffRow) { proxy.scrollTo(model.diffRow, anchor: .center) }
                        .onChange(of: file.id) { rowFrames.rows = [:] }
                    }
                }
            }
        } else {
            Text(model.diffLoading ? "Loading the diff…" : "No changes in this scope.")
                .font(Theme.ui(12.5))
                .foregroundStyle(Theme.fg3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The file's path and size, how to leave a note, and the unified or split view (the one you are not in switches
    /// to it, as `t` does).
    private func fileHeader(_ file: FileDiff) -> some View {
        HStack(spacing: 10) {
            if !model.diffHasSidebar {
                // Without the sidebar the list is a screen: a way back to it, as ⎋ is.
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left").font(.system(size: 10, weight: .semibold))
                    Text("Files").font(Theme.ui(12, weight: .medium))
                }
                .foregroundStyle(Theme.fg)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
                .fixedSize()
                .clickRuns(CommandInvocation(name: "diff.back"))
                .axID("diff-back")
            }
            Text(file.path).font(Theme.mono(12.5, weight: .medium)).lineLimit(1).truncationMode(.head)
            Text(
                bodyWidth < 520
                    ? "+\(file.additions) −\(file.deletions)"
                    : "\(file.hunks.count) hunk\(file.hunks.count == 1 ? "" : "s") · +\(file.additions) −\(file.deletions)"
            )
            .font(Theme.mono(11.5))
            .foregroundStyle(Theme.fg3)
            .layoutPriority(1)
            Spacer(minLength: 12)
            // A narrow window keeps the path, the size and the position: the hint and the split toggle need room.
            if bodyWidth >= 760 {
                Text(file
                    .pull == nil ? "Hover a line and press + to leave a note" : "Hover a line and press + to comment")
                    .font(Theme.ui(12)).foregroundStyle(Theme.fg2).lineLimit(1)
            }
            if bodyWidth >= 520 {
                HStack(spacing: 0) {
                    segment("Unified", on: !model.diffSplit).clickRuns(model.diffSplit ? splitToggle : nil)
                    segment("Split", on: model.diffSplit).clickRuns(model.diffSplit ? nil : splitToggle)
                }
                .padding(2)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
            }
            Text("\(model.diffFileIndex + 1)/\(model.diffFiles.count)").font(Theme.mono(11.5))
                .foregroundStyle(Theme.fg3)
        }
        .padding(.horizontal, 18)
        .frame(height: 44)
        .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
    }

    private var selection: ClosedRange<Int>? { model.diffCursor.selection }

    /// A click on a hunk's header selects the hunk, on a line moves the cursor there; ⇧ selects from the cursor.
    private func click(_ row: DiffRow, at index: Int) {
        let shift = NSEvent.modifierFlags.contains(.shift)
        if case let .header(hunk, _) = row, !shift {
            model.clickDiffHunk(hunk)
        } else {
            model.clickDiffLine(index, extend: shift)
        }
    }

    private func hunkHeader(_ text: String, isCursor: Bool, notes: Int) -> some View {
        HStack(spacing: 10) {
            Text(text)
                .font(Theme.mono(11.5))
                .foregroundStyle(Theme.fg3)
            if notes > 0 {
                // Notes queued on this hunk, not sent yet.
                HStack(spacing: 4) {
                    Image(systemName: "text.bubble").font(.system(size: 10))
                    Text("\(notes) note\(notes == 1 ? "" : "s")").font(Theme.ui(11, weight: .medium))
                }
                .foregroundStyle(Theme.block)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 4).fill(Theme.block.opacity(0.16)))
                .fixedSize()
            }
        }
        .padding(.leading, 116)
        .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
        .background(isCursor ? Theme.bg3 : Theme.bg2)
    }
}

/// The unified diff's row frames, in the body's coordinates: a drag looks up the rows under it. Not observed, so a
/// frame changing redraws nothing.
@MainActor final class DiffRowFrames {
    static let space = "diffRows"
    var rows: [Int: CGRect] = [:]

    /// The row at `y`: the last that starts above it, so a drag past the end or over a comment box stays on a row.
    func row(at y: CGFloat) -> Int? {
        rows.filter { $0.value.minY <= y }.max { $0.value.minY < $1.value.minY }?.key
            ?? rows.min { $0.value.minY < $1.value.minY }?.key
    }
}

/// A row of the diff says it can be clicked: a faint highlight while hovered, and the pointing hand where a click
/// does more than move the cursor (a file, a hunk's header).
private struct DiffRowHover: ViewModifier {
    let pointer: Bool
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .overlay { if hovering { Theme.fg.opacity(0.04).allowsHitTesting(false) } }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .pointerStyle(pointer ? .link : nil)
    }
}

/// The composer under the lines being commented on: the range named, the words, and where they go. Add to batch (↩)
/// keeps the note as a card and counts it in the header; Send now (⌘↩) delivers it at once (a PR comment posts it).
private struct NoteComposer: View {
    @Environment(AppModel.self) private var model
    let draft: HunkNoteDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(draft.title).font(Theme.ui(12)).foregroundStyle(Theme.fg3).lineLimit(1).truncationMode(.head)
            HStack(alignment: .bottom, spacing: 0) {
                CaretText(input: draft.input, caret: Theme.busy)
                    .font(Theme.ui(13.5))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
            HStack(spacing: 8) {
                targetChoice
                Spacer(minLength: 12)
                let queued = model.queuedNotes(repo: draft.repo)
                if queued > 0, draft.target == .agent {
                    Text("\(queued) in the batch").font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
                }
                Text("Cancel").calmButtonLabel(.secondary, small: true)
                    .tap(radius: Theme.Radius.control) { model.pressDiffNote(.cancel) }
                    .help("Close the composer (⎋)")
                    .axID("diff-note-cancel")
                if draft.target == .agent {
                    Text("Add to batch").calmButtonLabel(.secondary, small: true)
                        .tap(radius: Theme.Radius.control) { model.pressDiffNote(.addToBatch) }
                        .help("Keep it as a card and count it in the header (↩)")
                        .axID("diff-note-add")
                }
                Text(draft.target == .agent ? "Send now" : "Post comment").calmButtonLabel(.primary, small: true)
                    .tap(radius: Theme.Radius.control) { model.pressDiffNote(.sendNow) }
                    .help(draft.target == .agent
                        ? "Send it to the agent at once (⌘↩)" : "Post it to GitHub as a review comment (⌘↩)")
                    .axID("diff-note-send")
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(
            Theme.busy.opacity(0.7),
            lineWidth: 1.5
        ))
        .padding(.leading, 70)
        .padding(.trailing, 16)
        .padding(.vertical, 6)
        .shotRegion(.diffNote)
    }

    /// To the agent, and (in a pull request's diff) PR comment.
    @ViewBuilder private var targetChoice: some View {
        if draft.canPostToPR {
            HStack(spacing: 0) {
                choice("To the agent", .agent)
                choice("PR comment", .prComment)
            }
            .padding(2)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised))
            .help("⇥ switches")
        } else {
            Text("To the agent").font(Theme.ui(12, weight: .medium)).foregroundStyle(Theme.fg2)
        }
    }

    private func choice(_ title: String, _ target: NoteTarget) -> some View {
        let on = draft.target == target
        return Text(title)
            .font(Theme.ui(12, weight: on ? .semibold : .regular))
            .foregroundStyle(on ? Theme.fg : Theme.fg2)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .heedSelected(on, radius: 6)
            .tap(radius: 6) { model.chooseNoteTarget(target) }
    }
}

/// A note under its line. In the batch it is amber, with Edit and Remove; sent to the agent, or posted to the pull
/// request, it stays as a grey card so the reviewer sees what was said.
private struct NoteCardView: View {
    @Environment(AppModel.self) private var model
    let card: NoteCard
    let pull: Int?

    var body: some View {
        let queued = card.isQueued
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: card.state == .posted ? "arrow.triangle.pull" : "text.bubble")
                    .font(.system(size: 11)).foregroundStyle(queued ? Theme.block : Theme.fg3)
                Text(card.state == .posted ? "PR comment" : "Note for the agent")
                    .font(Theme.ui(12, weight: .medium)).foregroundStyle(queued ? Theme.fg : Theme.fg2)
                Text(card.stateText(pull: pull)).font(Theme.ui(11)).foregroundStyle(Theme.fg3)
                    .padding(.horizontal, 7).padding(.vertical, 1)
                    .background(Capsule().fill(Theme.raised))
                Spacer()
                if queued {
                    Text("Edit").foregroundStyle(Theme.fg2)
                        .tap { model.perform(CommandInvocation(name: "diff.note.edit", arguments: [card.id])) }
                        .axID("diff-note-edit")
                    Text("·").foregroundStyle(Theme.fg3)
                    Text("Remove").foregroundStyle(Theme.fg2)
                        .tap { model.perform(CommandInvocation(name: "diff.note.remove", arguments: [card.id])) }
                        .axID("diff-note-remove")
                }
            }
            .font(Theme.ui(12))
            Text(card.text).font(Theme.ui(13)).foregroundStyle(queued ? Theme.fg : Theme.fg2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(queued ? Theme.block.opacity(0.10) : Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(queued ? Theme.block.opacity(0.45) : Theme.hairline2))
        .padding(.leading, 70)
        .padding(.trailing, 16)
        .padding(.vertical, 5)
    }
}

/// A review thread of the pull request under the line it is about: who wrote it, what it says as plain text, where it
/// stands, and what to do with it. Picked for the agent it is amber, in the batch; sent, skipped or resolved it is
/// grey. A comment from a bot or a stranger says it is not sent automatically: only picking it sends it.
private struct ThreadCardView: View {
    @Environment(AppModel.self) private var model
    let card: ThreadCard

    var body: some View {
        let picked = card.state == .picked
        let quiet = [.sent, .skipped, .resolved].contains(card.state)
        let focused = model.diffThreadFocus == card.id
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "bubble.left").font(.system(size: 11))
                    .foregroundStyle(picked ? Theme.block : Theme.fg3)
                Text("@\(card.author)").font(Theme.ui(12, weight: .medium))
                    .foregroundStyle(quiet ? Theme.fg2 : Theme.fg)
                if card.isBot { chip("bot", tint: Theme.fg2) }
                chip(card.stateText, tint: picked ? Theme.block : card.state == .open ? Theme.busy : Theme.fg3)
                if card.replies > 0 {
                    Text("\(card.replies) repl\(card.replies == 1 ? "y" : "ies")").font(Theme.ui(11))
                        .foregroundStyle(Theme.fg3)
                }
                Spacer(minLength: 12)
                if card.canPick {
                    KeyHint(
                        "diff.thread.pick", [card.id], scope: "diff",
                        label: picked ? "Take it out of the batch" : "Send to the agent", color: Theme.fg2
                    )
                    if card.state != .skipped {
                        KeyHint("diff.thread.skip", [card.id], scope: "diff", label: "Skip", color: Theme.fg2)
                    }
                }
            }
            .font(Theme.ui(12))
            if let note = card.outsideNote {
                Text(note).font(Theme.ui(11.5)).foregroundStyle(Theme.fg3)
            }
            ForEach(Array(card.blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case let .text(text):
                    Text(text).font(Theme.ui(13)).foregroundStyle(quiet ? Theme.fg2 : Theme.fg)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                case let .code(code, suggestion):
                    VStack(alignment: .leading, spacing: 4) {
                        if suggestion {
                            Text("Suggested change").font(Theme.ui(11, weight: .medium)).foregroundStyle(Theme.fg3)
                        }
                        Text(code).font(Theme.mono(11.5)).foregroundStyle(Theme.fg2).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.pane))
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heedPicked(picked)
        .heedSelected(focused && !picked, radius: 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.bg2))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.hairline2))
        .padding(.leading, 70)
        .padding(.trailing, 16)
        .padding(.vertical, 5)
        .id("thread-\(card.id)")
        .axID("diff-thread")
    }

    private func chip(_ text: String, tint: Color) -> some View {
        Text(text).font(Theme.ui(11)).foregroundStyle(tint)
            .padding(.horizontal, 7).padding(.vertical, 1)
            .background(Capsule().fill(Theme.raised))
    }
}

private struct UnifiedLine: View {
    let line: DiffLine
    let isCursor: Bool
    let commentLabel: String
    /// The gutter's + clicked. A drag from it over more lines is the list's (it ends in the composer).
    let compose: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 0) {
            Text(line.oldNumber.map(String.init) ?? "").frame(width: 46, alignment: .trailing)
            Text(line.newNumber.map(String.init) ?? "").frame(width: 46, alignment: .trailing)
            Text(marker).frame(width: 24)
            Text(Highlighter.attributed(line)).fixedSize()
            Spacer(minLength: 0)
        }
        .font(Theme.mono(12))
        .foregroundStyle(Theme.fg3)
        .frame(minHeight: 21)
        .background(background)
        .heedCursorWash(isCursor)
        .overlay(alignment: .leading) {
            // The + in the gutter, on the line under the pointer: click it, or drag it over more lines.
            if hovering {
                Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.onAccent)
                    .frame(width: 18, height: 18)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.busy))
                    .tap(radius: 5) { compose() }
                    .help(commentLabel)
                    .padding(.leading, 4)
                    .axID("diff-add-note")
            }
        }
        .onHover { hovering = $0 }
    }

    private var marker: String {
        switch line.kind {
        case .added: "+"
        case .deleted: "−"
        case .context: ""
        }
    }

    private var background: Color {
        switch line.kind {
        case .added: Theme.done.opacity(0.12)
        case .deleted: Theme.err.opacity(0.12)
        case .context: .clear
        }
    }
}

private struct SplitHalf: View {
    enum Side { case old, new }
    let line: DiffLine?
    let side: Side

    var body: some View {
        HStack(spacing: 0) {
            Text(number).frame(width: 46, alignment: .trailing).foregroundStyle(Theme.fg3)
            Text("  ")
            if let line { Text(Highlighter.attributed(line)).lineLimit(1).truncationMode(.tail) }
            Spacer(minLength: 0)
        }
        .font(Theme.mono(12))
        .frame(minHeight: 21)
        .background(background)
    }

    private var number: String {
        guard let line else { return "" }
        return (side == .old ? line.oldNumber : line.newNumber).map(String.init) ?? ""
    }

    private var background: Color {
        switch line?.kind {
        case .added: Theme.done.opacity(0.12)
        case .deleted: Theme.err.opacity(0.12)
        case .context: .clear
        case nil: Theme.bg2
        }
    }
}

/// A small language-agnostic highlighter: comments, strings, numbers and common keywords, plus the word-level
/// change of a paired line. Tree-sitter can replace it per language later.
enum Highlighter {
    static let keywords: Set<String> = [
        "public", "private", "protected", "internal", "static", "final", "sealed", "class", "struct", "enum",
        "interface", "protocol", "extension", "func", "fn", "def", "let", "var", "const", "val", "if", "else", "for",
        "while", "return", "new", "true", "false", "null", "nil", "none", "import", "using", "namespace", "package",
        "async", "await", "try", "catch", "throw", "throws", "switch", "case", "default", "break", "continue", "in",
        "is", "as", "void", "bool", "string", "int", "readonly", "override", "virtual", "self", "this", "super",
        "guard", "where", "type", "impl", "pub", "mut", "match", "from", "export", "function",
    ]

    static func attributed(_ line: DiffLine) -> AttributedString {
        let text = line.text
        var result = AttributedString(text)
        result.foregroundColor = line.kind == .context ? Theme.terminalText : Theme.fg
        let chars = Array(text)
        var index = 0
        func range(_ start: Int, _ end: Int) -> Range<AttributedString.Index>? {
            let lower = result.index(result.startIndex, offsetByCharacters: start)
            let upper = result.index(result.startIndex, offsetByCharacters: end)
            return lower ..< upper
        }
        while index < chars.count {
            let char = chars[index]
            let slashes = char == "/" && index + 1 < chars.count && chars[index + 1] == "/"
            let hash = char == "#" && chars[..<index].allSatisfy(\.isWhitespace)
            if slashes || hash {
                if let span = range(index, chars.count) { result[span].foregroundColor = Theme.dim }
                break
            }
            if char == "\"" || char == "'" || char == "`" {
                var end = index + 1
                while end < chars.count, chars[end] != char {
                    end += chars[end] == "\\" ? 2 : 1
                }
                end = min(end + 1, chars.count)
                if let span = range(index, end) { result[span].foregroundColor = Color.adaptive(0xC2D58A) }
                index = end
                continue
            }
            if char.isLetter || char == "_" {
                var end = index
                while end < chars.count, chars[end].isLetter || chars[end].isNumber || chars[end] == "_" {
                    end += 1
                }
                if keywords.contains(String(chars[index ..< end])), let span = range(index, end) {
                    result[span].foregroundColor = Theme.busy
                }
                index = end
                continue
            }
            if char.isNumber,
               let span = range(index, index + 1) { result[span].foregroundColor = Color.adaptive(0xFFB88F) }
            index += 1
        }
        if let changed = line.changed, let span = range(changed.lowerBound, changed.upperBound) {
            result[span].backgroundColor = line.kind == .added ? Theme.done.opacity(0.32) : Theme.err.opacity(0.32)
        }
        return result
    }
}
