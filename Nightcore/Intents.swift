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
    case eyes, night, morning, earnFeeds, focus, slowFeeds

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Rule"
    static let caseDisplayRepresentations: [RuleChoice: DisplayRepresentation] = [
        .eyes: "Eyes",
        .night: "Night",
        .morning: "Morning",
        .earnFeeds: "Earn the feeds",
        .focus: "Focus",
        .slowFeeds: "Slow the feeds",
    ]

    var ruleID: RuleID {
        switch self {
        case .eyes: return .eyes
        case .night: return .night
        case .morning: return .morning
        case .earnFeeds: return .earnFeeds
        case .focus: return .focus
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
