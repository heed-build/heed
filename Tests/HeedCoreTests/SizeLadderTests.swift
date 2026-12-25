import Foundation
@testable import HeedCore
import Testing

struct SizeLadderTests {
    private func size(_ width: Double, _ height: Double = 800) -> SizeClass {
        SizeLadder.classify(width: width, height: height).size
    }

    @Test(arguments: [
        (1440.0, SizeClass.full), (1180.0, .full), (1179.0, .medium), (760.0, .medium), (759.0, .side),
        (480.0, .side), (400.0, .side), (399.0, .slim), (320.0, .slim), (319.0, .mini), (220.0, .mini),
    ])
    func widthsPickTheRung(width: Double, expected: SizeClass) {
        #expect(size(width) == expected)
    }

    @Test func aShortWindowIsMiniWhateverItsWidth() {
        #expect(size(1440, 379) == .mini)
        #expect(size(1440, 380) == .full)
        #expect(size(500, 300) == .mini)
    }

    @Test func compactIsMediumOrWiderUnder600High() {
        #expect(SizeLadder.classify(width: 900, height: 599).compact)
        #expect(!SizeLadder.classify(width: 900, height: 600).compact)
        #expect(SizeLadder.classify(width: 1440, height: 500).compact)
        // Side is a column already: height does not make it Compact.
        #expect(!SizeLadder.classify(width: 500, height: 500).compact)
    }

    @Test func crossingUpwardNeedsTwelvePointsOver() {
        let side = WindowShape(size: .side)
        #expect(SizeLadder.classify(width: 771, height: 800, previous: side).size == .side)
        #expect(SizeLadder.classify(width: 772, height: 800, previous: side).size == .medium)
    }

    @Test func crossingDownwardNeedsTwelvePointsUnder() {
        let medium = WindowShape(size: .medium)
        #expect(SizeLadder.classify(width: 748, height: 800, previous: medium).size == .medium)
        #expect(SizeLadder.classify(width: 747, height: 800, previous: medium).size == .side)
    }

    @Test func aDragHoveringOnABoundaryNeverFlickers() {
        var shape = SizeLadder.classify(width: 700, height: 800)
        var changes = 0
        let drag: [Double] = Array(stride(from: 700.0, through: 790, by: 3))
            + Array(stride(from: 790.0, through: 730, by: -3)) + [755, 765, 750, 770, 760, 758, 762]
        for width in drag {
            let next = SizeLadder.classify(width: width, height: 800, previous: shape)
            if next != shape { changes += 1 }
            shape = next
        }
        // Up once at 772; down never (the lowest it went was 730, under 748: once).
        #expect(changes == 2)
    }

    @Test func everyBoundaryHasTheSamePlay() {
        for rung in [SizeClass.slim, .side, .medium, .full] {
            let below = WindowShape(size: SizeClass(rawValue: rung.rawValue - 1)!)
            let b = rung.minimumWidth
            #expect(SizeLadder.classify(width: b + 11, height: 800, previous: below).size == below.size)
            #expect(SizeLadder.classify(width: b + 12, height: 800, previous: below).size == rung)
            let at = WindowShape(size: rung)
            #expect(SizeLadder.classify(width: b - 11, height: 800, previous: at).size == rung)
            #expect(SizeLadder.classify(width: b - 13, height: 800, previous: at).size == below.size)
        }
    }

    @Test func heightHasHysteresisToo() {
        let full = WindowShape(size: .full)
        #expect(SizeLadder.classify(width: 1440, height: 370, previous: full).size == .full)
        #expect(SizeLadder.classify(width: 1440, height: 367, previous: full).size == .mini)
        let mini = WindowShape(size: .mini)
        #expect(SizeLadder.classify(width: 1440, height: 391, previous: mini).size == .mini)
        #expect(SizeLadder.classify(width: 1440, height: 392, previous: mini).size == .full)
    }

    @Test func compactHasHysteresis() {
        let tall = WindowShape(size: .medium)
        #expect(!SizeLadder.classify(width: 900, height: 590, previous: tall).compact)
        #expect(SizeLadder.classify(width: 900, height: 587, previous: tall).compact)
        let short = WindowShape(size: .medium, compact: true)
        #expect(SizeLadder.classify(width: 900, height: 611, previous: short).compact)
        #expect(!SizeLadder.classify(width: 900, height: 612, previous: short).compact)
    }

    @Test func theMinimumWindowIsAPill() {
        #expect(MiniForm.form(height: SizeLadder.minimumHeight) == .pill)
        #expect(MiniForm.form(height: 119) == .pill)
        #expect(MiniForm.form(height: 120) == .card)
        #expect(SizeLadder.minimumWidth < SizeClass.slim.minimumWidth)
    }
}

struct ZenLayoutTests {
    private func layout(_ size: SizeClass, compact: Bool = false, quiet: Bool = false) -> ZenLayout {
        ZenLayout(shape: WindowShape(size: size, compact: compact), quiet: quiet)
    }

    @Test func fullIsTheWindowAsItWas() {
        let full = ZenLayout.standard
        #expect(full.tabs == .row)
        #expect(full.queue == .sidebar)
        #expect(full.inspectorShown)
        #expect(full.titleStripShown)
        #expect(full.statusStripShown(modeIsNormal: true, messageNeedsLine: false))
        #expect(full.glassAllowed(pinned: false))
    }

    @Test func titleTabsBecomeASwitcherFromSideDown() {
        #expect(layout(.medium).tabs == .row)
        #expect(layout(.side).tabs == .switcher)
        #expect(layout(.slim).tabs == .switcher)
    }

    @Test func theQueueFollowsTheRung() {
        #expect(layout(.medium).queue == .sidebar)
        #expect(layout(.side).queue == .strip(rows: 4))
        #expect(layout(.slim).queue == .strip(rows: 1))
        #expect(layout(.mini).queue == .none)
        #expect(layout(.full, quiet: true).queue == .none)
    }

    @Test func theStatusStripHidesBelowMediumAndReturnsOnNeed() {
        for size in [SizeClass.side, .slim] {
            #expect(!layout(size).statusStripShown(modeIsNormal: true, messageNeedsLine: false))
            #expect(layout(size).statusStripShown(modeIsNormal: false, messageNeedsLine: false))
            #expect(layout(size).statusStripShown(modeIsNormal: true, messageNeedsLine: true))
        }
        #expect(layout(.medium).statusStripShown(modeIsNormal: true, messageNeedsLine: false))
        #expect(layout(.medium, compact: true).statusStripShown(modeIsNormal: true, messageNeedsLine: false))
        #expect(!layout(.full, quiet: true).statusStripShown(modeIsNormal: true, messageNeedsLine: false))
        #expect(layout(.full, quiet: true).statusStripShown(modeIsNormal: false, messageNeedsLine: false))
    }

    @Test func glassOnlyWhileUnpinnedAtMediumOrLarger() {
        #expect(layout(.medium).glassAllowed(pinned: false))
        #expect(!layout(.medium).glassAllowed(pinned: true))
        #expect(!layout(.side).glassAllowed(pinned: false))
        #expect(!layout(.slim).glassAllowed(pinned: false))
        #expect(!layout(.mini).glassAllowed(pinned: false))
        #expect(!layout(.full, quiet: true).glassAllowed(pinned: false))
    }

    @Test func quietChangesChromeNeverTheRung() {
        let quiet = layout(.side, quiet: true)
        #expect(quiet.shape.size == .side)
        #expect(!quiet.titleStripShown)
        #expect(quiet.centredColumn)
        #expect(!quiet.inspectorShown)
    }

    @Test func theAlertLineShowsInNarrowRungsAndQuiet() {
        let needs = NeedsFacts(blocked: 1)
        #expect(ZenAlert.lineShown(layout(.side), needs: needs))
        #expect(ZenAlert.lineShown(layout(.full, quiet: true), needs: needs))
        #expect(!ZenAlert.lineShown(layout(.full), needs: needs))
        #expect(!ZenAlert.lineShown(layout(.side), needs: NeedsFacts()))
        #expect(ZenAlert.breathes(from: 0, to: 1))
        #expect(!ZenAlert.breathes(from: 2, to: 2))
        #expect(!ZenAlert.breathes(from: 2, to: 1))
    }

    @Test func revealZones() {
        #expect(QuietReveal.zone(x: 300, y: 2) == .top)
        #expect(QuietReveal.zone(x: 2, y: 300) == .left)
        #expect(QuietReveal.zone(x: 300, y: 300) == .none)
        #expect(QuietReveal.stillOver(.top, x: 300, y: 30, stripHeight: 44, queueWidth: 260))
        #expect(!QuietReveal.stillOver(.top, x: 300, y: 80, stripHeight: 44, queueWidth: 260))
        #expect(!QuietReveal.stillOver(.none, x: 0, y: 0, stripHeight: 44, queueWidth: 260))
    }

    @Test func theColumnIsTheStepsMeasureWithinTheWindow() {
        #expect(QuietColumn.width(window: 2560, step: .normal) == 760)
        #expect(QuietColumn.width(window: 2560, step: .large) == 900)
        #expect(QuietColumn.width(window: 2560, step: .larger) == 1040)
        #expect(QuietColumn.width(window: 500, step: .larger) == 452)
    }
}

struct TerminalStepTests {
    @Test func stepsAre12_15_18Points() {
        #expect(TerminalStep.allCases.map(\.points) == [12, 15, 18])
    }

    @Test func largerAndSmallerClamp() {
        #expect(TerminalStep.normal.smaller == .normal)
        #expect(TerminalStep.larger.bigger == .larger)
        #expect(TerminalStep.normal.bigger == .large)
        #expect(TerminalStep.larger.smaller == .large)
    }

    @Test func quietDefaultsToFifteenButAChoiceWins() {
        #expect(TerminalStep.effective(chosen: nil, quiet: false) == .normal)
        #expect(TerminalStep.effective(chosen: nil, quiet: true) == .large)
        #expect(TerminalStep.effective(chosen: .normal, quiet: true) == .normal)
        #expect(TerminalStep.effective(chosen: .larger, quiet: false) == .larger)
    }
}

struct ZenWindowTests {
    private let screen = ZenRect(x: 0, y: 40, width: 1440, height: 830)
    private let window = ZenRect(x: 100, y: 100, width: 900, height: 600)

    @Test func dockingHugsTheRightEdgeAtSideWidthAndFullHeight() {
        let docked = ZenWindow.docked(in: screen)
        #expect(docked == ZenRect(x: 960, y: 40, width: 480, height: 830))
        #expect(SizeLadder.classify(width: docked.width, height: docked.height).size == .side)
    }

    @Test func aScreenNarrowerThanSideIsFilled() {
        #expect(ZenWindow.docked(in: ZenRect(x: 0, y: 0, width: 400, height: 700)).width == 400)
    }

    @Test func theSameKeyBringsTheFrameBack() {
        var state = ZenWindowState()
        guard case let .dock(first) = state.toggle(current: window, visible: screen) else { return }
        #expect(first == ZenWindow.docked(in: screen))
        #expect(state.docked)
        guard case let .restore(second) = state.toggle(current: first, visible: screen) else { return }
        #expect(second == window)
        #expect(!state.docked)
    }

    @Test func aWindowAlreadyAtTheRightEdgeStillVisiblyToggles() {
        var state = ZenWindowState()
        let already = ZenWindow.docked(in: screen)
        let out = state.toggle(current: already, visible: screen)
        #expect(out == .restore(ZenWindow.roomy(in: screen)))
        #expect(out.frame != already)
        #expect(!out.message.isEmpty)
        let back = state.toggle(current: out.frame, visible: screen)
        #expect(back == .dock(already))
    }

    @Test func aStaleRememberedFrameDoesNotFoolTheToggle() {
        var state = ZenWindowState(previous: window)
        // The person moved the window away from the edge by hand: the key docks, it does not "go back".
        let moved = ZenRect(x: 300, y: 100, width: 700, height: 500)
        #expect(state.toggle(current: moved, visible: screen) == .dock(ZenWindow.docked(in: screen)))
        #expect(state.previous == moved)
    }

    @Test func zenEntersPinnedAndLeavesUnpinned() {
        var state = ZenWindowState()
        _ = state.toggle(current: window, visible: screen)
        #expect(state.pinned)
        _ = state.toggle(current: ZenWindow.docked(in: screen), visible: screen)
        #expect(!state.pinned)
    }

    @Test func aPinThePersonMadeSurvivesLeavingZen() {
        var state = ZenWindowState(pinned: true)
        _ = state.toggle(current: window, visible: screen)
        _ = state.toggle(current: ZenWindow.docked(in: screen), visible: screen)
        #expect(state.pinned)
        var other = ZenWindowState()
        _ = other.toggle(current: window, visible: screen)
        other.togglePin()
        #expect(!other.pinned)
        other.togglePin()
        _ = other.toggle(current: ZenWindow.docked(in: screen), visible: screen)
        #expect(other.pinned)
    }

    @Test func aFrameOnAScreenThatIsGoneComesBackReachable() {
        let off = ZenRect(x: 3000, y: -500, width: 900, height: 600)
        let back = ZenWindow.restorable(off, in: screen)
        #expect(back.x + back.width <= screen.maxX)
        #expect(back.y >= screen.y)
        #expect(ZenWindow.restorable(ZenRect(x: 0, y: 40, width: 5000, height: 5000), in: screen).width == 1440)
    }

    @Test func thePillKeepsTheTopLeftAndShrinksDown() {
        let pill = ZenWindowState.pill(from: ZenRect(x: 10, y: 100, width: 280, height: 360))
        #expect(pill == ZenRect(x: 10, y: 416, width: 280, height: 44))
    }
}
