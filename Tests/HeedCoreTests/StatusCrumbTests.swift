import Testing

@testable import HeedCore

@Suite struct StatusCrumbTests {
    private func crumb(
        main: Bool = false, recorded: String? = "fix/loop", current: String? = "fix/loop", host: String? = nil
    ) -> StatusCrumb {
        StatusCrumb.make(
            host: host, repo: "curb", worktreePath: "/Users/me/code/wt/curb/fix-loop", isMain: main,
            recordedBranch: recorded, currentBranch: current, head: "a1b2c3d4e5f6", pr: 44
        )
    }

    @Test func theBranchSegmentIsLeftOutWhileTheWorktreeIsOnTheBranchItWasMadeFor() {
        let crumb = crumb()
        #expect(crumb.branch == nil)
        #expect(crumb.folder == "fix-loop" && crumb.repo == "curb" && crumb.pr == 44)
    }

    @Test func theBranchSegmentAppearsWhenTheWorktreeMovedToAnotherBranch() {
        #expect(crumb(current: "other").branch == "other")
    }

    @Test func theMainCheckoutHasNoFolderAndAlwaysNamesItsBranch() {
        let main = crumb(main: true, recorded: "main", current: "main")
        #expect(main.folder == nil && main.branch == "main")
    }

    @Test func aDetachedHeadShowsTheCommit() {
        let detached = crumb(current: nil)
        #expect(detached.detached && detached.branch == "a1b2c3d")
    }

    @Test func theHostIsAPrefix() {
        #expect(crumb(host: "mac").host == "mac")
    }
}

@Suite struct StatusSyncTests {
    @Test func theToneIsTheMostUrgentThing() {
        #expect(StatusSync().tone == .quiet)
        #expect(StatusSync(ahead: 2).tone == .ahead)
        #expect(StatusSync(behind: 3).tone == .behind)
        #expect(StatusSync(ahead: 2, behind: 3).tone == .behind)
        #expect(StatusSync(changedFiles: 3).tone == .dirty)
        #expect(StatusSync(ahead: 2, changedFiles: 3).tone == .ahead)
        #expect(StatusSync(hasUpstream: false).tone == .noUpstream)
        #expect(StatusSync(changedFiles: 3, hasUpstream: false).tone == .noUpstream)
    }

    @Test func theDotIsUncommittedChangesAndNothingElse() {
        #expect(StatusSync(changedFiles: 1).showsDot)
        #expect(!StatusSync(ahead: 4, behind: 4).showsDot)
    }

    @Test func theCardNamesTheNumbers() {
        #expect(StatusSync(ahead: 2, changedFiles: 3).card == "ahead 2, behind 0, 3 files changed")
        #expect(StatusSync(changedFiles: 1).card == "ahead 0, behind 0, 1 file changed")
        #expect(StatusSync(hasUpstream: false).card == "no upstream, 0 files changed")
    }
}

@Suite struct StatusStepperTests {
    @Test func jAndKAreKeycapsInNormalAndChevronsEverywhereElse() {
        #expect(StatusStepper.usesKeycaps(.normal))
        for mode in [Mode.insert, .visual, .command, .hint] {
            #expect(!StatusStepper.usesKeycaps(mode))
        }
    }

    @Test func theTextShortensToASlash() {
        let stepper = StatusStepper(number: 3, count: 14)
        #expect(stepper.text(short: false) == "3 of 14" && stepper.text(short: true) == "3/14")
    }
}

@Suite struct WorktreeSyncCursorTests {
    @Test func theSyncButtonOpensTheMenuOnUpdateOrPushWhicheverCanRun() {
        let behind = WorktreeMenu.entries(ahead: 0, behind: 2, hasUpstream: true, isBranchOwn: true, base: nil)
        #expect(behind[WorktreeMenu.syncCursor(behind)].command == "worktree.update")
        let ahead = WorktreeMenu.entries(ahead: 2, behind: 0, hasUpstream: true, isBranchOwn: true, base: nil)
        #expect(ahead[WorktreeMenu.syncCursor(ahead)].command == "worktree.push")
        let nothing = WorktreeMenu.entries(ahead: 0, behind: 0, hasUpstream: true, isBranchOwn: true, base: nil)
        #expect(WorktreeMenu.syncCursor(nothing) == 0)
    }
}
