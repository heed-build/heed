import Foundation
import HeedCore
import Observation

/// What the right rail's cards hide: the cards you dismissed, per session, until the card changes. The value and its
/// rules are HeedCore's (`RailCardDismissals`); this holds it for the views and keeps the file, reading it and writing
/// it off the main actor. A fixture has no file.
@MainActor @Observable
final class RailDismissalsModel {
    private(set) var dismissals = RailCardDismissals()
    @ObservationIgnored private let url: URL?

    init(url: URL?) {
        self.url = url
        guard let url else { return }
        Task { [weak self] in
            let loaded = await Task.detached { RailCardDismissals.load(from: url) }.value
            guard let self else { return }
            // What was dismissed while the file was being read wins over it.
            var merged = loaded
            for (key, at) in dismissals.entries {
                merged.restore(key, at)
            }
            dismissals = merged
        }
    }

    func isDismissed(_ kind: RailCardDismissals.Kind, session: String, fingerprint: String) -> Bool {
        dismissals.isDismissed(kind, session: session, fingerprint: fingerprint)
    }

    func dismiss(_ kind: RailCardDismissals.Kind, session: String, fingerprint: String) {
        dismissals.dismiss(kind, session: session, fingerprint: fingerprint, now: Clock.now)
        save()
    }

    func forget(session: String) {
        dismissals.forget(session: session)
        save()
    }

    private func save() {
        guard let url else { return }
        let snapshot = dismissals
        Task.detached { try? snapshot.save(to: url) }
    }
}
