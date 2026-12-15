import Foundation
import Testing

@testable import HeedCore

/// Which settings heed may nudge about. A nudge is a card or a pill in front of you unasked, so it is only for a
/// setting that is off by default, takes an explicit turn-on and adds a lot (`SettingTraits.nudgeable`). The entries
/// carry that as tags; these tests fail when one that is not tagged is nudged, or a tag says more than the entry is.
struct NudgeTraitsTests {
    /// The gaps a nudge or the pill lists, for a config with nothing set and, as the worst case, for each entry
    /// alone at its default with nothing chosen and no zmx.
    private var nudged: [SettingsGap] {
        NudgePolicy.highImpactGaps(in: .default, chosen: ChosenSettings(), facts: GapFacts(zmxWorks: false))
            + NudgePolicy.highImpactGaps(in: .default, chosen: ChosenSettings(), facts: GapFacts(zmxWorks: true))
    }

    @Test func noUntaggedEntryIsNudged() {
        let untagged = nudged.filter { !$0.entry.isNudgeable }.map(\.id)
        #expect(untagged.isEmpty, "nudged without being tagged off by default, a turn-on and high value: \(untagged)")
    }

    @Test func aNudgeIsNeverBuiltFromImpactAlone() throws {
        // The app's list is `NudgePolicy.highImpactGaps`; a second place that filters gaps by impact would nudge
        // about settings the tags kept out.
        let model = try source("Sources/HeedApp/Model/AppModel+Nudges.swift")
        #expect(model.contains("NudgePolicy.highImpactGaps(in: config"))
        #expect(!model.contains("impact == .high"))
        let views = try source("Sources/HeedApp/Views/NudgeViews.swift")
        #expect(!views.contains("impact"))
    }

    @Test func highImpactAloneDoesNotNudge() {
        let highButUntagged = SettingsCatalog.entries.filter { $0.impact == .high && !$0.isNudgeable }.map(\.id)
        // On by default, or something heed's own default handles: they stay Configure…'s.
        #expect(highButUntagged.contains("notifications.enabled"))
        #expect(highButUntagged.contains("sessions.persist"))
        #expect(!nudged.map(\.id).contains("notifications.enabled"))
        #expect(!nudged.map(\.id).contains("sessions.persist"))
    }

    @Test func aTagSaysOnlyWhatTheEntryIs() {
        let tagged = SettingsCatalog.entries.filter { !$0.traits.isEmpty }
        #expect(!tagged.isEmpty)
        for entry in tagged {
            // Partial tags are meaningless: a setting is nudgeable or it carries none.
            #expect(entry.isNudgeable, "\(entry.id) carries some of the nudge traits but not all three")
            #expect(entry.scope == .global, "\(entry.id): a nudge reaches only global settings")
            #expect(entry.impact == .high, "\(entry.id) is tagged high value but its impact is \(entry.impact)")
            #expect(entry.level == .basic, "\(entry.id): an advanced setting is not one to nudge about")
            // Off by default: unset, or a plain off.
            let off = entry.defaultValue
            #expect(
                off == nil || off == .bool(false),
                "\(entry.id) is tagged off by default but defaults to \(String(describing: off))"
            )
        }
    }

    @Test func aNudgedSettingCanBeActedOnFromTheCard() {
        // Its card's main button does the change (a setup, a switch turned on); Open in Settings is only the way out
        // when an agent is missing, never the main button of a card that could do more.
        for gap in nudged {
            #expect(
                gap.primary(canSetUp: true) != .openInSettings,
                "\(gap.id) is nudged with nothing to do on the card"
            )
        }
        let model = SettingsCatalog.gaps(in: .default, chosen: ChosenSettings(), facts: GapFacts())
            .first { $0.id == "llm.agent" }
        #expect(model?.primary(canSetUp: true) == .setUpModelCalls)
        #expect(model?.primary(canSetUp: false) == .openInSettings)
    }

    private func source(_ path: String) throws -> String {
        var url = URL(fileURLWithPath: #filePath)
        while !FileManager.default.fileExists(atPath: url.appendingPathComponent("Package.swift").path) {
            url = url.deletingLastPathComponent()
        }
        return try String(contentsOf: url.appendingPathComponent(path), encoding: .utf8)
    }
}
