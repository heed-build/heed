import Foundation

/// Recall in the fake world: an org with eight components, their decisions (one replaced), seven loose ends that were
/// never tackled, and a second org whose only public fact is one decision. Every name and sentence is invented.
public enum RecallFixtures {
    public static let org = "acme"
    public static let other = "globex"

    /// An in-memory library with both orgs seeded, relative to `now`.
    public static func library(now: Date = Clock.now) async throws -> RecallLibrary {
        let library = RecallLibrary(directory: nil)
        try await seed(into: library, now: now)
        return library
    }

    /// Seeds both orgs into `library` (an in-memory one).
    public static func seed(into library: RecallLibrary, now: Date = Clock.now) async throws {
        let acme = try await library.index(for: org)
        let globex = try await library.index(for: other)
        try await acme.record(.private, of: "acme/docs-toolkit")
        try await globex.record(.public, of: "globex/docs-website")
        try await seedAcme(acme, now: now)
        try await seedGlobex(globex, now: now)
    }

    private static func ago(_ days: Double, from now: Date) -> Date { now.addingTimeInterval(-days * 86400) }

    private static let repo = "acme/docs-toolkit"

    /// One session of a component: it counts as evidence for it, and may carry decisions and follow-ups.
    private static func session(
        _ id: String, _ title: String, component: String, days: Double, now: Date, drafts: [DecisionDraft] = [],
        say: [String] = [], merged: Bool = false, followUps: [String] = [], laterNotes: [String] = []
    ) -> SummaryMemory {
        let entry = LedgerEntry(
            id: id, title: title, repos: [repo], startedAt: ago(days, from: now), outcome: merged ? "merged" : "active",
            what: title, affects: [component], followUps: followUps
        )
        return SummaryMemory(
            entry: entry, at: ago(days, from: now), drafts: drafts,
            evidence: RecallEvidence(say.map { RecallEvidence.Piece($0, .you) }), mergedPull: merged,
            laterNotes: laterNotes
        )
    }

    private static func draft(
        _ text: String, why: String, rejected: String? = nil, quote: String, components: [String],
        supersedes: String? = nil
    ) -> DecisionDraft {
        DecisionDraft(
            text: text, why: why, rejected: rejected, quote: quote, supersedes: supersedes, components: components
        )
    }

    private static func seedAcme(_ index: RecallIndex, now: Date) async throws {
        let jitter = draft(
            "Use a jittered ceiling", why: "A random ceiling spreads the retries out.",
            rejected: "A fixed ceiling", quote: "try a jittered ceiling on the wait", components: ["retry policy"]
        )
        let jitterID = CardExtraction.id(text: jitter.text, scope: repo)
        let byTitle = draft(
            "Sort generated tables by title", why: "Readers look a name up.", quote: "sort the tables by title",
            components: ["TOC ordering"]
        )
        var memories: [SummaryMemory] = [
            session(
                "toc-by-title", "Sort the tables", component: "TOC ordering", days: 44, now: now, drafts: [byTitle],
                say: ["sort the tables by title"]
            ),
            session(
                "toc-by-weight", "Sort by weight", component: "TOC ordering", days: 3, now: now,
                drafts: [draft(
                    "Sort generated tables by weight, then title", why: "Authors already set weights in front matter.",
                    rejected: "Title order alone", quote: "weight first, then title", components: ["TOC ordering"],
                    supersedes: CardExtraction.id(text: byTitle.text, scope: repo)
                )],
                say: ["weight first, then title"], merged: true
            ),
            session(
                "pin-actions", "Pin actions", component: "release workflow", days: 5, now: now,
                drafts: [draft(
                    "Pin every action to a commit", why: "A moved tag changed a release under us.",
                    quote: "pin the actions to a commit", components: ["release workflow"]
                )],
                say: ["pin the actions to a commit"]
            ),
            session(
                "spike-retry-jitter", "Spike: retry jitter", component: "retry policy", days: 41, now: now,
                drafts: [jitter], say: ["let's try a jittered ceiling on the wait"]
            ),
            session(
                "retry-github-failures", "Retry transient GitHub API failures", component: "retry policy", days: 36,
                now: now,
                drafts: [
                    draft(
                        "Cap the total retry wait at 5 minutes",
                        why: "The backoff doubled forever, so a preview could wait hours when GitHub was slow. "
                            + "A total cap fails loudly instead.",
                        rejected: "A jittered ceiling: failures became hard to reproduce.",
                        quote: "add a test that the cap holds", components: ["retry policy", "GitHub client"],
                        supersedes: jitterID
                    ),
                    draft(
                        "Log every retry at debug level", why: "A silent retry made the October incident invisible.",
                        quote: "log every retry so we can see them", components: ["retry policy"]
                    ),
                ],
                say: ["add a test that the cap holds", "log every retry so we can see them"], merged: true
            ),
            session(
                "retry-statuses", "Retry only some statuses", component: "retry policy", days: 30, now: now,
                drafts: [draft(
                    "Retry only 5xx and secondary rate limits", why: "4xx are our bug, not GitHub being slow; "
                        + "retrying hides them.", quote: "only retry the 5xx and the secondary limit",
                    components: ["retry policy"]
                )],
                say: ["only retry the 5xx and the secondary limit"]
            ),
            session(
                "redirect-map", "Build the redirect map", component: "redirect resolver", days: 95, now: now,
                drafts: [draft(
                    "Generate the redirect map at build time", why: "Moved pages broke deep links when the map was "
                        + "read at runtime.", rejected: "Reading the map at runtime",
                    quote: "generate the map at build time", components: ["redirect resolver"]
                )],
                say: ["generate the map at build time"], merged: true
            ),
        ]
        // Sessions that only touched a component: the evidence that makes it show.
        for (component, count) in [
            ("preview bundler", 7), ("retry policy", 3), ("redirect resolver", 5), ("GitHub client", 4),
            ("release workflow", 4), ("TOC ordering", 3), ("snippet includes", 3), ("anchor map", 3),
        ] {
            for number in 1 ... count {
                memories.append(session(
                    "\(CardExtraction.key(component))-\(number)", "Work on the \(component)", component: component,
                    days: 120 - Double(number) * 6, now: now
                ))
            }
        }
        // A component nobody has touched for months: its decision is worth revisiting.
        for number in 1 ... 3 {
            memories.append(session(
                "links-\(number)", "Check links", component: "link checker", days: 150 - Double(number) * 10, now: now,
                drafts: number == 3 ? [draft(
                    "Check external links only on release builds", why: "Checking on every build made previews flaky.",
                    quote: "only check external links on release", components: ["link checker"]
                )] : [],
                say: number == 3 ? ["only check external links on release"] : []
            ))
        }
        memories += [
            session(
                "preview-ranges", "Count facts once per range", component: "preview bundler", days: 12, now: now,
                drafts: [draft(
                    "Report facts once per range", why: "Counting per PR double-counted shared work.",
                    quote: "one count per range, not per PR", components: ["preview bundler"]
                )],
                say: ["one count per range, not per PR"], merged: true
            ),
            session(
                "fix-anchors", "Fix broken anchors in redirects", component: "redirect resolver", days: 41, now: now,
                followUps: ["Handle moved pages that were renamed twice"]
            ),
            session(
                "toc-order", "Order the table of contents", component: "TOC ordering", days: 19, now: now,
                laterNotes: ["Sort by weight, then title, in generated tables"]
            ),
            session(
                "paging", "Page through GitHub results", component: "GitHub client", days: 12, now: now,
                followUps: ["Remove the old paging helper"]
            ),
            session(
                "includes", "Resolve snippet includes", component: "snippet includes", days: 9, now: now,
                followUps: ["Fail the build when an include is missing"]
            ),
            session(
                "slugs", "Look slugs up once", component: "anchor map", days: 6, now: now,
                followUps: ["Cache the slug lookup between runs"]
            ),
            session(
                "checkout", "Pin the checkout action", component: "release workflow", days: 3, now: now,
                followUps: ["Pin the checkout action"]
            ),
        ]
        for memory in memories {
            try await index.index([RecallDocument(
                id: "ledger:\(memory.entry.id)@1", kind: .ledgerVersion, session: memory.entry.id,
                repos: memory.entry.repos, title: memory.entry.title,
                body: ([memory.entry.what] + memory.entry.followUps + memory.entry.decisions).compactMap(\.self)
                    .joined(separator: "\n"),
                at: memory.at
            )])
            try await index.remember(memory)
        }
        // The sessions after the redirect map that mention it, so Never tackled can say how much has happened since.
        for number in 1 ... 6 {
            try await index.remember(session(
                "resolver-since-\(number)", "Redirect resolver work \(number)", component: "redirect resolver",
                days: 38 - Double(number) * 5, now: now
            ))
        }
        // The loose end of a review thread nobody answered.
        try await index.remember(SummaryMemory(
            entry: LedgerEntry(
                id: "retry-review", title: "Review of the retry work", repos: [repo], startedAt: ago(23, from: now),
                what: "Review", affects: ["retry policy"]
            ),
            at: ago(23, from: now),
            threads: [OpenThread(
                id: "t1", pull: "acme/docs-toolkit#2841",
                text: "Decide what to do when GitHub returns 202 with no body",
                at: ago(23, from: now)
            )]
        ))
    }

    private static func seedGlobex(_ index: RecallIndex, now: Date) async throws {
        let entry = LedgerEntry(
            id: "globex-backoff", title: "Back off with a total cap", repos: ["globex/docs-website"],
            startedAt: ago(60, from: now), what: "Backoff", affects: ["backoff"]
        )
        try await index.index([RecallDocument(
            id: "ledger:globex-backoff@1", kind: .ledgerVersion, session: entry.id, repos: entry.repos,
            title: entry.title, body: "Backoff with a total cap, same approach", at: ago(60, from: now)
        )])
        try await index.remember(SummaryMemory(
            entry: entry, at: ago(60, from: now),
            drafts: [DecisionDraft(
                text: "Backoff with a total cap", why: "A request must give up in bounded time.",
                quote: "cap the total backoff", components: ["backoff"]
            )],
            evidence: RecallEvidence([.init("cap the total backoff, always", .you)]), mergedPull: true
        ))
    }

    /// "How you work" for the fake world: what heed noticed in your sessions, as the notes core keeps it.
    public static func notes(now: Date = Clock.now) -> [Note] {
        func note(_ text: String, why: String, days: Double, origin: Note.Origin = .heed) -> Note {
            Note(
                id: "note-\(CardExtraction.key(text).prefix(12))", text: text, repos: [repo], origin: origin,
                addedAt: ago(days, from: now), sessions: origin == .heed ? ["a", "b", "c"] : [], why: why
            )
        }
        return [
            note("Run the docs build before opening a pull request.", why: "You asked for it in 4 sessions.", days: 6),
            note(
                "Keep commit subjects under 60 characters.",
                why: "Reviewers asked for it on 3 pull requests.",
                days: 12
            ),
            note("Do not add a dependency without asking first.", why: "You wrote it.", days: 20, origin: .you),
        ]
    }
}
