import Foundation
@testable import HeedCore
import Testing

/// The narrow top is wired as the design says: the pill replaces the view menu and the tall list, the popover reuses
/// the
/// rails' hover machine, and its keys are taken in `handleKey`, never anywhere else. The app target cannot be linked
/// here, so this reads its source.
struct SessionPillGuardTests {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func theTitleBarHasThePillInPlaceOfTheViewMenu() throws {
        let window = try source("Sources/HeedApp/Views/MainWindow.swift")
        #expect(window.contains("SessionPillView("))
        #expect(window.contains("SessionPill.form("))
        #expect(window.contains("SessionPill.width("))
        #expect(!window.contains("narrowTabs"), "the Sessions ▾ menu is gone")
        #expect(!window.contains("QueueStrip"), "the tall list is gone")
        #expect(window.contains("SessionPillLayer("))
        // The needs-you pill gives way to the pill's badge in the narrow form only.
        #expect(window.contains("!pill.isEmpty, !pillForm"))
    }

    @Test func theListOfSessionsIsNotDrawnInTheWindowAnyMore() throws {
        let views = try source("Sources/HeedApp/Views/ZenViews.swift")
        #expect(!views.contains("struct QueueStrip") && !views.contains("CompactQueue"))
    }

    @Test func thePopoverUsesTheHoverMachineAndTakesItsKeysInHandleKey() throws {
        let model = try source("Sources/HeedApp/Model/AppModel+SessionPill.swift")
        #expect(model.contains("HoverFlyoutModel()") && model.contains("SessionPillPicker"))
        #expect(
            model.contains("var ownsKeys: Bool { isOpen && hover.pinned }"),
            "a popover the pointer rests on takes no key"
        )
        let app = try source("Sources/HeedApp/Model/AppModel.swift")
        #expect(app.contains("if sessionPillKey(stroke) { return true }"))
        #expect(app.contains("openSessionPillFilter()"), "`/` opens the popover where there is no sidebar")
        let rail = try source("Sources/HeedApp/Model/AppModel+NarrowRail.swift")
        #expect(rail.contains("closeSessionPill()"), "⎋ closes a popover the pointer opened")
    }

    @Test func theRowsAreTheRecencyOrderWithTheSharedSelectionLanguage() throws {
        let model = try source("Sources/HeedApp/Model/AppModel+SessionPill.swift")
        #expect(model.contains("recentSessions"))
        let views = try source("Sources/HeedApp/Views/SessionPillViews.swift")
        #expect(views.contains(".heedSelected(sunk"), "the current row is the shared sunken well")
        #expect(views.contains("model.keyText(for: \"session.mru.next\")"))
        #expect(views.contains("model.keyText(for: \"session.attention\")"))
    }
}
