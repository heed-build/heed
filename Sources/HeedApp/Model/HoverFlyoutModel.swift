import Foundation
import HeedCore
import Observation

/// The pointer's side of a collapsed rail's flyouts: `HoverFlyout` (the rules, with an injected clock) plus the one
/// timer that is waiting for its next deadline. Ids are strings: a strip kind's raw value, a session's id.
@MainActor
@Observable
final class HoverFlyoutModel {
    private(set) var machine = HoverFlyout<String>()
    /// Told when the open flyout changed because the pointer or a timer moved it (not when the caller set it).
    @ObservationIgnored var onChange: ((String?) -> Void)?
    @ObservationIgnored private var timer: Task<Void, Never>?

    var open: String? { machine.open }
    var pinned: Bool { machine.pinned }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    func enterGlyph(_ id: String) { apply { $0.enterGlyph(id, at: Self.now) } }
    func leaveGlyph(_ id: String) { apply { $0.leaveGlyph(id, at: Self.now) } }
    func enterFlyout() { apply { $0.enterFlyout(at: Self.now) } }
    func leaveFlyout() { apply { $0.leaveFlyout(at: Self.now) } }
    func click(_ id: String) { apply { $0.click(id) } }
    func dismiss() { apply { $0.dismiss() } }

    /// Opened or closed from elsewhere (the keyboard): the owner already knows, so `onChange` stays quiet.
    func adopt(_ id: String?) {
        machine.adopt(id)
        schedule()
    }

    private func apply(_ change: (inout HoverFlyout<String>) -> Void) {
        let before = machine.open
        change(&machine)
        schedule()
        if machine.open != before { onChange?(machine.open) }
    }

    private func schedule() {
        timer?.cancel()
        timer = nil
        guard let due = machine.deadline else { return }
        let wait = max(due - Self.now, 0)
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self else { return }
            let before = machine.open
            machine.tick(at: Self.now)
            schedule()
            if machine.open != before { onChange?(machine.open) }
        }
    }
}
