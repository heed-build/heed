import Foundation

/// What a cleanup sweep would do, decided before anything is removed (the Repos banner shows it).
public struct SweepPlan: Equatable, Sendable {
    public struct Removal: Equatable, Sendable {
        public let worktree: Worktree
        public let idleDays: Int
        /// Sessions on this worktree; they move to history as cleaned up.
        public let sessions: [String]
        public let deleteBranch: Bool
        /// Why it holds work that exists nowhere else (`Sweep.unsafe`), when it does: removing it by hand saves that
        /// work as an archive ref first. The sweep never plans such a removal.
        public let saving: String?

        /// "idle 21d", or "no activity recorded" when nothing dated was ever seen there.
        public var idleText: String {
            idleDays > 36500 ? "no activity recorded" : "idle \(idleDays)d"
        }

        public init(
            worktree: Worktree, idleDays: Int, sessions: [String], deleteBranch: Bool, saving: String? = nil
        ) {
            self.worktree = worktree
            self.idleDays = idleDays
            self.sessions = sessions
            self.deleteBranch = deleteBranch
            self.saving = saving
        }
    }

    public struct Skip: Equatable, Sendable {
        public let worktree: Worktree
        public let reason: String
    }

    /// A closed chat's scratch folder, long enough closed to go.
    public struct ChatRemoval: Equatable, Sendable {
        /// The chat's History entry.
        public let id: String
        public let title: String
        public let path: String
        public let closedDays: Int

        public init(id: String, title: String, path: String, closedDays: Int) {
            self.id = id
            self.title = title
            self.path = path
            self.closedDays = closedDays
        }

        /// The folder's name, as the sweep's list shows it.
        public var name: String { (path as NSString).lastPathComponent }
    }

    public var removals: [Removal]
    public var skips: [Skip]
    /// Scratch folders of chats closed `Sweep.chatDays` or more ago.
    public var chatRemovals: [ChatRemoval]
    /// The idle worktree closest to the threshold that is not due yet, and how many days until it is.
    public var next: (worktree: Worktree, days: Int)?
    /// Archive refs past `[cleanup] keep_archive_days`: the sweep deletes them.
    public var expired: [ArchiveRef]

    public init(
        removals: [Removal], skips: [Skip], next: (worktree: Worktree, days: Int)?, chatRemovals: [ChatRemoval] = [],
        expired: [ArchiveRef] = []
    ) {
        self.removals = removals
        self.skips = skips
        self.next = next
        self.chatRemovals = chatRemovals
        self.expired = expired
    }

    public static func == (lhs: SweepPlan, rhs: SweepPlan) -> Bool {
        lhs.removals == rhs.removals && lhs.skips == rhs.skips && lhs.next?.worktree == rhs.next?.worktree
            && lhs.next?.days == rhs.next?.days && lhs.chatRemovals == rhs.chatRemovals && lhs.expired == rhs.expired
    }

    /// Whether running it changes anything.
    public var isEmpty: Bool { removals.isEmpty && chatRemovals.isEmpty && expired.isEmpty }

    public var summary: String {
        if removals.isEmpty, skips.isEmpty, chatRemovals.isEmpty, expired.isEmpty, next == nil {
            return "Nothing to clean up."
        }
        if removals.isEmpty, skips.isEmpty, chatRemovals.isEmpty, expired.isEmpty {
            return next
                .map {
                    "Nothing past the threshold. Closest: \($0.worktree.repo.name)/\($0.worktree.branch ?? "") in \($0.days)d."
                }
                ?? "Nothing to clean up."
        }
        var parts: [String] = []
        if !removals.isEmpty { parts.append("removes \(removals.count) worktree\(removals.count == 1 ? "" : "s")") }
        if !chatRemovals.isEmpty {
            parts.append(
                "\(removals.isEmpty ? "removes " : "")\(chatRemovals.count) chat scratch folder"
                    + (chatRemovals.count == 1 ? "" : "s")
            )
        }
        if !skips.isEmpty { parts.append("skips \(skips.count) with unsaved work") }
        if !expired.isEmpty {
            parts.append("drops \(expired.count) saved archive\(expired.count == 1 ? "" : "s")")
        }
        return "Cleanup " + parts.joined(separator: ", ") + "."
    }
}

public enum Sweep {
    /// A closed chat's scratch folder goes this many days after it closed.
    public static let chatDays = 30

    /// Plans a sweep over every added worktree of every known repo; the same rules apply wherever a worktree lives.
    /// Off unless `rule.enabled`. `lastCommit` gives each worktree's last commit date when known. Closed chats'
    /// scratch folders on this Mac go `chatDays` after they closed, never a pinned one's, never one outside the chats
    /// root, and once only: the entry's timeline then ends with `chatRemovedNote`. No IO: the plan is drawn in Repos.
    public static func plan(
        domain: Domain, rule: CleanupRule, lastCommit: [String: Date] = [:], now: Date = Date(),
        chatsRoot: String = Chats.localRoot
    ) -> SweepPlan {
        guard rule.enabled else { return SweepPlan(removals: [], skips: [], next: nil) }
        var removals: [SweepPlan.Removal] = []
        var skips: [SweepPlan.Skip] = []
        var next: (Worktree, Int)?
        // Worktrees on hosts are not the sweep's: it runs git here, and heed does not clean hosts up (yet).
        for worktree in domain.worktrees where !worktree.isMain && worktree.location.isLocal {
            let sessions = domain.sessions.filter { $0.branch == worktree.branch && $0.repos.contains(worktree.repo) }
            if sessions.contains(where: \.pinned) { continue }
            let activity = lastActivity(of: worktree, sessions: sessions, domain: domain, lastCommit: lastCommit)
            let idle = Int(now.timeIntervalSince(activity) / 86400)
            guard idle >= rule.idleDays else {
                let remaining = rule.idleDays - idle
                if next == nil || remaining < next!.1 { next = (worktree, remaining) }
                continue
            }
            if let reason = unsafe(worktree) {
                skips.append(SweepPlan.Skip(worktree: worktree, reason: reason))
                continue
            }
            removals.append(SweepPlan.Removal(
                worktree: worktree, idleDays: idle, sessions: sessions.map(\.id),
                deleteBranch: rule.deleteBranch && worktree.branch != nil
            ))
        }
        let chats = domain.history.compactMap { entry -> SweepPlan.ChatRemoval? in
            let session = entry.session
            guard let chat = session.chat, chat.kind == .scratch, session.location.isLocal, !session.pinned,
                  Chats.isScratch(chat.path, root: chatsRoot), session.timeline.last?.text != chatRemovedNote
            else { return nil }
            let days = Int(now.timeIntervalSince(entry.closedAt) / 86400)
            guard days >= chatDays else { return nil }
            return SweepPlan.ChatRemoval(id: entry.id, title: session.title, path: chat.path, closedDays: days)
        }
        let expired = Archive.expired(domain.archives, keepDays: rule.keepArchiveDays, now: now)
        return SweepPlan(removals: removals, skips: skips, next: next, chatRemovals: chats, expired: expired)
    }

    /// What a closed chat's timeline ends with once the sweep removed its scratch folder.
    public static let chatRemovedNote = "scratch folder removed by the cleanup sweep"

    /// Removes closed chats' scratch folders, each checked again to be one directly under the chats root (one already
    /// gone counts as removed), and notes it on each entry. File IO: call it off the main actor.
    public static func removeChatFolders(
        _ removals: [SweepPlan.ChatRemoval], domain: Domain, chatsRoot: String = Chats.localRoot, now: Date = Date()
    ) -> (changes: [DomainChange], failures: [String]) {
        var changes: [DomainChange] = []
        var failures: [String] = []
        for removal in removals {
            guard Chats.isScratch(removal.path, root: chatsRoot) else {
                failures.append("\(removal.path): not a scratch folder")
                continue
            }
            if FileManager.default.fileExists(atPath: removal.path) {
                do {
                    try FileManager.default.removeItem(atPath: removal.path)
                } catch {
                    failures.append("\(removal.path): \(error.localizedDescription)")
                    continue
                }
            }
            guard var entry = domain.history.first(where: { $0.id == removal.id }) else { continue }
            entry.session.record(chatRemovedNote, at: now)
            changes.append(.historyUpdated(entry))
        }
        return (changes, failures)
    }

    /// Why a worktree must not be removed: dirty, unpushed, or status unknown. Nil when it is safe.
    public static func unsafe(_ worktree: Worktree) -> String? {
        guard let status = worktree.status else { return "status unknown" }
        if status.isDirty { return "uncommitted changes" }
        if status
            .hasUnpushedWork { return status.upstream == nil ? "never pushed" : "\(status.ahead) unpushed commits" }
        return nil
    }

    /// The latest of: sessions' activity (agent output, keystrokes, hook events), the last commit, PR updates.
    static func lastActivity(
        of worktree: Worktree, sessions: [Session], domain: Domain, lastCommit: [String: Date]
    ) -> Date {
        var dates = sessions.map(\.lastActivity)
        if let commit = lastCommit[worktree.path] { dates.append(commit) }
        dates += domain.github.pulls.filter { $0.ref.repo == worktree.repo && $0.headBranch == worktree.branch }
            .map(\.updatedAt)
        return dates.max() ?? .distantPast
    }

    /// What running a plan did.
    public struct Result: Sendable {
        /// Worktree lists refreshed, affected sessions closed into history as cleaned up, archives saved and listed.
        public var changes: [DomainChange] = []
        public var failures: [Failure] = []
        /// What was saved before each removal.
        public var saved: [ArchiveRef] = []
        /// Things worth knowing about removals that went through (work that could not be saved because its folder was
        /// already gone).
        public var notes: [String] = []
    }

    /// One thing the sweep did not do.
    public struct Failure: Equatable, Sendable {
        /// What it was about: a worktree's path, an archive's name, a scratch folder.
        public let subject: String
        /// The plain reason identical failures group under (`GitFailure.reason`).
        public let reason: String
        /// The raw message, for the log.
        public let detail: String
        /// What the subject is, for counting ("worktree", "archive", "scratch folder").
        public let noun: String
        /// The command that failed, how it ended and what it printed, for the log's entry.
        public let command: String?
        public let output: String?
        /// A sentence on why, and a change heed may make before trying again.
        public let why: String?
        public let fix: DiagnosticFix?
        /// A folder a shell may open in: the worktree, while it is there on this Mac.
        public let shellPath: String?

        public init(
            subject: String, reason: String, detail: String, noun: String = "worktree", command: String? = nil,
            output: String? = nil, why: String? = nil, fix: DiagnosticFix? = nil, shellPath: String? = nil
        ) {
            self.subject = subject
            self.reason = reason
            self.detail = detail
            self.noun = noun
            self.command = command
            self.output = output
            self.why = why
            self.fix = fix
            self.shellPath = shellPath
        }

        /// A failed git call on `subject`, with everything the log's entry shows.
        static func git(
            _ error: Error, subject: String, detail: String, noun: String = "worktree", in repo: RepoRecord,
            shellPath: String? = nil
        ) -> Failure {
            Failure(
                subject: subject, reason: GitFailure.reason(error), detail: detail, noun: noun,
                command: GitFailure.command(error), output: GitFailure.output(error), why: GitFailure.why(error),
                fix: GitFailure.fix(error, in: repo), shellPath: shellPath
            )
        }
    }

    /// What a run says: a short line for the status bar and a detail per item for the message log.
    public struct Report: Equatable, Sendable {
        public var headline: String
        public var severity: NoticeSeverity
        /// One line per failure and note, for the log (never in the status bar).
        public var details: [String]
        /// The failures as the log's entry tells them; nil when nothing failed.
        public var diagnostic: Diagnostic?

        /// "cleaned up 3 worktrees" when all went; otherwise "cleanup skipped 11 worktrees: the folder is gone", with
        /// identical reasons counted together (`; 2 archives: git is busy in that repository`).
        public static func make(done: String, failures: [Failure], notes: [String] = []) -> Report {
            guard !failures.isEmpty else {
                return Report(headline: "cleaned up \(done)", severity: .info, details: notes)
            }
            var groups: [(noun: String, reason: String, count: Int)] = []
            for failure in failures {
                if let index = groups.firstIndex(where: { $0.noun == failure.noun && $0.reason == failure.reason }) {
                    groups[index].count += 1
                } else {
                    groups.append((failure.noun, failure.reason, 1))
                }
            }
            let parts = groups.map { group -> String in
                let noun = group.noun == "archive" && group.count != 1 ? "archives"
                    : group.noun == "scratch folder" && group.count != 1 ? "scratch folders"
                    : group.count == 1 ? group.noun : group.noun + "s"
                return "\(group.count) \(noun): \(group.reason)"
            }
            return Report(
                headline: "cleanup skipped " + parts.joined(separator: "; "), severity: .error,
                details: failures.map(\.detail) + notes, diagnostic: makeDiagnostic(failures, groups: groups.count)
            )
        }
    }

    private static func shellPath(_ worktree: Worktree) -> String? {
        worktree.location.isLocal && FileManager.default.fileExists(atPath: worktree.path) ? worktree.path : nil
    }

    /// The log's entry for a run's failures: the largest group of identical reasons leads (its command, output and
    /// fix), every item folds underneath.
    static func makeDiagnostic(_ failures: [Failure], groups: Int) -> Diagnostic {
        var counts: [String: Int] = [:]
        for failure in failures {
            counts[failure.reason, default: 0] += 1
        }
        let most = counts.values.max() ?? 0
        let lead = failures.first { counts[$0.reason] == most } ?? failures[0]
        func plural(_ count: Int, _ noun: String) -> String {
            if count == 1 { return "1 \(noun)" }
            return "\(count) " +
                (noun == "archive" ? "archives" : noun == "scratch folder" ? "scratch folders" : noun + "s")
        }
        let subject = Set(failures.map(
            \.noun
        )).count == 1 ? plural(failures.count, lead.noun) : "\(failures.count) items"
        let headline = "Cleanup skipped \(subject)"
        // The card has room for a few words: a cause longer than that waits in the log, behind Details.
        let cause = groups == 1 ? lead.reason : "\(groups) different reasons"
        return Diagnostic(
            headline: headline, summary: cause.count <= 30 ? "\(headline) · \(cause)" : headline,
            what: "Cleanup left \(subject) in place. Each stays as it was and nothing is lost.",
            why: lead.why ?? lead.reason.prefix(1).uppercased() + lead.reason.dropFirst() + ".",
            command: lead.command, output: lead.output, fix: lead.fix, retry: .cleanup, leadReason: lead.reason,
            items: failures.map { Diagnostic.Item(subject: $0.subject, reason: $0.reason, shellPath: $0.shellPath) }
        )
    }

    /// Saves each planned worktree as an archive ref, then removes it (one that cannot be saved stays) and its branch;
    /// then drops the expired archives.
    public static func execute(_ plan: SweepPlan, domain: Domain, now: Date = Date()) async -> Result {
        var result = Result()
        var touchedRepos: [RepoRecord] = []
        var removed: [SweepPlan.Removal] = []
        for removal in plan.removals {
            let worktree = removal.worktree
            // The repo where the worktree lives: on a host, that host's clone, over ssh.
            guard let record = domain.repo(StartContext.id(worktree.repo, worktree.location)) else { continue }
            let saved: ArchiveRef
            do {
                saved = try await Archive.save(worktree, in: record, now: now)
            } catch {
                result.failures.append(.git(
                    error, subject: worktree.path,
                    detail: "\(worktree.path): not removed, its work could not be saved: \(error)", in: record,
                    shellPath: shellPath(worktree)
                ))
                continue
            }
            if !FileManager.default.fileExists(atPath: worktree.path), worktree.location.isLocal {
                result.notes.append(
                    "\(worktree.path): the folder was already gone, so only its commits were saved"
                        + (saved.said.map { " (\($0))" } ?? "")
                )
            }
            result.saved.append(saved)
            result.changes.append(.worktreeArchived(saved))
            do {
                // Uncommitted changes are in the archive now, so git may drop them with the worktree.
                _ = try await ProcessRunner.output(
                    on: record.location, "git",
                    ["-C", record.path, "worktree", "remove"] + (saved.wip == nil ? [] : ["--force"]) + [worktree.path],
                    caller: "cleanup.run"
                )
                if removal.deleteBranch, let branch = worktree.branch {
                    // Whatever was on it is pushed or in the archive, so -D only drops the local name.
                    _ = try? await ProcessRunner.output(
                        on: record.location, "git", ["-C", record.path, "branch", "-D", branch],
                        caller: "cleanup.run"
                    )
                }
                if !touchedRepos.contains(record) { touchedRepos.append(record) }
                removed.append(removal)
            } catch {
                result.failures.append(.git(
                    error, subject: worktree.path,
                    detail: "\(worktree.path): not removed, saved but could not be removed: \(error)", in: record,
                    shellPath: shellPath(worktree)
                ))
            }
        }
        for record in touchedRepos {
            if let listed = try? await Git.worktrees(of: record) {
                result.changes.append(.worktreesListed(repo: record.repo, listed))
            }
        }
        var closed: Set<String> = []
        for removal in removed {
            let note = result.saved.first { $0.repo == removal.worktree.repo && $0.location == removal.worktree.location
                && $0.branch == Archive.name(of: removal.worktree)
            }?.said
            for id in removal.sessions where !closed.contains(id) {
                guard var session = domain.session(id) else { continue }
                closed.insert(id)
                session.record("worktree cleaned up after \(removal.idleDays) idle days", at: now)
                if let note { session.record(note, at: now) }
                result.changes.append(.sessionClosed(HistoryEntry(
                    session: session,
                    closedAt: now,
                    outcome: .cleanedUp
                )))
            }
        }
        await prune(plan.expired, domain: domain, into: &result)
        return result
    }

    /// Deletes expired archives, and lists what is left in each repo they were in.
    private static func prune(_ expired: [ArchiveRef], domain: Domain, into result: inout Result) async {
        var touched: [RepoRecord] = []
        for ref in expired {
            guard let record = domain.repo(StartContext.id(ref.repo, ref.location)) else { continue }
            do {
                try await Archive.drop(ref, in: record)
                if !touched.contains(record) { touched.append(record) }
            } catch {
                result.failures.append(.git(
                    error, subject: ref.name, detail: "\(ref.name): \(error)", noun: "archive", in: record
                ))
            }
        }
        for record in touched {
            if let listed = await Archive.list(record) {
                result.changes.append(.archivesListed(repo: record.repo, location: record.location, listed))
            }
        }
    }
}

public extension Git {
    /// The date of the last commit in a worktree.
    static func lastCommitDate(at path: String, on location: Location = .local) async -> Date? {
        guard let text = try? await ProcessRunner.output(
            on: location, "git",
            ["-C", path, "log", "-1", "--format=%ct"],
            timeout: .seconds(5), caller: "cleanup.lastCommit"
        ),
            let seconds = TimeInterval(text.trimmingCharacters(in: .whitespacesAndNewlines))
        else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }
}
