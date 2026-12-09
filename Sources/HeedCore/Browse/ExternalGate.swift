import Foundation

/// The one place every entry point asks whether the work it is about is an external contributor's, and so whether
/// heed's own bootstrap (trust, tools, packages, the repo's `setup`, `.worktreeinclude` copies, task discovery that
/// evaluates repo files) may run for it. The principle: **heed never runs code from an external contributor's work as
/// a side effect of its own bootstrap, whatever button was pressed.**
///
/// The rule for who is external is `BrowseOrigin`'s (read its file-level comment); this adds what an entry point needs
/// beyond it: items whose author heed has not been able to read (`unknown`, which holds back like `external`, with its
/// own reason), several items at once (any external one holds the whole run back), and one answer type every caller
/// reads the same way.
///
/// A call site has one shape: make a `Subject` for each item the run or session is about (`Subject.item`, `.pull`,
/// `.issue`, `.place`), `ExternalGate.resolve` the ones whose permission is not known (through the cached
/// `WriteAccessBook`), and `ExternalGate.decide` with the entry point it is.
public enum ExternalGate {
    /// Where the question comes from. They all hold back the same way; the entry is what the notice names.
    public enum Entry: String, CaseIterable, Sendable {
        /// `s`, `S` and `t` in Browse, and adding items to a session.
        case browseStart
        /// The bulk panel's session verbs.
        case browseBulk
        /// The PR reader's `S`: continue the pull request in a new session.
        case prReaderStart
        /// The issues and pull requests a Start work prompt links (its chips).
        case startWorkLinks
        /// `G`: a goal made from picks.
        case goalFromPicks
        /// A goal's swarm worker starting on a task whose items are someone else's.
        case goalWorker
        /// A goal's reviewer making a worktree on one of the goal's branches.
        case goalReviewer
        /// Autopilot's runs and helpers on a pull request.
        case autopilotAction
        /// The Evaluations friction fix, and the goal's items it starts from.
        case evaluationFix
        /// An evaluation walk's clone.
        case evaluationWalk
        /// `R` in History: a closed session comes back.
        case reopen
        /// A worktree made again for a session that had one.
        case recreateWorktree

        /// Whether the answer is read from what the session recorded about where it started, not from items.
        public var fromRecord: Bool {
            switch self {
            case .reopen, .recreateWorktree: true
            default: false
            }
        }

        /// What it is, as the start of a notice: a noun phrase that takes "from an external contributor".
        public var label: String {
            switch self {
            case .browseStart: "Work picked in Browse"
            case .browseBulk: "Work picked in the bulk panel"
            case .prReaderStart: "The pull request"
            case .startWorkLinks: "Linked work"
            case .goalFromPicks: "The work in these picks"
            case .goalWorker: "The task's work"
            case .goalReviewer: "The goal's work"
            case .autopilotAction: "The pull request"
            case .evaluationFix: "The goal's work"
            case .evaluationWalk: "The walk's pull request"
            case .reopen, .recreateWorktree: "The session's work"
            }
        }
    }

    /// The one line a form, a card or a prompt gives for external work: where, who, and what heed does about it.
    public static func notice(_ work: ExternalWork, _ entry: Entry) -> String {
        "\(entry.label) from an external contributor (\(work.who)): installs and setup will be skipped."
    }

    /// The subjects for the links of a prompt, with what is already known of each (`known`, by `Subject.id`).
    public static func subjects(for links: [PromptLink], known: [String: Subject]) -> [Subject] {
        links.map { link in
            let fresh = Subject.link(link)
            return known[fresh.id].flatMap { $0.facts == nil ? nil : $0 } ?? fresh
        }
    }

    /// What the gate reads of the world: who you are, a repo's `trusted_authors`, and what `gh` has said about a
    /// member's permission (`WriteAccessBook`). Closures, so the gate is pure.
    public struct Context: Sendable {
        public var viewer: String?
        public var trustedAuthors: @Sendable (Repo) -> [String]
        public var memberCanWrite: @Sendable (Repo, String) -> Bool?

        public init(
            viewer: String?, trustedAuthors: @escaping @Sendable (Repo) -> [String] = { _ in [] },
            memberCanWrite: @escaping @Sendable (Repo, String) -> Bool? = { WriteAccessBook.shared.canWrite($0, $1) }
        ) {
            self.viewer = viewer
            self.trustedAuthors = trustedAuthors
            self.memberCanWrite = memberCanWrite
        }
    }

    /// One issue or pull request a run or session is about, with what heed knows of its author. `facts` nil: not read
    /// yet (or could not be), which counts as unknown.
    public struct Subject: Hashable, Sendable {
        public enum Ref: Hashable, Sendable {
            case pull(PullRef)
            case issue(IssueRef)
            /// Only its name (`org/repo#12`): what a goal item links to, with no kind known.
            case place(String)
        }

        public var ref: Ref
        public var facts: BrowseItem?
        /// What `gh` said of the author's permission when it came with the facts (`PullAuthorship.canWrite`); nil: ask
        /// the `WriteAccessBook`.
        public var memberCanWrite: Bool?

        /// `org/repo#12`, as an item names itself.
        public var place: String {
            switch ref {
            case let .pull(ref): "\(ref.repo.slug)#\(ref.number)"
            case let .issue(ref): "\(ref.repo.slug)#\(ref.number)"
            case let .place(text): text
            }
        }

        /// The key outcomes use: lowercased, so `Acme/Docs#4` and `acme/docs#4` are one.
        public var id: String { place.lowercased() }

        public init(_ ref: Ref, facts: BrowseItem? = nil, memberCanWrite: Bool? = nil) {
            self.ref = ref
            self.facts = facts
            self.memberCanWrite = memberCanWrite
        }

        /// A Browse item: everything is known.
        public static func item(_ item: BrowseItem) -> Subject {
            Subject(item.kind == .pull ? .pull(PullRef(repo: item.repo, number: item.number)) : .issue(
                IssueRef(repo: item.repo, number: item.number)
            ), facts: item)
        }

        /// A pull request with what `GitHub.pullAuthorship` said (nil: not asked yet).
        public static func pull(_ ref: PullRef, authorship: PullAuthorship?) -> Subject {
            guard let authorship else { return Subject(.pull(ref)) }
            // A member's permission, when it was asked: settles it as `BrowseOrigin` reads it.
            return Subject(.pull(ref), facts: authorship.browseItem(ref), memberCanWrite: authorship.canWrite)
        }

        /// An issue with its author as `GitHub.issueInfo` said (nil: not asked yet, or it has no author).
        public static func issue(_ ref: IssueRef, author: String?) -> Subject {
            guard let author else { return Subject(.issue(ref)) }
            let item = BrowseItem(
                repo: ref.repo, number: ref.number, kind: .issue, title: ExternalText(
                    "",
                    source: .issueTitle,
                    author: .unknown
                ),
                author: author, authorIsBot: author.hasSuffix("[bot]")
            )
            return Subject(.issue(ref), facts: item)
        }

        /// A place with nothing known about it.
        public static func place(_ text: String) -> Subject { Subject(.place(text)) }

        /// `org/repo#12` as a repo and a number; nil for anything else.
        public static func parsePlace(_ text: String) -> (Repo, Int)? {
            let parts = text.split(separator: "#", omittingEmptySubsequences: false)
            guard parts.count == 2, let number = Int(parts[1]) else { return nil }
            let slug = parts[0].split(separator: "/", omittingEmptySubsequences: false)
            guard slug.count == 2, !slug[0].isEmpty, !slug[1].isEmpty else { return nil }
            return (Repo(org: String(slug[0]), name: String(slug[1])), number)
        }

        /// What a goal item links to (`org/repo#12`, a pull request or an issue), ready to be read; a link that is
        /// neither stays a bare place, which is unknown.
        public static func link(_ kind: GoalItem.Link.Kind, _ target: String) -> Subject {
            let parts = target.split(separator: "#")
            let slug = parts.first?.split(separator: "/")
            guard parts.count == 2, let number = Int(parts[1]), let slug, slug.count == 2 else { return .place(target) }
            let repo = Repo(org: String(slug[0]), name: String(slug[1]))
            switch kind {
            case .pr: return Subject(.pull(PullRef(repo: repo, number: number)))
            case .issue: return Subject(.issue(IssueRef(repo: repo, number: number)))
            default: return .place(target)
            }
        }

        /// A link in a Start work prompt.
        public static func link(_ link: PromptLink) -> Subject {
            switch link.ref {
            case let .pull(ref): Subject(.pull(ref))
            case let .issue(ref): Subject(.issue(ref))
            }
        }
    }

    /// What the gate says about a set of subjects.
    public struct Outcome: Equatable, Sendable {
        public enum Kind: Equatable, Sendable { case trusted, external, unknown }

        public var kind: Kind
        /// The external ones, by `Subject.id`.
        public var externals: [String: BrowseOrigin.External]
        /// The places heed could not read an author for, in the order asked.
        public var unresolved: [String]
        /// Who a recorded origin names (`decide(recorded:entry:)`), as it was recorded.
        public var recorded: ExternalWork?

        public init(
            kind: Kind, externals: [String: BrowseOrigin.External], unresolved: [String], recorded: ExternalWork? = nil
        ) {
            self.kind = kind
            self.externals = externals
            self.unresolved = unresolved
            self.recorded = recorded
        }

        public static let trusted = Outcome(kind: .trusted, externals: [:], unresolved: [])

        /// Anything that executes holds back unless every subject is trusted.
        public var holdsBack: Bool { kind != .trusted }

        /// What a plan or a session carries: who, as `@mara`; unknown authors read `someone`. Nil when trusted.
        public var work: ExternalWork? {
            guard holdsBack else { return nil }
            if let recorded { return recorded }
            var infos = externals.keys.sorted().compactMap { externals[$0] }
            for place in unresolved {
                infos.append(Self.unknownInfo(place))
            }
            return ExternalWork(infos)
        }

        /// The one line a form, a card or a prompt gives: who, and what heed does about it.
        public func notice(_ entry: Entry) -> String? {
            guard let work else { return nil }
            switch kind {
            case .trusted: return nil
            case .external:
                return ExternalGate.notice(work, entry)
            case .unknown:
                return "heed could not tell who wrote \(unresolved.joined(separator: ", ")): installs and setup will be "
                    + "skipped."
            }
        }

        static func unknownInfo(_ place: String) -> BrowseOrigin.External {
            .init(
                login: nil, association: "association not known", fork: false,
                why: "heed could not read who wrote \(place)"
            )
        }
    }

    /// The pure decision: every subject through `BrowseOrigin` as an acting use reads it (a member counts external
    /// until
    /// `gh` says they can write). A subject with no facts is unknown. `entry` does not change the answer: that every
    /// entry point holds back alike is the point.
    public static func decide(_ subjects: [Subject], entry _: Entry, context: Context) -> Outcome {
        var externals: [String: BrowseOrigin.External] = [:]
        var unresolved: [String] = []
        for subject in subjects {
            guard let item = subject.facts else {
                if !unresolved.contains(subject.place) { unresolved.append(subject.place) }
                continue
            }
            var context = context
            if let known = subject.memberCanWrite {
                let base = context.memberCanWrite
                context.memberCanWrite = { base($0, $1) ?? known }
            }
            if let info = origin(item, context: context, use: .acting).external { externals[subject.id] = info }
        }
        let kind: Outcome.Kind = !externals.isEmpty ? .external : !unresolved.isEmpty ? .unknown : .trusted
        return Outcome(kind: kind, externals: externals, unresolved: unresolved)
    }

    /// What was recorded of a session when it started (`SessionOrigin`), as the same answer: no record is trusted (a
    /// session that has none behaves as before).
    public static func decide(recorded origin: SessionOrigin?, entry _: Entry) -> Outcome {
        guard let origin else { return .trusted }
        switch origin {
        case let .external(logins):
            return Outcome(kind: .external, externals: [:], unresolved: [], recorded: ExternalWork(logins: logins))
        }
    }

    /// A Browse run's verdict, from the one rule: trusted exactly when `BrowseOrigin` (as an acting use reads it) says
    /// so, in the words its run header and feed use. What only a run needs rides along: whether the pull request's
    /// branch is this repo's own (`canPush`) and the head the worktree is made from.
    public static func browseVerdict(
        for item: BrowseItem, viewer: String?, trustedAuthors: [String], memberCanWrite: Bool?, canPush: Bool = true,
        headSHA: String? = nil
    ) -> BrowseTrust.Verdict {
        let context = Context(viewer: viewer, trustedAuthors: { _ in trustedAuthors }, memberCanWrite: { _, _ in
            memberCanWrite
        })
        switch origin(item, context: context, use: .acting) {
        case .trusted:
            let mine = item.author
                .map { login in viewer.map { login.caseInsensitiveCompare($0) == .orderedSame } ?? false
                } ?? false
            return BrowseTrust.Verdict(
                trusted: true,
                text: mine ? "opened by you" : "opened by @\(item.author ?? "someone"), whom heed trusts",
                canPush: canPush, headSHA: headSHA
            )
        case let .external(info):
            return BrowseTrust.Verdict(trusted: false, text: info.why, canPush: canPush, headSHA: headSHA)
        }
    }

    /// The origin of one item, for a row (`use: .listing`) or for what acts (`.acting`): the one call every caller
    /// makes, so `BrowseOrigin` is never called with a different trusted list or permission lookup somewhere else.
    public static func origin(
        _ item: BrowseItem, context: Context, use: BrowseOrigin.Use
    ) -> BrowseOrigin {
        BrowseOrigin.of(
            item, viewer: context.viewer, trustedAuthors: context.trustedAuthors(item.repo),
            memberCanWrite: item.author.flatMap { context.memberCanWrite(item.repo, $0) }, use: use
        )
    }

    /// Whether `gh` has to be asked about this author before the answer is final: someone who is not you and not a bot,
    /// on an issue (whose author's permission settles it) or a pull request opened by an organisation member, whose
    /// permission is not known yet.
    public static func needsPermission(_ item: BrowseItem, context: Context) -> Bool {
        guard let login = item.author, !item.authorIsBot,
              login.caseInsensitiveCompare(context.viewer ?? "") != .orderedSame,
              context.memberCanWrite(item.repo, login) == nil
        else { return false }
        return item.kind == .issue || BrowseOrigin.trust(item) == .member
    }

    /// The subjects with what is not known yet asked of GitHub, within `seconds` in all (a subject not read in time is
    /// unknown, and holds back). Permission goes through `WriteAccessBook`, so each author is asked once per ten
    /// minutes; a pull request's facts through `PullTrustBook`, an issue's author from GitHub.
    public static func resolve(
        _ subjects: [Subject], context: Context, seconds: Double = 8, source: Source = .github
    ) async -> [Subject] {
        // The first of the answer and the clock: a `gh` call that does not honour cancellation still finishes in the
        // background (and fills the books), but the start does not wait for it.
        await withCheckedContinuation { (continuation: CheckedContinuation<[Subject], Never>) in
            let once = Once(continuation)
            Task { await once.resume(with: resolveAll(subjects, context: context, source: source)) }
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                once.resume(with: subjects)
            }
        }
    }

    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<[Subject], Never>?

        init(_ continuation: CheckedContinuation<[Subject], Never>) { self.continuation = continuation }

        func resume(with value: [Subject]) {
            lock.lock()
            let pending = continuation
            continuation = nil
            lock.unlock()
            pending?.resume(returning: value)
        }
    }

    /// Where unknown facts come from; tests give their own.
    public struct Source: Sendable {
        public var pullAuthorship: @Sendable (PullRef) async throws -> PullAuthorship
        public var issueAuthor: @Sendable (IssueRef) async throws -> String?
        public var canWrite: @Sendable (Repo, String) async throws -> Bool

        public init(
            pullAuthorship: @escaping @Sendable (PullRef) async throws -> PullAuthorship,
            issueAuthor: @escaping @Sendable (IssueRef) async throws -> String?,
            canWrite: @escaping @Sendable (Repo, String) async throws -> Bool
        ) {
            self.pullAuthorship = pullAuthorship
            self.issueAuthor = issueAuthor
            self.canWrite = canWrite
        }

        public static let github = Source(
            pullAuthorship: { ref in
                if let known = PullTrustBook.shared.authorship(ref) { return known }
                let fetched = try await GitHub.pullAuthorship(ref, caller: "gate.pull")
                PullTrustBook.shared.record(fetched, for: ref)
                return fetched
            },
            issueAuthor: { ref in
                try await GitHub.issueInfo([ref], caller: "gate.issue")[ref]?.author
            },
            canWrite: { repo, login in try await GitHub.canWrite(repo, login: login, caller: "gate.permission") }
        )
    }

    private static func resolveAll(_ subjects: [Subject], context: Context, source: Source) async -> [Subject] {
        var result = subjects
        for index in result.indices {
            if Task.isCancelled { break }
            var subject = result[index]
            if subject.facts == nil {
                switch subject.ref {
                case let .pull(ref):
                    if let authorship = try? await source.pullAuthorship(ref) {
                        subject = .pull(ref, authorship: authorship)
                    }
                case let .issue(ref):
                    if let author = try? await source.issueAuthor(ref) { subject = .issue(ref, author: author) }
                case let .place(text):
                    // `org/repo#12` with no word on its kind: a pull request, else an issue. Anything else stays
                    // unknown.
                    if let (repo, number) = Subject.parsePlace(text) {
                        let ref = PullRef(repo: repo, number: number)
                        if let authorship = try? await source.pullAuthorship(ref) {
                            subject = .pull(ref, authorship: authorship)
                        } else if let author = try? await source.issueAuthor(IssueRef(repo: repo, number: number)) {
                            subject = .issue(IssueRef(repo: repo, number: number), author: author)
                        }
                    }
                }
            }
            if let item = subject.facts, needsPermission(item, context: context), let login = item.author {
                _ = await WriteAccessBook.shared.resolve(item.repo, login, fetch: source.canWrite)
            }
            result[index] = subject
        }
        return result
    }
}

/// Where a session started, kept with it (`Session.origin`): what a reopen, a recreated worktree and a resume read
/// to hold back the same setup its first start held back. Nil on a session that was started from nothing external,
/// and on those recorded before heed kept it.
public enum SessionOrigin: Hashable, Sendable, Codable {
    /// Started from, or linked to, work by these logins (`@mara`; `someone` when heed could not read the author).
    case external([String])

    public var logins: [String] {
        switch self {
        case let .external(logins): logins
        }
    }

    public var work: ExternalWork { ExternalWork(logins: logins) }

    /// What a plan's `external` becomes when the session is made.
    public init?(_ work: ExternalWork?) {
        guard let work else { return nil }
        self = .external(work.logins)
    }

    private enum CodingKeys: String, CodingKey { case kind, logins }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Any kind this build does not know is read as external: the safe side.
        self = try .external(container.decodeIfPresent([String].self, forKey: .logins) ?? [])
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode("external", forKey: .kind)
        try container.encode(logins, forKey: .logins)
    }
}
