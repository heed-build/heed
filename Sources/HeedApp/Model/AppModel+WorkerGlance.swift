import Foundation
import HeedCore

/// The worker popover: a part at work as heed knows it, from a Working-on row in the right rail and from a part's block
/// on the Board. What it shows is what heed already records (the worker's tool calls and file changes, the stuck
/// signal, the PR); nothing new is watched for it.
extension AppModel {
    /// The glance of the part `id` of the running goal, nil when the goal has no such part.
    func workerGlance(_ running: RunningGoal, part id: String) -> WorkerGlance? {
        guard let part = running.rail.plan.parts.first(where: { $0.id == id }) else { return nil }
        let swarm = running.board.swarm
        let worker = swarm.liveWorkers.last { $0.task == id } ?? swarm.lastWorker(on: id)
        let pull = running.rail.pulls.first { $0.part == part.number }
        return WorkerGlance(
            part: part, activity: workerActivity[id] ?? [], worker: worker, live: liveWorker(on: id) != nil,
            stuck: stuckSignal(id, board: running.board)?.text, pull: pull, now: Clock.now
        )
    }

    /// `worker.open <part>`: the popover on a part at work opens beside the rail (again, or another part: it closes or
    /// moves).
    func openWorkerGlance(_ id: String?) {
        guard view == .goals, let id else { return }
        goals.workerOpen = goals.workerOpen == id ? nil : id
    }
}
