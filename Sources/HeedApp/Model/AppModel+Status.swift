import AppKit
import Foundation
import HeedCore

/// The popover the status card opens over the window.
enum StatusPopover: Equatable {
    case log, worktree
}

/// The status card's notices, counts, message log, and the worktree and diff elements (design boards status-notices,
/// status-log and status-elements). Every message the app shows goes through `post`; `flash = …` is the same call
/// with the severity and source inferred from the words (`NoticeSeverity.infer`).
extension AppModel {
    // MARK: Notices

    /// HINT, COMMAND and the `/` line own the bar: a message waits until they are done.
    var noticesBlocked: Bool { mode == .hint || mode == .command || filtering }

    /// The message beside the crumb now, if there is one.
    var currentNotice: StatusNotice? {
        _ = noticeClock
        let now = isFixture ? (notices.notices.last?.shownAt ?? Date()) : Date()
        return notices.current(now: now, blocked: noticesBlocked)
    }

    /// Says `text` in the status card and keeps it in the log.
    func post(_ text: String, severity: NoticeSeverity? = nil, source: String? = nil, at now: Date = Date()) {
        notices.post(text, severity: severity, source: source, at: now)
        noticeBarChanged()
    }

    /// Says a failure in the status card (its summary and a Details link) and keeps the whole entry in the log.
    func post(_ diagnostic: Diagnostic, severity: NoticeSeverity = .error, source: String, at now: Date = Date()) {
        notices.post(diagnostic, severity: severity, source: source, at: now)
        noticeBarChanged()
    }

    /// Something changed what owns the bar (a mode, the `/` line) or what is on the card: start the clock of what
    /// waited, and set the timer that takes the message off.
    func noticeBarChanged() {
        let now = Date()
        if !noticesBlocked { notices.arm(now: now) }
        noticeTimer?.cancel()
        noticeClock = now
        // A fixture's card does not run out (a docs shot is taken some time after the key), so it is not timed.
        guard !isFixture, let expiry = notices.expiry(now: now, blocked: noticesBlocked) else { return }
        let wait = max(0.05, expiry.timeIntervalSince(now))
        noticeTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.noticeClock = Date()
        }
    }

    /// `flash = nil`: whatever is on the card goes, except an error, which stays until you clear it or press ⎋.
    func clearFlash() {
        notices.dismiss(errors: false, now: Date())
        noticeClock = Date()
    }

    // MARK: The message log

    func toggleNoticeLog() {
        if statusPopover == .log {
            statusPopover = nil
            return
        }
        // Reading the log is acting on what is on the card.
        notices.dismiss(errors: true, now: Date())
        notices.markRead()
        noticeClock = Date()
        noticeFilter = .all
        noticeCursor = notices.listed(.all).first?.id
        statusPopover = .log
    }

    /// The Details link: the log opens with the newest failure open under the cursor.
    func openNoticeDetails() {
        guard let failure = notices.newestDiagnostic else { return toggleNoticeLog() }
        if statusPopover != .log { toggleNoticeLog() }
        noticeFilter = .all
        noticeCursor = failure.id
        noticeOpen.insert(failure.id)
    }

    /// The entry under the cursor, when it is still listed.
    var cursorNotice: StatusNotice? {
        let listed = notices.listed(noticeFilter)
        return listed.first { $0.id == noticeCursor } ?? listed.first
    }

    private func moveNoticeCursor(_ step: Int) {
        let listed = notices.listed(noticeFilter)
        guard !listed.isEmpty else { return }
        let at = listed.firstIndex { $0.id == cursorNotice?.id } ?? 0
        noticeCursor = listed[min(max(at + step, 0), listed.count - 1)].id
    }

    func toggleNotice(_ id: Int) {
        noticeCursor = id
        if noticeOpen.contains(id) { noticeOpen.remove(id) } else { noticeOpen.insert(id) }
    }

    /// The failure the keys and buttons act on: the cursor's, or what says why there is none.
    private func cursorDiagnostic() -> Diagnostic? {
        guard let diagnostic = cursorNotice?.diagnostic else {
            say("this message has no details")
            return nil
        }
        return diagnostic
    }

    private func retryDiagnostic(_ diagnostic: Diagnostic, fixFirst: Bool) {
        guard !isFixture else { return say("fixture: no IO") }
        guard let retry = diagnostic.retry else { return say("nothing to run again") }
        statusPopover = nil
        Task { [weak self] in
            if fixFirst, let fix = diagnostic.fix {
                do { try await fix.apply() } catch {
                    self?.post("the fix did not work: \(error)", severity: .error, source: "heed")
                    return
                }
            }
            guard let self else { return }
            switch retry {
            case .cleanup: await runSweep(explicit: true)
            case let .toolchain(paneID): retryToolchain(paneID: paneID)
            }
        }
    }

    func copyDiagnostics(_ diagnostic: Diagnostic) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(diagnostic.copyText, forType: .string)
        say("copied the diagnostics")
    }

    func copyCommand(_ command: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        say("copied the command")
    }

    func openShell(in path: String) {
        guard !isFixture else { return say("fixture: would open a shell in \(Paths.abbreviate(path))") }
        statusPopover = nil
        newTab(in: path)
    }

    func performNotices(_ command: CommandInvocation) {
        switch command.name {
        case "notices.log": toggleNoticeLog()
        case "notices.filter":
            guard statusPopover == .log else { return toggleNoticeLog() }
            noticeFilter = noticeFilter.next
        case "notices.copy":
            let text = notices.copyText(noticeFilter)
            guard !text.isEmpty else { return say("no messages to copy") }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            statusPopover = nil
            say("copied \(notices.listed(noticeFilter).count) messages")
        case "notices.clear":
            notices.clear()
            noticeCursor = nil
            noticeOpen = []
            noticeItemsOpen = []
            noticeClock = Date()
            statusPopover = nil
        case "notices.dismiss":
            notices.dismiss(errors: true, now: Date())
            noticeClock = Date()
        case "notices.details": openNoticeDetails()
        case "notices.row": moveNoticeCursor(Int(command.arguments.first ?? "1") ?? 1)
        case "notices.toggle": if let id = cursorNotice?.id { toggleNotice(id) }
        case "notices.fix":
            guard let diagnostic = cursorDiagnostic() else { return }
            guard diagnostic.fix != nil else { return say("no fix for this one; Retry runs it again") }
            retryDiagnostic(diagnostic, fixFirst: true)
        case "notices.retry": if let diagnostic = cursorDiagnostic() { retryDiagnostic(diagnostic, fixFirst: false) }
        case "notices.diagnose": if let diagnostic = cursorDiagnostic() { copyDiagnostics(diagnostic) }
        case "notices.shell":
            guard let diagnostic = cursorDiagnostic() else { return }
            guard let path = diagnostic.firstShellPath else { return say("no folder to open a shell in") }
            openShell(in: path)
        case "notices.items":
            guard let id = cursorNotice?.id, cursorNotice?.diagnostic != nil else { return }
            if noticeItemsOpen.contains(id) { noticeItemsOpen.remove(id) } else { noticeItemsOpen.insert(id) }
        default: break
        }
    }

    func setNoticeFilter(_ filter: NoticeFilter) { noticeFilter = filter }

    // MARK: Worktree and diff

    /// The current session's worktree on this Mac or its host: what the status card names and its menu acts on.
    var statusWorktree: Worktree? {
        guard view == .sessions, let session = currentSession, !session.isChat else { return nil }
        return worktrees.first { session.owns($0) }
    }

    /// The diff element: files, lines added and removed against the base; nil until measured.
    var statusDiff: StatusElements.Diff? {
        guard let status = statusWorktree?.status, let files = status.files, let added = status.added,
              let removed = status.removed else { return nil }
        return StatusElements.Diff(files: files, added: added, removed: removed)
    }

    /// The worktree menu's entries now.
    var worktreeMenuEntries: [WorktreeMenu.Entry] {
        guard let worktree = statusWorktree else { return [] }
        let status = worktree.status
        return WorktreeMenu.entries(
            ahead: status?.ahead ?? 0, behind: status?.behind ?? 0, hasUpstream: status?.upstream != nil,
            isBranchOwn: ownBranch(of: worktree) != nil, base: status?.upstream
        )
    }

    /// The branch heed may push: the one the session works on, never the repo's default branch.
    private func ownBranch(of worktree: Worktree) -> String? {
        guard let branch = worktree.branch, !worktree.isMain,
              branch != repos.first(where: { $0.repo == worktree.repo })?.defaultBranch,
              !["main", "master"].contains(branch) else { return nil }
        return branch
    }

    func performWorktree(_ command: CommandInvocation) {
        if command.name == "worktree.menu" || command.name == "worktree.sync" {
            if statusPopover == .worktree { statusPopover = nil; return }
            guard statusWorktree != nil else { return say("no worktree here") }
            // The sync button opens the same menu on what it is about: the first of update and push that can run.
            worktreeMenuCursor = command.name == "worktree.sync" ? WorktreeMenu.syncCursor(worktreeMenuEntries) : 0
            statusPopover = .worktree
            return
        }
        if command.name == "worktree.row" {
            let count = worktreeMenuEntries.count
            guard count > 0 else { return }
            let step = Int(command.arguments.first ?? "1") ?? 1
            worktreeMenuCursor = (worktreeMenuCursor + step + count) % count
            return
        }
        if command.name == "worktree.run" {
            let entries = worktreeMenuEntries
            guard entries.indices.contains(worktreeMenuCursor) else { return }
            return performWorktree(CommandInvocation(name: entries[worktreeMenuCursor].command))
        }
        guard let worktree = statusWorktree else { return say("no worktree here") }
        statusPopover = nil
        switch command.name {
        case "worktree.reveal":
            guard worktree.location.isLocal
            else { return say("@\(worktree.location.hostName ?? "host") has this folder, not this Mac") }
            guard !isFixture else { return say("fixture: would show \(Paths.abbreviate(worktree.path)) in Finder") }
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: worktree.path)])
        case "worktree.copy": copyPath(worktree.path)
        case "worktree.shell": perform(CommandInvocation(name: "tab.new"))
        case "worktree.editor": openInEditor(directory: worktree.path, location: worktree.location)
        case "worktree.update": confirmUpdate(worktree)
        case "worktree.push": confirmPush(worktree)
        default: break
        }
    }

    private func confirmUpdate(_ worktree: Worktree) {
        let status = worktree.status
        guard WorktreeMenu.canUpdate(behind: status?.behind ?? 0, hasUpstream: status?.upstream != nil) else {
            return say("nothing to update: \(worktree.branch ?? "this worktree") is not behind its upstream")
        }
        let upstream = status?.upstream ?? "its upstream"
        ask(Confirmation(
            title: "Update \(worktree.branch ?? "the worktree") from \(upstream)?",
            lines: [
                "Fast-forwards \(Paths.abbreviate(worktree.path)) by \(status?.behind ?? 0) commits.",
                "A branch that has diverged is refused; nothing is merged or rewritten.",
            ],
            accept: "Update", destructive: false,
            action: { [weak self] in self?.runUpdate(worktree) }
        ))
    }

    private func runUpdate(_ worktree: Worktree) {
        guard !isFixture else { return say("fixture: no IO") }
        post("updating \(worktree.branch ?? "the worktree")…", severity: .info, source: "git")
        Task { [weak self] in
            let outcome = await Git.updateFromUpstream(at: worktree.path, on: worktree.location)
            self?.finish(outcome, source: "git")
        }
    }

    private func confirmPush(_ worktree: Worktree) {
        let status = worktree.status
        guard let branch = ownBranch(of: worktree) else {
            return post(
                "heed pushes a session's own branch only, not \(worktree.branch ?? "a detached HEAD")",
                severity: .warn,
                source: "git"
            )
        }
        guard WorktreeMenu.canPush(ahead: status?.ahead ?? 0, hasUpstream: status?.upstream != nil, isBranchOwn: true)
        else { return say("nothing to push") }
        let hasUpstream = status?.upstream != nil
        ask(Confirmation(
            title: "Push \(branch)?",
            lines: [
                hasUpstream ? "Sends \(status?.ahead ?? 0) commits to \(status?.upstream ?? "origin")."
                    : "Sends \(branch) to origin and sets it as the upstream.",
                "Never forced: a push git would refuse stays refused.",
            ],
            accept: "Push", destructive: false,
            action: { [weak self] in self?.runPush(worktree, branch: branch, hasUpstream: hasUpstream) }
        ))
    }

    private func runPush(_ worktree: Worktree, branch: String, hasUpstream: Bool) {
        guard !isFixture else { return say("fixture: no IO") }
        post("pushing \(branch)…", severity: .info, source: "git")
        Task { [weak self] in
            let outcome = await Git.pushOwnBranch(
                at: worktree.path, branch: branch, hasUpstream: hasUpstream, on: worktree.location
            )
            self?.finish(outcome, source: "git")
        }
    }

    private func finish(_ outcome: Git.Outcome, source: String) {
        switch outcome {
        case let .done(text): post(text, severity: .info, source: source)
        case let .refused(text): post(text, severity: .error, source: source)
        }
        if let session = currentSession { refreshWorktrees(of: session, force: true) }
    }
}
