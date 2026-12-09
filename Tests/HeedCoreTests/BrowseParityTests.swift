import Foundation
@testable import HeedCore
import Testing

/// The pure parts of Browse's key and menu parity with the other views.
struct BrowseParityTests {
    // MARK: Reader scroll

    @Test func aPressMovesAThirdOfTheScreenAndStopsAtTheEnds() {
        #expect(ReaderScroll.next(offset: 0, visible: 300, content: 1000, direction: 1) == 100)
        #expect(ReaderScroll.next(offset: 100, visible: 300, content: 1000, direction: -1) == 0)
        #expect(ReaderScroll.next(offset: 0, visible: 300, content: 1000, direction: -1) == 0)
        #expect(ReaderScroll.next(offset: 650, visible: 300, content: 1000, direction: 1) == 700)
        #expect(ReaderScroll.next(offset: 0, visible: 300, content: 1000, direction: 1, count: 3) == 300)
    }

    @Test func contentShorterThanTheScreenDoesNotScroll() {
        #expect(ReaderScroll.next(offset: 0, visible: 300, content: 200, direction: 1) == 0)
    }

    @Test func theReaderKeysAreBoundInBrowseOnly() {
        let browse = Dictionary(DefaultKeys.scoped["browse"]!.map { ($0.0, $0.1) }) { first, _ in first }
        #expect(browse["<C-e>"] == "browse.reader.down")
        #expect(browse["<C-y>"] == "browse.reader.up")
        #expect(!DefaultKeys.normal.contains { $0.0 == "<C-e>" })
    }

    // MARK: gS in Browse

    @Test func gSGoesToTheFirstSessionStartedFromTheItem() {
        let repo = Repo(org: "acme", name: "docs")
        let item = BrowseItem(
            repo: repo, number: 12, kind: .issue, title: ExternalText("t", source: .issueTitle, author: .unknown),
            state: .open, author: "mara", updatedAt: Date(timeIntervalSince1970: 2_000_000_000)
        )
        let origins = BrowseOrigins.build(
            sessions: [
                .init(id: "s1", issues: [IssueRef(repo: repo, number: 12)], pulls: []),
                .init(id: "s2", issues: [], pulls: [PullRef(repo: repo, number: 12)]),
            ], goalItems: []
        )
        #expect(origins.session(for: item) == "s1")
        #expect(BrowseOrigins.empty.session(for: item) == nil)
    }

    // MARK: Session keys from other views

    @Test(arguments: [
        "session.pin",
        "session.park",
        "agent.switch",
        "overlay.diff",
        "links.pick",
        "issue.add",
        "pr.track"
    ])
    func aSessionKeyOutsideSessionsSaysWhatItIsFor(command: String) {
        let decision = SessionKeyGuard.decide(
            command: command, view: "browse", key: "m", sessionsKey: "gs", overlayOpen: false
        )
        #expect(decision == .say("m works on a session: gs"))
        for view in ["sessions", "trace"] {
            #expect(SessionKeyGuard.decide(command: command, view: view, key: "m", sessionsKey: "gs") == .run)
        }
    }

    @Test func aClickedTargetAndAnOpenDiffAreNotHiddenSelections() {
        #expect(
            SessionKeyGuard.decide(
                command: "session.pin", view: "browse", key: "m", sessionsKey: "gs", targeted: true
            ) == .run
        )
        #expect(
            SessionKeyGuard.decide(
                command: "overlay.diff", view: "browse", key: "gd", sessionsKey: "gs", overlayOpen: true
            ) == .run
        )
    }

    @Test func otherCommandsAreNeverGuarded() {
        for command in ["jump.back", "browse.open", "open.browser", "view.goals", "select.pin"] {
            #expect(SessionKeyGuard.decide(command: command, view: "browse", key: "x", sessionsKey: "gs") == .run)
        }
    }

    @Test func theSessionChromeSaysSoAndPaneMovesDoNothingInBrowse() {
        #expect(
            SessionKeyGuard.decide(command: "inspector.toggle", view: "browse", key: "zi", sessionsKey: "gs")
                == .say("zi is for Sessions' own chrome: gs")
        )
        for command in ["pane.left", "pane.right", "pane.up", "pane.down"] {
            #expect(SessionKeyGuard.decide(command: command, view: "browse", key: "h", sessionsKey: "gs") == .ignore)
            #expect(SessionKeyGuard.decide(command: command, view: "sessions", key: "h", sessionsKey: "gs") == .run)
        }
    }

    @Test func everyGuardedCommandExistsAndIsBound() {
        let names = Set(Commands.all.map(\.name))
        let bound = Set((DefaultKeys.normal).map(\.1))
        for command in SessionKeyGuard.sessionCommands.union(SessionKeyGuard.sessionChrome) {
            #expect(names.contains(command), "\(command) is not a command")
        }
        for command in SessionKeyGuard.sessionCommands.subtracting(["session.pin"]) where command != "issue.remove" {
            #expect(bound.contains(command), "\(command) has no key in NORMAL")
        }
    }

    // MARK: The jump sheet

    @Test func theJumpSheetTakesJKReturnAndEscape() {
        var cursor = 0
        #expect(BrowseJumpKeys.handle(KeyStroke("j"), cursor: &cursor, count: 3) == .none)
        #expect(cursor == 1)
        #expect(BrowseJumpKeys.handle(KeyStroke("Down"), cursor: &cursor, count: 3) == .none)
        #expect(BrowseJumpKeys.handle(KeyStroke("j"), cursor: &cursor, count: 3) == .none)
        #expect(cursor == 2, "the end stops")
        #expect(BrowseJumpKeys.handle(KeyStroke("k"), cursor: &cursor, count: 3) == .none)
        #expect(BrowseJumpKeys.handle(KeyStroke("CR"), cursor: &cursor, count: 3) == .choose(1))
        #expect(BrowseJumpKeys.handle(.escape, cursor: &cursor, count: 3) == .close)
        #expect(BrowseJumpKeys.handle(KeyStroke("q"), cursor: &cursor, count: 3) == .close)
        #expect(BrowseJumpKeys.handle(KeyStroke("G"), cursor: &cursor, count: 3) == .none)
        #expect(cursor == 2)
        #expect(BrowseJumpKeys.handle(KeyStroke("/"), cursor: &cursor, count: 3) == .search)
    }

    @Test func anEmptyJumpSheetChoosesNothing() {
        var cursor = 5
        #expect(BrowseJumpKeys.handle(KeyStroke("CR"), cursor: &cursor, count: 0) == .none)
        #expect(cursor == 0)
    }

    // MARK: The title tab's badge

    @Test func aTabWearsWhatIsNewAndNeverAZero() {
        #expect(MainSwitcher.badge("browse", new: ["browse": 3]) == 3)
        #expect(MainSwitcher.badge("browse", new: ["browse": 0]) == nil)
        #expect(MainSwitcher.badge("goals", new: ["browse": 3]) == nil)
    }
}
