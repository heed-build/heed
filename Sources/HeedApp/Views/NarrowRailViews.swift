import HeedCore
import SwiftUI

// The right rail below the width of its column (design round 2, `narrow-zen`; rules in `HeedCore/Chrome/NarrowRail`):
// the
// strip's flyouts, and the bottom drawer with its handle. The strip itself is `InspectorStrip`. Both show the
// Inspector's
// own card views (`Inspector(presentation:)`), never a copy of them.

/// The rail's form and the window's width as `MainWindow` measured them in layout, so the first frame is already right.
struct RailContext: Equatable {
    var form = RailForm.full
    var windowWidth: CGFloat = 1440
}

private struct RailContextKey: EnvironmentKey { static let defaultValue = RailContext() }

extension EnvironmentValues {
    var railContext: RailContext {
        get { self[RailContextKey.self] }
        set { self[RailContextKey.self] = newValue }
    }
}

// MARK: The strip's flyout

/// The open card's flyout, over the terminal at the strip's side: it never moves or resizes the terminal. ⎋, a click
/// away
/// or opening another glyph closes it. The layer is the terminal's overlay, so it covers what the flyout covers and not
/// the
/// strip.
struct RailFlyoutLayer: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            stripFlyout
            // The collapsed Sessions rail's hover flyout, on the other side of the terminal.
            if model.railShown { SessionRailFlyoutLayer() }
        }
    }

    @ViewBuilder private var stripFlyout: some View {
        if let kind = model.narrowRail.flyout, model.currentSession != nil {
            GeometryReader { area in
                let items = RailStrip.items(model.railFacts, parked: model.currentSession?.parked ?? false)
                    .filter(\.kind.opensFlyout)
                let index = items.firstIndex { $0.kind == kind } ?? 0
                // The strip is the next column over: its left edge is the gutter past this area's right edge, and the
                // glyph sits `headerHeight` down it, one `pitch` per glyph.
                let strip = CGRect(
                    x: area.size.width + CGFloat(Gutters.gap),
                    y: InspectorStrip.headerHeight + CGFloat(index) * InspectorStrip.pitch,
                    width: InspectorStrip.width, height: 28
                )
                let frame = FlyoutPlacement.frame(
                    anchor: strip, size: CGSize(width: RailFlyout.width, height: 0),
                    container: CGSize(width: strip.minX, height: area.size.height), side: .before
                )
                ZStack(alignment: .topLeading) {
                    // Only a flyout a click or the keyboard pinned has a backdrop: one the pointer opened leaves the
                    // terminal under it clickable.
                    if model.narrowRail.hover.pinned {
                        Color.clear.contentShape(Rectangle())
                            // hover-exempt: a backdrop that only dismisses, not a control
                            .onTapGesture { model.dismissFlyout() }
                    }
                    RailFlyout(
                        kind: kind, notchAlong: CGFloat(FlyoutPlacement.notch(
                            anchor: strip,
                            frame: frame,
                            side: .before
                        )),
                        maxHeight: CGFloat(FlyoutPlacement.room(below: frame.minY, container: area.size)) + 0
                    )
                    .offset(x: frame.minX, y: frame.minY)
                    .onHover { inside in
                        if inside {
                            model.narrowRail.hover.enterFlyout()
                        } else {
                            model.narrowRail.hover.leaveFlyout()
                        }
                    }
                    .transition(.opacity)
                }
                .frame(width: area.size.width, height: area.size.height, alignment: .topLeading)
            }
        }
    }
}

struct RailFlyout: View {
    static let width: CGFloat = 360
    let kind: RailStripItem.Kind
    let notchAlong: CGFloat
    let maxHeight: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // The PRs and the issues carry their own header (with Refresh and the popout); the rest are named here.
            if kind != .pulls, kind != .issues {
                Text(Self.title(kind)).font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
                    .padding(.horizontal, 2)
            }
            CappedScroll(cap: max(maxHeight - 60, 80)) {
                Inspector(presentation: .flyout(kind)).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .frame(width: Self.width, alignment: .leading)
        .popoverBox(radius: 16, notch: .trailing, along: max(notchAlong, 24))
        .shotRegion(.railPopover)
        .axID("rail-flyout-\(kind.rawValue)")
    }

    static func title(_ kind: RailStripItem.Kind) -> String {
        switch kind {
        case .summary: "Summary"
        case .pulls: "Pull requests"
        case .issues: "Issues"
        case .ports: "Ports"
        case .looseEnds: "Loose ends"
        case .diff, .opinion, .tackle, .park: ""
        }
    }
}

// MARK: The drawer

/// The content and the drawer over it: the drawer rests as a 30 pt handle above the status bar, opens to the next-up
/// card as a real split (the terminal gives way) and to a sheet over the terminal at full (it does not). While the grip
/// is dragged the drawer follows
/// the
/// pointer over the terminal and the terminal keeps its size; it is let go, and only then does it resize.
struct DrawerHost<Content: View>: View {
    @Environment(AppModel.self) private var model
    let drawerOn: Bool
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { geometry in
            let area = Double(geometry.size.height)
            let snap = model.narrowRail.snap
            ZStack(alignment: .bottom) {
                VStack(spacing: Theme.gap) {
                    content
                    if drawerOn {
                        Color.clear.frame(height: CGFloat(RailDrawer.reserve(snap, area: area)))
                    }
                }
                if drawerOn { NarrowDrawer(area: area) }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .onChange(of: geometry.size.height, initial: true) { _, height in model.narrowRail.area = Double(height) }
        }
    }
}

struct NarrowDrawer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.railContext) private var context
    let area: Double
    @State private var dragStart: Double?

    var body: some View {
        let snap = model.narrowRail.snap
        let rest = RailDrawer.height(snap, area: area)
        let drawn = model.narrowRail.dragHeight ?? rest
        VStack(spacing: 0) {
            handle(open: snap != .rest || drawn > RailDrawer.handleHeight + 1)
            if drawn > RailDrawer.handleHeight + 6 {
                NextUpSheet(sheet: snap == .full || drawn > RailDrawer.cardSnapHeight + 40, height: drawn)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: CGFloat(drawn), alignment: .top)
        .clipped()
        .railIsland()
        .shotRegion(.inspector)
        .axID("narrow-drawer")
    }

    private func handle(open: Bool) -> some View {
        let chips = RailHandle.chips(model.railFacts, width: Double(context.windowWidth))
        return HStack(spacing: 14) {
            Image(systemName: open ? "chevron.down" : "chevron.up").font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.fg3).frame(width: 14)
            if chips.isEmpty {
                Color.clear.frame(height: 1)
            } else {
                ForEach(Array(chips.enumerated()), id: \.element.id) { index, chip in
                    if index > 0 { Text("·").foregroundStyle(Theme.fg4) }
                    HandleChipView(chip: chip)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(height: CGFloat(RailDrawer.handleHeight))
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) {
            Capsule().fill(Theme.fg4).frame(width: 36, height: 4).padding(.top, 3).allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .tap(radius: 8) { model.perform(CommandInvocation(name: "rail.flyout")) }
        .gesture(
            DragGesture(minimumDistance: 6)
                .onChanged { value in
                    let start = dragStart ?? RailDrawer.height(model.narrowRail.snap, area: area)
                    dragStart = start
                    model.narrowRail.dragHeight = RailDrawer.dragged(
                        from: start, by: Double(value.translation.height), area: area
                    )
                }
                .onEnded { _ in
                    if let height = model.narrowRail.dragHeight { model.drawerReleased(at: height) }
                    dragStart = nil
                }
        )
        .help(open ? "Close the rail (\(model.keyText(for: "rail.flyout")))"
            : "Open the rail (\(model.keyText(for: "rail.flyout")))")
        .accessibilityElement(children: .contain)
        .accessibilityLabel(chips.isEmpty ? RailHandle.emptySentence : chips.map(\.sentence).joined(separator: ". "))
        .axID("narrow-drawer-handle")
    }
}

/// One chip: a glyph and a number, and the one short word when exactly one thing needs you. Its tooltip and its
/// accessibility label are the whole sentence.
private struct HandleChipView: View {
    let chip: HandleChip

    var body: some View {
        HStack(spacing: 4) {
            glyph
            if let count = chip.count {
                Text("\(count)").font(Theme.ui(12.5, weight: .medium).monospacedDigit())
            }
            if let word = chip.word { Text(word).font(Theme.ui(12.5)) }
        }
        .foregroundStyle(colour)
        .lineLimit(1).fixedSize()
        .help(chip.sentence)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chip.sentence)
        .axID("handle-chip-\(chip.id)")
    }

    private var colour: Color {
        switch chip.tone {
        case .ask: Theme.ask
        case .fail: Theme.err
        case .attention: Theme.block
        case .plain, .ok: Theme.fg3
        }
    }

    @ViewBuilder private var glyph: some View {
        if chip.kind == .asks, chip.tone == .ask {
            StateGlyph(state: .asking, size: 13)
        } else {
            Image(systemName: chip.glyph).font(.system(size: 12))
            if let mark = Self.mark(chip.state) {
                Image(systemName: mark).font(.system(size: 9, weight: .bold))
            }
        }
    }

    /// The check's state after the PR glyph: a cross, an exclamation, a clock, a tick.
    private static func mark(_ state: RailPRState?) -> String? {
        switch state {
        case .failing?: "xmark"
        case .changes?: "exclamationmark"
        case .running?: "clock"
        case .green?: "checkmark"
        case .quiet?, nil: nil
        }
    }
}

// MARK: What the collapsed Sessions rail's flyout borrows

/// The sessions that ask or are blocked, as rows: a click or ↩ on the session goes there (`ga` goes to the next).
struct DrawerNeedsYou: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let waiting = model.sessions.filter { $0.state.state == .asking || $0.state.state == .blocked }
            .sorted { ($0.state.state == .asking ? 0 : 1) < ($1.state.state == .asking ? 0 : 1) }
        if !waiting.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("Needs you").font(Theme.ui(13, weight: .semibold)).foregroundStyle(Theme.fg)
                    Text("\(waiting.count)").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                }
                .padding(.horizontal, 8)
                ForEach(waiting.prefix(3)) { session in row(session) }
                if waiting.count > 3 {
                    Text("+\(waiting.count - 3) more: the Sessions list has them all")
                        .font(Theme.ui(12.5)).foregroundStyle(Theme.fg3).padding(.horizontal, 8)
                }
            }
        }
    }

    private func row(_ session: Session) -> some View {
        let reason = SessionRowText.phrase(.init(
            state: session.state.state, activity: session.activity, reason: session.state.reason
        ))?.text ?? session.state.state.rawValue
        return HStack(spacing: 10) {
            StateGlyph(state: session.state.state, size: 13)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.title).font(Theme.ui(13, weight: .medium)).foregroundStyle(Theme.fg).lineLimit(1)
                Text(reason).font(Theme.ui(12))
                    .foregroundStyle(session.state.state == .asking ? Theme.ask : Theme.block)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            KeyCap(text: model.keyText(for: "session.attention"))
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .heedSelected(model.currentSession?.id == session.id, radius: RailGrid.wellRadius)
        .contentShape(Rectangle())
        .tap(radius: RailGrid.wellRadius, hover: true) { model.select(sessionID: session.id) }
        .help("Go to \(session.title)")
        .axID("drawer-asks-\(session.id)")
    }
}

// MARK: The next-up card

private extension RailTone {
    /// The colour a card and its glyph wear: purple asks, red fails, amber needs you, green is ready.
    var cardColor: Color {
        switch self {
        case .ask: Theme.ask
        case .fail: Theme.err
        case .attention: Theme.block
        case .ok: Theme.done
        case .plain: Theme.fg3
        }
    }
}

/// What lies under the handle: the card, 124 pt, for the session in view, and at full the queue beneath it as plain
/// rows. Nothing in it scrolls: what does not fit is counted (`+3 more`), and `‹ ›` steps through it.
struct NextUpSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.railContext) private var context
    let sheet: Bool
    let height: Double

    var body: some View {
        let queue = model.nextUpQueue
        let selected = NextUp.current(queue, selected: model.narrowRail.nextUpSelected)
        VStack(spacing: 0) {
            if let selected {
                NextUpCard(
                    item: selected, position: NextUp.position(queue, selected: selected.id),
                    width: Double(context.windowWidth)
                )
                .padding(.horizontal, CGFloat(RailGrid.inset))
                .padding(.bottom, CGFloat(RailGrid.inset))
            }
            if sheet, queue.count > 1 { NextUpQueueList(queue: queue, selected: selected?.id, room: room) }
        }
        .axID("next-up")
    }

    /// The height under the card: what the queue's rows have.
    private var room: Double { max(height - RailDrawer.cardSnapHeight, 0) }
}

/// The queue as one line each, as many as fit; the rest are a count. A click puts the item on the card.
private struct NextUpQueueList: View {
    @Environment(AppModel.self) private var model
    let queue: [NextUpItem]
    let selected: String?
    let room: Double
    private static let row = 30.0

    var body: some View {
        let rows = max(Int((room - 8) / Self.row), 1)
        let fits = queue.count <= rows
        let shown = fits ? queue : Array(queue.prefix(rows - 1))
        VStack(spacing: 0) {
            ForEach(shown) { item in
                HStack(spacing: 10) {
                    Image(systemName: item.kind.glyph).font(.system(size: 12))
                        .foregroundStyle(item.kind.tone.cardColor).frame(width: 18)
                    Text(item.title).font(Theme.ui(12.5)).foregroundStyle(Theme.fg).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(item.kind.kicker.capitalized).font(Theme.ui(11)).foregroundStyle(Theme.fg3).lineLimit(1)
                }
                .padding(.horizontal, CGFloat(RailGrid.contentPad))
                .frame(height: CGFloat(Self.row))
                .heedSelected(item.id == selected, radius: CGFloat(RailGrid.wellRadius))
                .contentShape(Rectangle())
                .tap(radius: CGFloat(RailGrid.wellRadius), hover: true) { model.narrowRail.nextUpSelected = item.id }
                .axID("next-up-row-\(item.id)")
            }
            if !fits {
                Text("+\(queue.count - shown.count) more: step with ‹ ›").font(Theme.ui(12)).foregroundStyle(Theme.fg3)
                    .frame(height: CGFloat(Self.row))
            }
        }
        .padding(.horizontal, CGFloat(RailGrid.inset))
        .frame(maxWidth: .infinity, alignment: .top)
    }
}

/// The card: 124 pt, a well tinted by what it is about with a hairline of the same hue, then the kicker, the title and
/// its detail, the stepper at the right and the buttons at the foot. Buttons are 28 pt and share one width.
struct NextUpCard: View {
    @Environment(AppModel.self) private var model
    let item: NextUpItem
    let position: String?
    let width: Double

    private static let buttonWidth: CGFloat = 132

    var body: some View {
        let tone = item.kind.tone.cardColor
        let shape = RoundedRectangle(cornerRadius: CGFloat(CalmRadius.inset), style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: item.kind.glyph).font(.system(size: 15, weight: .medium)).foregroundStyle(tone)
                    .frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.kind.kicker).font(Theme.ui(10.5, weight: .semibold)).tracking(0.8)
                        .foregroundStyle(Theme.fg3).lineLimit(1)
                    Text(item.title).font(Theme.ui(14, weight: .semibold)).foregroundStyle(Theme.fg).lineLimit(1)
                        .truncationMode(.tail)
                    Text(NextUp.detailLine(item, width: width)).font(Theme.ui(12.5)).foregroundStyle(tone)
                        .lineLimit(1).truncationMode(.tail)
                }
                Spacer(minLength: 4)
                if let position { stepper(position) }
            }
            Spacer(minLength: 6)
            buttons
        }
        .padding(CGFloat(RailGrid.contentPad))
        .frame(height: CGFloat(NextUp.cardHeight))
        .background(shape.fill(tone.opacity(0.07)))
        .overlay(shape.strokeBorder(tone.opacity(0.28), lineWidth: 1))
        .axID("next-up-card")
    }

    private func stepper(_ position: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            HStack(spacing: 0) {
                IconButton(
                    "chevron.left", "Previous item", command: "rail.drawer.prev", scope: "raildrawer", size: .inline,
                    ax: "next-up-prev"
                )
                IconButton(
                    "chevron.right", "Next item", command: "rail.drawer.next", scope: "raildrawer", size: .inline,
                    ax: "next-up-next"
                )
            }
            Text(position).font(Theme.ui(11).monospacedDigit()).foregroundStyle(Theme.fg3).lineLimit(1)
                .padding(.trailing, 4)
        }
        .fixedSize()
        .axID("next-up-stepper")
    }

    private var buttons: some View {
        let layout = NextUp.buttons(item, width: width)
        return HStack(spacing: 8) {
            actionButton(layout.primary, primary: true)
            ForEach(layout.secondary) { actionButton($0, primary: false) }
            Spacer(minLength: 0)
            if !layout.more.isEmpty { moreMenu(layout.more) }
        }
    }

    private func actionButton(_ action: NextUpAction, primary: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: CGFloat(CalmRadius.control), style: .continuous)
        let locked = action.locked != nil
        return Button {
            guard !locked else { return }
            run(action)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: action.glyph).font(.system(size: 12, weight: .medium))
                Text(action.label).font(Theme.ui(12.5, weight: primary ? .semibold : .regular)).lineLimit(1)
            }
            .foregroundStyle(primary ? Theme.fg : Theme.fg2)
            .frame(width: Self.buttonWidth, height: CGFloat(IconButtonSpec.frame(.regular)))
            .background { if primary { shape.fill(Theme.raised) } }
            .overlay(shape.strokeBorder(primary ? Theme.hairline2 : Theme.hairline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(IconButtonStyle(size: .regular, style: .bordered))
        .opacity(locked ? 0.5 : 1)
        .help(IconButtonSpec.tooltip(title: action.locked ?? action.label, key: model.keyText(for: action.command)))
        .accessibilityLabel(action.label)
        .axID("next-up-\(primary ? "primary" : "secondary")-\(action.command)")
    }

    private func moreMenu(_ actions: [NextUpAction]) -> some View {
        IconMenu("ellipsis", "More", style: .bordered, ax: "next-up-more") {
            ForEach(actions) { action in
                Button(action.label) { run(action) }.disabled(action.locked != nil)
            }
        }
    }

    private func run(_ action: NextUpAction) {
        model.perform(CommandInvocation(name: action.command, arguments: action.arguments, target: action.target))
    }
}
