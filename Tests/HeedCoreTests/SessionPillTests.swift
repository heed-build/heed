import Foundation
@testable import HeedCore
import Testing

/// The narrow top: which form shows at which width, what the pill says, how the popover lists the sessions and what
/// its keys do (`SessionPill`, `SessionPillPicker`).
struct SessionPillTests {
    private func session(
        _ id: String, _ state: AgentState = .working, title: String? = nil, activity: String = "",
        reason: String? = nil, repo: Repo? = Fixtures.docsToolkit
    ) -> Session {
        var made = Session(
            id: id, title: title ?? "Title of \(id)", repos: repo.map { [$0] } ?? [], branch: id, agent: "claude",
            state: ObservedState(state, reason: reason), activity: activity
        )
        made.shortID = String(id.prefix(2))
        return made
    }

    // MARK: Which form

    @Test func theViewTabsYieldToThePillUnder760() {
        #expect(SessionPill.form(size: .side, width: 720) == .pill)
        #expect(SessionPill.form(size: .side, width: 400) == .pill)
        #expect(SessionPill.form(size: .slim, width: 330) == .pill)
        #expect(SessionPill.form(size: .medium, width: 760) == .tabs)
        #expect(SessionPill.form(size: .full, width: 1400) == .tabs)
        // A bar too narrow for the row has the pill whatever its rung says.
        #expect(SessionPill.form(size: .medium, width: 600) == .pill)
    }

    @Test func theNoteAndTheTileComeWithWidth() {
        #expect(!SessionPill.showsNote(width: 559) && SessionPill.showsNote(width: 560))
        #expect(!SessionPill.showsTile(width: 559) && SessionPill.showsTile(width: 560))
    }

    // MARK: The pill

    @Test func thePillSaysTheCurrentSessionAndItsNoteFrom560() {
        let all = [session("aa", .working, activity: "Bash"), session("bb")]
        let wide = SessionPill.content(current: all[0], sessions: all, width: 560)
        #expect(wide.title == "Title of aa" && wide.note == "Bash" && wide.shortID == "aa")
        #expect(wide.showsTile && wide.hasOthers && wide.badge == 0 && !wide.needsYou)
        let narrow = SessionPill.content(current: all[0], sessions: all, width: 400)
        #expect(narrow.note == nil && !narrow.showsTile)
        #expect(narrow.title == wide.title)
    }

    @Test func aSessionThatAsksIsThePillsOwnStateAndNotItsBadge() {
        let all = [session("aa", .asking, reason: "asked a question"), session("bb")]
        let content = SessionPill.content(current: all[0], sessions: all, width: 560)
        #expect(content.needsYou && content.state == .asking && content.badge == 0)
        #expect(content.note == "asked a question")
    }

    @Test func theBadgeCountsTheOtherSessionsThatNeedYou() {
        let all = [
            session("aa"), session("bb", .asking), session("cc", .blocked), session("dd", .done), session("ee", .idle),
        ]
        #expect(SessionPill.content(current: all[0], sessions: all, width: 400).badge == 2)
        // Asking itself, the pill's session is not counted among the others.
        #expect(SessionPill.content(current: all[1], sessions: all, width: 400).badge == 1)
    }

    @Test func oneSessionHasNoOthersToList() {
        let only = [session("aa")]
        #expect(!SessionPill.content(current: only[0], sessions: only, width: 560).hasOthers)
        #expect(SessionPill.content(current: nil, sessions: [], width: 560).isEmpty)
    }

    @Test func aChatHasNoTile() {
        var chat = session("cc", repo: nil)
        chat.branch = ""
        #expect(!SessionPill.content(current: chat, sessions: [chat], width: 720).showsTile)
    }

    // MARK: The pill's width

    @Test func thePillTakesWhatTheSlotAndTheRightControlsLeave() {
        let kept = SessionPill.width(bar: 720, leading: 82, right: 140, slotGlyph: 78)
        #expect(kept.slotKept)
        #expect(kept.width == min(720 - 12 - 82 - 140 - (78 + 28), SessionPill.maxWidth))
        let none = SessionPill.width(bar: 720, leading: 82, right: 140, slotGlyph: nil)
        #expect(none.width == SessionPill.maxWidth && !none.slotKept)
    }

    @Test func thePillNeverYieldsTheSlotFoldsFirst() {
        // At 400 with a Run slot: 400 - 12 - 82 - 130 = 176; the slot's room would leave 70, under the minimum.
        let tight = SessionPill.width(bar: 400, leading: 82, right: 130, slotGlyph: 78)
        #expect(!tight.slotKept)
        #expect(tight.width == 176)
        // Room for both: the slot keeps its room and the pill is still at least the minimum.
        let roomy = SessionPill.width(bar: 560, leading: 82, right: 130, slotGlyph: 38)
        #expect(roomy.slotKept && roomy.width >= SessionPill.minWidthWithSlot)
        // The slot's room is not worth a pill under that: at 480 the slot folds and the pill keeps the room.
        let folded = SessionPill.width(bar: 480, leading: 82, right: 130, slotGlyph: 78)
        #expect(!folded.slotKept && folded.width == 480 - 12 - 82 - 130)
        // Never under the minimum, whatever is left.
        #expect(SessionPill.width(bar: 300, leading: 82, right: 130, slotGlyph: 38).width == SessionPill.minWidth)
    }

    // MARK: The list

    @Test func needsYouComesFirstThenRecencyAndTheCurrentSessionIsMarked() {
        let all = [
            session("aa", .working), session("bb", .done), session("cc", .asking), session("dd", .idle),
            session("ee", .blocked),
        ]
        let listing = SessionPill.listing(sessions: all, current: "aa")
        #expect(listing.rows.map(\.id) == ["cc", "ee", "aa", "bb", "dd"])
        #expect(listing.rows.filter(\.current).map(\.id) == ["aa"])
        #expect(listing.more == 0 && listing.total == 5)
        #expect(listing.rows[0].needsYou && !listing.rows[2].needsYou)
    }

    @Test func theListHoldsSevenRowsAndSaysHowManyAreLeft() {
        let all = (0 ..< 15).map { session(String(format: "s%02d", $0)) }
        let listing = SessionPill.listing(sessions: all, current: "s00")
        #expect(listing.rows.count == 7 && listing.more == 8 && listing.total == 15)
        #expect(listing.moreText(filtering: false) == "+8 more · type to filter")
        #expect(listing.moreText(filtering: true) == "+8 more")
        #expect(SessionPill.listing(sessions: Array(all.prefix(7)), current: nil).moreText(filtering: false) == nil)
    }

    @Test func typingFiltersByTitleIdRepoAndNote() {
        let all = [
            session("aa", title: "Rebuild the docs site", activity: "Bash"),
            session("bb", title: "Fix the sitemap", repo: Repo(org: "acme", name: "robots")),
            session("cc", title: "Wire the landing copy"),
        ]
        func ids(_ query: String) -> [String] { SessionPill.listing(sessions: all, current: "aa", query: query).ids }
        #expect(ids("site") == ["aa", "bb"])
        #expect(ids("SITE MAP") == ["bb"])
        #expect(ids("cc") == ["cc"])
        #expect(ids("robots") == ["bb"])
        #expect(ids("bash") == ["aa"])
        #expect(ids("nothing") == [])
        #expect(ids("  ") == ["aa", "bb", "cc"])
    }

    @Test func aFilterWorksOnEverySessionNotJustTheSeven() {
        let all = (0 ..< 15).map { session(String(format: "s%02d", $0), title: $0 == 13 ? "the needle" : "hay") }
        let listing = SessionPill.listing(sessions: all, current: "s00", query: "needle")
        #expect(listing.ids == ["s13"] && listing.more == 0)
    }

    @Test func theKeyboardStartsOnTheFirstOtherSession() {
        let all = [session("aa", .working), session("bb", .done)]
        let listing = SessionPill.listing(sessions: all, current: "aa")
        #expect(SessionPill.startCursor(listing) == 1)
        let lone = SessionPill.listing(sessions: [all[0]], current: "aa")
        #expect(SessionPill.startCursor(lone) == 0)
        #expect(SessionPill.startCursor(SessionPill.listing(sessions: [], current: nil)) == nil)
    }

    // MARK: The keys

    private func press(
        _ picker: inout SessionPillPicker,
        _ key: String,
        ids: [String] = ["a", "b", "c"],
        _ modifiers: KeyStroke.Modifiers = []
    ) -> SessionPillPicker.Outcome {
        picker.handle(KeyStroke(key, modifiers), ids: ids, start: 1)
    }

    @Test func jKAndTheArrowsMoveAndReturnSelects() {
        var picker = SessionPillPicker()
        #expect(press(&picker, "j") == .handled)
        #expect(picker.cursor == 2)
        _ = press(&picker, "j")
        #expect(picker.cursor == 2, "stops at the end")
        _ = press(&picker, "k")
        _ = press(&picker, "Up")
        #expect(picker.cursor == 0)
        _ = press(&picker, "Down")
        #expect(press(&picker, "CR") == .select("b"))
        var other = SessionPillPicker()
        _ = press(&other, "n", .control)
        #expect(other.cursor == 2)
    }

    @Test func returnWithoutMovingGoesToTheFirstOther() {
        var picker = SessionPillPicker()
        #expect(press(&picker, "CR") == .select("b"))
        var empty = SessionPillPicker()
        #expect(press(&empty, "CR", ids: []) == .close)
    }

    @Test func escapeCloses() {
        var picker = SessionPillPicker()
        #expect(press(&picker, "Esc") == .close)
    }

    @Test func typingStartsAFilterAfterWhichJAndKAreLetters() {
        var picker = SessionPillPicker()
        _ = press(&picker, "x")
        #expect(picker.filtering && picker.query == "x" && picker.cursor == nil)
        _ = press(&picker, "j")
        _ = press(&picker, "k")
        #expect(picker.query == "xjk")
        _ = press(&picker, "Space")
        _ = press(&picker, "a")
        #expect(picker.query == "xjk a")
        // The arrows still move while filtering.
        _ = press(&picker, "Down")
        #expect(picker.cursor == 2)
        // Typing again puts the cursor back on the first match.
        _ = press(&picker, "b")
        #expect(picker.cursor == nil)
    }

    @Test func slashOpensTheFilterAndBackspaceLeavesIt() {
        var picker = SessionPillPicker()
        _ = press(&picker, "/")
        #expect(picker.filtering && picker.query.isEmpty)
        _ = press(&picker, "a")
        _ = press(&picker, "BS")
        #expect(picker.filtering && picker.query.isEmpty)
        _ = press(&picker, "BS")
        #expect(!picker.filtering)
        _ = press(&picker, "j")
        #expect(picker.cursor == 2, "j moves again once the filter is off")
    }

    @Test func aLeadingSpaceAndControlKeysAreNoText() {
        var picker = SessionPillPicker(filtering: true)
        _ = press(&picker, "Space")
        #expect(picker.query.isEmpty)
        _ = press(&picker, "w", .control)
        _ = press(&picker, "F5")
        #expect(picker.query.isEmpty)
    }

    @Test func shiftedLettersAreText() {
        var picker = SessionPillPicker(filtering: true)
        _ = press(&picker, "A", .shift)
        #expect(picker.query == "A")
    }
}
