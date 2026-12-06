@testable import HeedCore
import Testing

struct StatusCardTests {
    @Test func theOrdinaryCardNamesTheRevealKeyAndHelp() {
        let hints = StatusCard.hints(mode: .normal)
        #expect(hints.map { StatusCard.text($0) } == ["F keys", "? help"])
        #expect(hints.map(\.command) == ["mode.hint", "overlay.help"])
    }

    @Test func aReboundKeyShowsAsBound() {
        let hints = StatusCard.hints(mode: .normal, keys: .init(reveal: "gf", help: "<D-/>"))
        #expect(hints.map { StatusCard.text($0) } == ["gf keys", "<D-/> help"])
    }

    @Test(arguments: Mode.allCases)
    func noModeShowsMoreThanTwoHints(_ mode: Mode) {
        #expect(StatusCard.hints(mode: mode).count <= StatusCard.maxHints)
        #expect(StatusCard.hints(mode: mode, filtering: true).count <= StatusCard.maxHints)
    }

    @Test func insertSaysHowToLeave() {
        let hints = StatusCard.hints(mode: .insert, keys: .init(insertEscape: "⇧⎋"))
        #expect(hints.map { StatusCard.text($0) } == ["⇧⎋ to leave"])
    }

    @Test func hintModeSaysLabelsOrKeysAndHowToLeave() {
        let hints = StatusCard.hints(mode: .hint)
        #expect(hints.map { StatusCard.text($0) } == ["type a label or a key", "⎋ cancel"])
    }

    @Test func theFilterLineHasItsOwnPillAndHints() {
        #expect(StatusCard.pill(mode: .normal, filtering: true) == "FILTER")
        #expect(StatusCard.pill(mode: .normal, filtering: false) == "NORMAL")
        #expect(StatusCard.pill(mode: .insert, filtering: true) == "INSERT")
        #expect(StatusCard.hints(mode: .normal, filtering: true).map { StatusCard.text($0) } == ["↩ keep", "⎋ clear"])
    }
}

struct ModeNameTests {
    @Test func theKeymapsModesKeepTheirNames() {
        for mode in Mode.allCases {
            let name = ModeName(
                mode: mode, filtering: true, thread: true, asking: true, running: true, paneZoomed: true
            )
            if mode == .normal { continue }
            #expect(name.pill == mode.label, "\(mode) is not renamed by what is on")
            #expect(name.mode == mode)
        }
    }

    @Test func normalIsNamedByWhatIsOn() {
        #expect(ModeName(mode: .normal) == .normal)
        #expect(ModeName(mode: .normal, paneZoomed: true) == .zoom)
        #expect(ModeName(mode: .normal, thread: true) == .zoom)
        #expect(ModeName(mode: .normal, asking: true) == .ask)
        #expect(ModeName(mode: .normal, running: true) == .run)
        #expect(ModeName(
            mode: .normal, filtering: true, thread: true, asking: true, running: true, paneZoomed: true
        ) == .filter)
    }

    @Test func theRunsCardIsRunOverAZoomedPaneAndAnAskAndAThreadTakeItsPlace() {
        #expect(ModeName(mode: .normal, running: true, paneZoomed: true) == .run)
        #expect(ModeName(mode: .normal, asking: true, running: true) == .ask)
        #expect(ModeName(mode: .normal, thread: true, running: true) == .zoom)
        // The terminal has the keys in INSERT, whatever card they are typed into.
        #expect(ModeName(mode: .insert, running: true) == .insert)
    }

    @Test func runNamesItsTwoKeysAsBound() {
        let hints = StatusCard.hints(name: .run, keys: .init(send: "a", again: "r"))
        #expect(hints.map { StatusCard.text($0) } == ["a send to agent", "r run again"])
        #expect(hints.map(\.command) == ["taskrun.send", "taskrun.again"])
        #expect(hints.count <= StatusCard.maxHints)
        #expect(ModeName.run.pill == "RUN" && ModeName.run.mode == .normal)
    }

    @Test func aThreadOpenedFromAnAskIsZoomAndAnAskTakesThePlaceOfAZoomedPane() {
        #expect(ModeName(mode: .normal, thread: true, asking: true) == .zoom)
        #expect(ModeName(mode: .normal, asking: true, paneZoomed: true) == .ask)
    }

    @Test func theNewNamesSitOnNormalAndAreNotMoreModes() {
        #expect([ModeName.filter, .ask, .run, .zoom].allSatisfy { $0.mode == .normal })
        #expect(ModeName.allCases.count == Mode.allCases.count + 4)
        #expect(ModeName.ask.pill == "ASK" && ModeName.zoom.pill == "ZOOM")
    }

    @Test func zoomNamesHowToLeaveAsBound() {
        let hints = StatusCard.hints(name: .zoom, keys: .init(zoom: "⌃w z"))
        #expect(hints.map { StatusCard.text($0) } == ["⌃w z back"])
        #expect(hints.first?.command == "pane.zoom")
        #expect(StatusCard.hints(name: .zoom, keys: .init(zoom: "gz")).map { StatusCard.text($0) } == ["gz back"])
        #expect(StatusCard.hints(name: .ask).count <= StatusCard.maxHints)
    }
}

struct AskLineTests {
    @Test func aQuestionNamesItsOptionsTheAnswerAndTheWayBack() {
        let line = AskLine.text(.question(options: 3, suggestion: false))
        #expect(line == "1…3 pick · i answer · c ask the controller · ⎋ back")
    }

    @Test func aSuggestionIsTakenWithY() {
        let line = AskLine.text(.question(options: 1, suggestion: true))
        #expect(line == "1 pick · y take the suggestion · i answer · c ask the controller · ⎋ back")
    }

    @Test func moreThanNineOptionsReadToNine() {
        #expect(AskLine.text(.question(options: 12, suggestion: false)).hasPrefix("1…9 pick"))
    }

    @Test func aDecisionKeepsTodaysLine() {
        #expect(AskLine.text(.decision) == "y n answer · ↩ its goal · j k move · ⎋ back")
    }
}

struct NeedsYouPillTests {
    @Test func nothingWaitingIsNoPill() {
        #expect(NeedsYouPill(blocked: 0, asking: 0, approvals: 0, approvalSessions: 0).isEmpty)
    }

    @Test func askingComesFirstThenBlocked() {
        let pill = NeedsYouPill(blocked: 1, asking: 1, approvals: 0, approvalSessions: 0)
        #expect(pill.parts.map(\.kind) == [.asking, .blocked])
        #expect(pill.text() == "1 asking · 1 blocked")
        #expect(pill.text(compact: true) == "1 · 1")
        #expect(pill.label == "Needs you: 1 asking · 1 blocked")
        #expect(pill.command == "session.attention")
    }

    @Test func aSegmentWithNothingInItIsLeftOut() {
        #expect(NeedsYouPill(blocked: 0, asking: 2, approvals: 0, approvalSessions: 0).text() == "2 asking")
        #expect(NeedsYouPill(blocked: 3, asking: 0, approvals: 0, approvalSessions: 0).text() == "3 blocked")
    }

    @Test func anApprovalIsABlockedSessionNotAWordOfItsOwn() {
        let pill = NeedsYouPill(blocked: 3, asking: 0, approvals: 2, approvalSessions: 2)
        #expect(pill.text() == "3 blocked")
        #expect(!pill.text().contains("approval"))
        #expect(pill.command == "session.attention")
    }

    @Test func onlyApprovalsOpensTheApprovals() {
        let pill = NeedsYouPill(blocked: 1, asking: 0, approvals: 1, approvalSessions: 1)
        #expect(pill.text() == "1 blocked")
        #expect(pill.command == "approvals.open")
        #expect(NeedsYouPill(blocked: 1, asking: 1, approvals: 1, approvalSessions: 1).command == "session.attention")
    }
}

struct HintTypingTests {
    private let labels = HintLabels.generate(count: 5) // a s d f g

    @Test func aLabelJumpsWhateverItsCase() {
        #expect(HintTyping.type("d", typed: "", thenInsert: false, labels: labels) == .jump(
            label: "d",
            thenInsert: false
        ))
    }

    @Test func anUppercaseLabelJumpsAndTypes() {
        #expect(HintTyping.type("D", typed: "", thenInsert: false, labels: labels) == .jump(
            label: "d",
            thenInsert: true
        ))
    }

    @Test func aKeyNoLabelUsesIsHandedBackToNormal() {
        #expect(HintTyping.type("j", typed: "", thenInsert: false, labels: labels) == .passThrough)
        #expect(HintTyping.type("G", typed: "", thenInsert: false, labels: Array(labels.prefix(2))) == .passThrough)
    }

    @Test func twoLetterLabelsWaitThenJumpAndRememberTheUppercase() {
        let many = HintLabels.generate(count: 40)
        #expect(HintTyping.type("A", typed: "", thenInsert: false, labels: many) == .wait(typed: "a", thenInsert: true))
        #expect(HintTyping.type("s", typed: "a", thenInsert: true, labels: many) == .jump(
            label: "as",
            thenInsert: true
        ))
    }

    @Test func aWrongSecondLetterStaysInHint() {
        let many = HintLabels.generate(count: 40)
        #expect(HintTyping.type("!", typed: "a", thenInsert: false, labels: many) == .stay)
    }
}

struct HintMultiKeyTests {
    private let keys = ["gs", "gb", "gG", "gr", "gi"]
    private let rows = HintLabels.generate(count: 6, avoiding: ["gs", "gb", "gG", "gr", "gi"])

    private func type(_ key: String, typed: String = "") -> HintTyping.Outcome {
        HintTyping.type(key, typed: typed, thenInsert: false, labels: rows, keys: keys)
    }

    @Test func theFirstKeyOfALabelNarrowsAndStaysInHint() {
        #expect(type("g") == .wait(typed: "g", thenInsert: false))
    }

    @Test func theSecondKeyCompletesAndRuns() {
        #expect(type("b", typed: "g") == .run(keys: "gb"))
        #expect(type("G", typed: "g") == .run(keys: "gG"))
    }

    @Test func keyLabelsMatchTheCaseTheyAreBoundWith() {
        #expect(type("B", typed: "g") == .stay)
        #expect(type("g", typed: "g") == .stay)
    }

    @Test func aWrongSecondKeyStaysAndKeepsWhatWasTyped() {
        #expect(type("x", typed: "g") == .stay)
        #expect(type("!", typed: "g") == .stay)
    }

    @Test func backspaceGoesBackOneKey() {
        #expect(HintTyping.back(typed: "g") == "")
        #expect(HintTyping.back(typed: "gb") == "g")
        #expect(HintTyping.back(typed: "") == "")
    }

    @Test func aKeyNoLabelStartsStillRunsInNormal() {
        #expect(type("z") == .passThrough)
    }

    @Test func rowLabelsStepAsideForTheKeyLabels() {
        #expect(!rows.contains("g"))
        #expect(HintLabels.clash(in: rows + keys) == nil)
        let many = HintLabels.generate(count: 40, avoiding: keys)
        #expect(HintLabels.clash(in: many + keys) == nil)
        #expect(many.count == 40)
    }

    @Test func aLabelThatIsAPrefixOfAnotherIsRejected() {
        #expect(HintLabels.clash(in: ["g", "gb"]) != nil)
        #expect(HintLabels.clash(in: ["gb", "gb"]) != nil)
        #expect(HintLabels.clash(in: ["gs", "gb"]) == nil)
        #expect(HintLabels.prefixFree(["g", "gb", "gs", "gs"]) == ["gb", "gs"])
    }

    @Test func theViewKeysComeFromTheKeymapAndArePrefixFree() throws {
        let normal = try #require(Keymaps.build().keymaps[.normal])
        let labels = HintKeys.labels(in: normal)
        let byCommand = Dictionary(uniqueKeysWithValues: labels.map { ($0.command, $0.keys) })
        #expect(byCommand["view.sessions"] == "gs")
        #expect(byCommand["view.browse"] == "gb")
        #expect(byCommand["view.goals"] == "gG")
        #expect(HintLabels.clash(in: labels.map(\.keys)) == nil)
    }

    @Test func theStatusSaysWhatCanFollow() throws {
        let normal = try #require(Keymaps.build().keymaps[.normal])
        let labels = HintKeys.labels(in: normal)
        #expect(HintKeys.crumb(typed: "") == "Hint · type a key")
        #expect(HintKeys.crumb(typed: "g") == "Hint · g …")
        let line = HintKeys.follow(typed: "g", in: labels)
        #expect(line.contains("b Browse"))
        #expect(line.contains("G Goals"))
        #expect(line.hasSuffix("⌫ back · ⎋ cancel"))
        #expect(HintKeys.follow(typed: "", in: labels).isEmpty)
    }
}
