import AppIntents
import NightcoreCore

struct EndVisitIntent: AppIntent {
    static let title: LocalizedStringResource = "End visit"
    static let description = IntentDescription(
        "Ends visits in progress. Use it in a Shortcuts automation for when an app is closed."
    )

    @MainActor
    func perform() async throws -> some IntentResult {
        ShieldEngine.endVisits()
        // The refresh is on a queue, and iOS may suspend the app once this returns.
        await AppModel.shared.refreshAndWait(reason: "shortcut")
        AppModel.shared.reload()
        return .result()
    }
}

enum RuleChoice: String, AppEnum {
    case eyes, night, morning, earnFeeds, focus, focusMode, slowFeeds

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Rule"
    static let caseDisplayRepresentations: [RuleChoice: DisplayRepresentation] = [
        .eyes: "Eyes",
        .night: "Night",
        .morning: "Morning",
        .earnFeeds: "Earn the feeds",
        .focus: "Focus",
        .focusMode: "Focus mode",
        .slowFeeds: "Slow the feeds",
    ]

    var ruleID: RuleID {
        switch self {
        case .eyes: return .eyes
        case .night: return .night
        case .morning: return .morning
        case .earnFeeds: return .earnFeeds
        case .focus: return .focus
        case .focusMode: return .focusMode
        case .slowFeeds: return .slowFeeds
        }
    }
}

struct PauseRuleIntent: AppIntent {
    static let title: LocalizedStringResource = "Turn off a rule for 1 hour"
    static let description = IntentDescription("The rule turns itself back on after an hour.")

    @Parameter(title: "Rule")
    var rule: RuleChoice

    static var parameterSummary: some ParameterSummary {
        Summary("Turn off \(\.$rule) for 1 hour")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        ShieldEngine.pause(rule.ruleID)
        // The refresh is on a queue, and iOS may suspend the app once this returns.
        await AppModel.shared.refreshAndWait(reason: "shortcut")
        AppModel.shared.reload()
        return .result()
    }
}

/// Added to a Focus in the Settings app. iOS runs it when that Focus turns on, and again with
/// the default values when it turns off, so the default has to mean "don't block".
struct FocusModeFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Block apps"
    static let description = IntentDescription("Blocks the apps picked for Nightcore's Focus mode rule.")

    @Parameter(title: "Block apps", default: false)
    var blocksApps: Bool

    var displayRepresentation: DisplayRepresentation {
        blocksApps ? "Blocks the Focus mode apps" : "Doesn't block apps"
    }

    /// Offers the filter with blocking already on.
    static func suggestedFocusFilters(for context: FocusFilterSuggestionContext) async -> [FocusModeFilter] {
        var filter = FocusModeFilter()
        filter.blocksApps = true
        return [filter]
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        EventLog.write("Focus filter: block apps \(blocksApps ? "on" : "off")")
        _ = ShieldEngine.setFocusMode(blocksApps)
        // The refresh is on a queue, and iOS may suspend the app once this returns.
        await AppModel.shared.refreshAndWait(reason: "Focus changed")
        return .result()
    }

    /// Catches a change that iOS didn't report. Returns whether there was one.
    static func readCurrent() async -> Bool {
        let isOn: Bool
        do {
            isOn = try await current.blocksApps
        } catch SetFocusFilterIntentError.notFound {
            isOn = false
        } catch {
            EventLog.write("Focus filter: can't read the current one: \(error)")
            return false
        }
        let changed = ShieldEngine.setFocusMode(isOn)
        if changed {
            EventLog.write("Focus filter: was out of date, block apps is \(isOn ? "on" : "off")")
        }
        return changed
    }
}

struct NightcoreShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: EndVisitIntent(),
            phrases: ["End visit in \(.applicationName)"],
            shortTitle: "End visit",
            systemImageName: "xmark.circle"
        )
        AppShortcut(
            intent: PauseRuleIntent(),
            phrases: [
                "Turn off a rule in \(.applicationName)",
                "Turn off \(\.$rule) in \(.applicationName)",
            ],
            shortTitle: "Turn off a rule",
            systemImageName: "pause.circle"
        )
    }
}
