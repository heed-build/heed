import HeedCore
import SwiftUI

/// The plan's items on a running goal's Plan page: one line each, which opens in place to what the item is, what it
/// waits for, what it touches, how it is tested and what the planner doubted, as in the wizard. Under an open item,
/// where its parts stand and **Change**: the description is typed over, and the parts that have not started are split
/// again (`AppModel+PlanItems`). A started part is never touched, and the item says so when nothing of it is left to
/// change.
struct PlanItemsPanel: View {
    @Environment(AppModel.self) private var model
    let board: SwarmBoard

    var body: some View {
        let items = model.planItems(of: board.swarm.goal)
        if !items.isEmpty {
            let tasks = model.runTasks(board)
            let started = model.startedTasks(board)
            let states = model.swarmSchedule(board)?.states ?? [:]
            let done = Set(tasks.filter { states[$0.id]?.state == .done }.map(\.id))
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text("Plan items").font(Theme.ui(12.5, weight: .bold)).foregroundStyle(Theme.fg)
                    Text("\(items.count)").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                }
                .padding(.bottom, 6)
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    PlanItemLine(
                        item: item, number: index + 1, items: items,
                        parts: ItemResplit.line(of: item.id, in: tasks, started: started, done: done),
                        open: model.goals.wizard.expanded.contains(item.id),
                        editing: model.goals.wizard.itemEditing == item.id,
                        canChange: ItemResplit
                            .check(item: item.id, title: item.title, tasks: tasks, started: started) == nil
                    )
                    if index < items.count - 1 { Theme.hairline2.frame(height: 1) }
                }
            }
            .shotRegion(.planItems)
        }
    }
}

private struct PlanItemLine: View {
    @Environment(AppModel.self) private var model
    let item: PlanItem
    let number: Int
    let items: [PlanItem]
    let parts: String
    let open: Bool
    let editing: Bool
    let canChange: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(number)").font(Theme.ui(11.5)).foregroundStyle(Theme.fg4).frame(width: 16, alignment: .trailing)
                Text(item.title).font(Theme.ui(12.5, weight: .semibold)).foregroundStyle(Theme.fg)
                    .lineLimit(open ? nil : 1).fixedSize(horizontal: false, vertical: open)
                if item.isUnsure { Circle().fill(Theme.block).frame(width: 6, height: 6).help("the planner is unsure") }
                Spacer(minLength: 4)
                if let size = item.size { Text(size.rawValue).font(Theme.ui(10.5)).foregroundStyle(Theme.fg3) }
            }
            if open {
                VStack(alignment: .leading, spacing: 4) {
                    if editing { editor } else if !item.summary.isEmpty {
                        Text(item.summary).font(Theme.prose(12.5)).foregroundStyle(Theme.fg2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    let waits = item.after.compactMap { id in items.firstIndex { $0.id == id }.map { String($0 + 1) } }
                    detail("after", waits.isEmpty ? "none" : waits.joined(separator: ", "))
                    if !item.touches.isEmpty { detail("touches", item.touches.joined(separator: ", ")) }
                    if !item.tests.isEmpty { detail("tests", item.tests.joined(separator: ", ")) }
                    if let unsure = item.unsure { detail("unsure", unsure, tint: Theme.block) }
                    detail("parts", parts)
                    if canChange, !editing {
                        CommandChip(label: "Change", command: "item.edit", arguments: [item.id])
                            .padding(.top, 2)
                    }
                }
                .padding(.leading, 26)
            }
        }
        .padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .tap(radius: 8, hover: !open) { model.perform(CommandInvocation(name: "item.expand", arguments: [item.id])) }
        .axID("plan-item-\(number)")
    }

    private var editor: some View {
        let binding = Binding(
            get: { model.goals.wizard.typing?.text ?? "" },
            set: { model.goals.wizard.typing?.text = $0 }
        )
        return VStack(alignment: .leading, spacing: 4) {
            if ShotMode.active {
                Text(binding.wrappedValue).font(Theme.prose(12.5)).foregroundStyle(Theme.fg)
            } else {
                TextField("What it is", text: binding, axis: .vertical)
                    .textFieldStyle(.plain).font(Theme.prose(12.5)).lineLimit(1 ... 5)
                    .onSubmit { model.submitWizardTyping() }
            }
            Text("↩ splits it again, ⎋ leaves it").font(Theme.ui(10.5)).foregroundStyle(Theme.fg3)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .fieldSurface(radius: 8, ring: Theme.done)
    }

    private func detail(_ name: String, _ value: String, tint: Color = Theme.fg2) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(name).font(Theme.ui(11)).foregroundStyle(Theme.fg3).frame(width: 46, alignment: .leading)
            Text(value).font(Theme.ui(11)).foregroundStyle(tint).fixedSize(horizontal: false, vertical: true)
        }
    }
}
