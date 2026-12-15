import Foundation
import Testing

/// The Goals list rail and the three-stage wizard, as the app target's source has them (it cannot be linked here, so
/// this reads it, as `SurfaceGuardTests` does).
struct GoalsViewsGuardTests {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func theListRailIsTheSessionsPatternsOnACollapsibleRail() throws {
        let goals = try source("Sources/HeedApp/Views/GoalsView.swift")
        #expect(goals.contains("CollapsibleRail(id: \"goals\"") && goals.contains(".titleless(bar: GoalsControls())"))
        #expect(goals.contains("IconButton(\"plus\", \"New goal\""), "the + is the rail header's bordered IconButton")
        let rail = try source("Sources/HeedApp/Views/GoalsListRail.swift")
        for needle in [
            "struct GoalsFilterField", "struct GoalsControls", "GroupGapHairline(",
            "FoldSlot(", "SessionListLayout.glyphColumn", "WorkingGlyphView(", "arrowEdge: .trailing",
            "struct ConfidenceRing", "\"!\"", "struct GoalGlanceCard",
        ] {
            #expect(rail.contains(needle), "\(needle) is missing from the list rail")
        }
        // Every state has its glyph.
        for phase in [".needsYou", ".running", ".planning", ".stalled", ".failed", ".paused", ".done", ".archived"] {
            #expect(rail.contains("case \(phase)"), "\(phase) has no glyph")
        }
        // The controls are named commands, not state poked from a view.
        for command in ["goals.group", "goals.sort", "goals.show", "goals.rows"] {
            #expect(rail.contains("\"\(command)\""))
        }
    }

    @Test func theWizardHasThreeStagesAndNoneOfTheOldScreens() throws {
        let wizard = try source("Sources/HeedApp/Views/GoalWizardView.swift")
        #expect(wizard.contains("WizardPlanStage(") && wizard.contains("WizardDoneStage(")
            && wizard.contains("GettingItDoneStage("))
        #expect(wizard.contains("struct Chevron") && wizard.contains("ObjectHeader("))
        for gone in ["WizardPanelStep", "WizardCarefulStep", "WizardGoStep", "WizardSplitStep", "WizardRail("] {
            #expect(!wizard.contains(gone), "\(gone) is still in the wizard")
        }
        for file in ["WizardGoSteps"] {
            #expect(!FileManager.default
                .fileExists(atPath: root.appendingPathComponent("Sources/HeedApp/Views/\(file).swift").path))
        }
        let keys = try source("Sources/HeedCore/Keys/WizardKeys.swift")
        for gone in ["wizard.smaller", "wizard.talk", "wizard.drop", "careful.pick", "careful.details", "wizardpanel"] {
            #expect(!keys.contains(gone), "\(gone) is still a command or key")
        }
    }

    @Test func theLaunchHasItsMomentAndTheGitHubRowIsOffUntilConfirmed() throws {
        let stage = try source("Sources/HeedApp/Views/GettingItDoneStage.swift")
        #expect(stage.contains("LaunchMoment."))
        #expect(stage.contains("Track on GitHub") && stage.contains("go.start"))
        let go = try source("Sources/HeedApp/Model/AppModel+GoalGo.swift")
        #expect(go.contains("Confirmation(") && go.contains("onCancel"), "turning tracking on asks once")
        #expect(go.contains("SplitDistribution.make") && go.contains("ops.go("))
        #expect(!go.contains("runLLM") && !go.contains("wizardCalls"), "dragging a slider calls no model")
    }

    @Test func aStageIsPlayedFromTheFixturesAndEveryStageHasItsKeys() throws {
        let keys = try source("Sources/HeedCore/Keys/WizardKeys.swift")
        for scope in ["wizardplan", "wizardraw", "wizarddone", "wizardgo", "wizardinvite"] {
            #expect(keys.contains("\"\(scope)\""), "\(scope)")
        }
    }
}
