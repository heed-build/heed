import Foundation
import HeedCore
import Observation

/// History's ledger (`history.ledger`): every entry heed wrote, from `heed.sqlite`, newest first, narrowed by `/`, and
/// the cursor. Fixtures (and shots) read `Fixtures.ledger`, with no IO.
@MainActor
@Observable
final class LedgerBrowser {
    private(set) var entries: [String: LedgerEntry] = [:]
    /// `entries` that `/` leaves, newest first.
    private(set) var rows: [LedgerEntry] = []
    private(set) var cursor = 0
    /// Sessions whose entry is being written now.
    private(set) var writing: Set<String> = []
    @ObservationIgnored private var search = ""
    @ObservationIgnored private(set) var log: EventLog?

    /// The versions of the entries looked at, by session id, oldest first (read off the main actor when the cursor
    /// arrives on an entry). Fixtures have theirs.
    private(set) var versions: [String: [LedgerVersion]] = [:]
    /// Which version of an entry is shown, by session id; none: the latest.
    private(set) var shown: [String: Int] = [:]
    /// How many versions each session has, for the list.
    private(set) var counts: [String: Int] = [:]
    /// The versions written in the last 30 days: what Autopilot's Done and Summaries read.
    private(set) var recent: [LedgerVersion] = []
    @ObservationIgnored private var loading: Set<String> = []
    /// Told when the entries change, so History and the Mindmap can narrow by `component:`.
    @ObservationIgnored var onChange: (() -> Void)?
    /// Told with the recent versions each time they are read, so the recall index can take the new ones.
    @ObservationIgnored var onVersions: (([LedgerVersion]) -> Void)?

    /// What each entry's work affects, by session id.
    var components: [String: [String]] {
        entries.compactMapValues { $0.affects?.isEmpty == false ? $0.affects : nil }
    }

    init(fixture: Bool) {
        if fixture {
            replace(Fixtures.ledger)
            versions = Fixtures.ledgerVersions
            counts = versions.mapValues(\.count)
            recent = versions.values.flatMap(\.self)
        }
    }

    var selected: LedgerEntry? { rows.indices.contains(cursor) ? rows[cursor] : nil }

    /// Reads what the event log keeps.
    func attach(log: EventLog?) {
        self.log = log
        guard let log else { return }
        Task { [weak self] in
            guard let entries = try? await log.ledger() else { return }
            self?.replace(entries)
            await self?.reloadVersions()
        }
    }

    /// The counts, the week's versions and the shown entry's, read off the main actor.
    private func reloadVersions() async {
        guard let log else { return }
        if let counts = try? await log.ledgerVersionCounts() { self.counts = counts }
        if let recent = try? await log.ledgerVersions(since: Clock.now.addingTimeInterval(-30 * 86400)) {
            self.recent = recent
            onVersions?(recent)
        }
        if let id = selected?.id { await loadVersions(id, force: true) }
    }

    private func loadVersions(_ id: String, force: Bool = false) async {
        guard let log, force || (versions[id] == nil && !loading.contains(id)) else { return }
        loading.insert(id)
        defer { loading.remove(id) }
        if let found = try? await log.ledgerVersions(of: id) {
            versions[id] = found
            counts[id] = found.count
            if let index = shown[id], index >= found.count { shown[id] = nil }
        }
    }

    /// Which version the inspector's Summary shows, by session id; none: the latest.
    private(set) var inspectorShown: [String: Int] = [:]

    /// The inspector's Summary is looking at `id`: its versions are read (once).
    func ensureVersions(_ id: String) async {
        await loadVersions(id)
    }

    /// The versions of `id`, oldest first, as far as they are read.
    func versionList(of id: String) -> [LedgerVersion] { versions[id] ?? [] }

    /// `‹` and `›` in the inspector's Summary: one version older (-1) or newer (1), stopping at the ends.
    func stepInspector(_ id: String, by delta: Int) {
        let list = versionList(of: id)
        guard list.count > 1 else { return }
        let current = min(inspectorShown[id] ?? list.count - 1, list.count - 1)
        let next = min(max(current + delta, 0), list.count - 1)
        inspectorShown[id] = next == list.count - 1 ? nil : next
    }

    /// The entry under the cursor has its versions read.
    private func noteSelection() {
        guard let id = selected?.id, versions[id] == nil, log != nil else { return }
        Task { [weak self] in await self?.loadVersions(id) }
    }

    /// The versions of the entry under the cursor, oldest first.
    var selectedVersions: [LedgerVersion] { selected.flatMap { versions[$0.id] } ?? [] }

    /// Which of them is shown: the one stepped to, else the latest.
    var shownIndex: Int? {
        let list = selectedVersions
        guard let id = selected?.id, !list.isEmpty else { return nil }
        return min(shown[id] ?? list.count - 1, list.count - 1)
    }

    var shownVersion: LedgerVersion? { shownIndex.map { selectedVersions[$0] } }

    /// `<` and `>`: step to an older or newer version of the entry; stops at the ends.
    func stepVersion(by delta: Int) {
        guard let id = selected?.id, let index = shownIndex else { return }
        let next = min(max(index + delta, 0), selectedVersions.count - 1)
        shown[id] = next == selectedVersions.count - 1 ? nil : next
    }

    func showVersion(_ index: Int) {
        guard let id = selected?.id, selectedVersions.indices.contains(index) else { return }
        shown[id] = index == selectedVersions.count - 1 ? nil : index
    }

    private func replace(_ list: [LedgerEntry]) {
        entries = Dictionary(list.map { ($0.id, $0) }) { first, _ in first }
        refilter()
        onChange?()
    }

    /// A written (or rewritten) entry: kept here and in the log.
    func upsert(_ entry: LedgerEntry, persist: Bool = true) {
        entries[entry.id] = entry
        refilter()
        onChange?()
        if persist, let log {
            Task { [weak self] in
                await log.write([.ledger(entry)])
                await self?.reloadVersions()
            }
        }
    }

    func setWriting(_ id: String, _ on: Bool) {
        if on { writing.insert(id) } else { writing.remove(id) }
    }

    func setCursor(_ index: Int) {
        guard !rows.isEmpty else { return }
        cursor = min(max(index, 0), rows.count - 1)
        noteSelection()
    }

    /// Every entry's facets, before `/` narrows them: what the Filter menu counts.
    var facetRows: [FacetRow] { entries.values.map { $0.facetRow(versions: counts[$0.id] ?? 1) } }

    func setSearch(_ text: String) {
        guard text != search else { return }
        search = text
        cursor = 0
        refilter()
    }

    /// Only what changed is written; the cursor stays on its entry.
    private func refilter() {
        let current = selected?.id
        let query = FilterScope.ledger.query(search)
        let fresh = entries.values.filter { entry in
            query.matches(
                fields: [entry.title, entry.place, entry.branch, entry.outcome, entry.agent, entry.summary ?? ""]
                    + [entry.what, entry.why, entry.how].compactMap(\.self) + (entry.affects ?? [])
                    + entry.decisions + entry.followUps + entry.repos,
                row: entry.facetRow(versions: counts[entry.id] ?? 1)
            )
        }
        .sorted { $0.updatedAt != $1.updatedAt ? $0.updatedAt > $1.updatedAt : $0.id < $1.id }
        if fresh != rows { rows = fresh }
        if let current, let index = rows.firstIndex(where: { $0.id == current }) {
            cursor = index
        } else {
            cursor = min(cursor, max(rows.count - 1, 0))
        }
        noteSelection()
    }
}
