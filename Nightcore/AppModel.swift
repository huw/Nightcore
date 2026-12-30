import NightcoreCore
import Observation

/// What the screens show, reloaded from the shared state.
@MainActor
@Observable
final class AppModel {
    struct CheckResult {
        let title: String
        let message: String
    }

    static let shared = AppModel()

    private(set) var facts: Facts = StateStore.read()
    private(set) var results: [RuleResult] = ShieldEngine.results()
    var checkResult: CheckResult?
    var isShowingCheckResult = false

    func result(for id: RuleID) -> RuleResult? {
        results.first { $0.rule.id == id }
    }

    func reload() {
        facts = StateStore.read()
        results = ShieldEngine.results()
    }

    /// Reloads, and brings the shields up to date if time alone has changed a rule.
    func tick() {
        let before = results.map(\.status)
        reload()
        if results.map(\.status) != before {
            refresh(reason: "status changed in app")
        }
        BreakController.shared.sync()
    }

    func refresh(reason: String) {
        ShieldEngine.refresh(reason: reason)
        reload()
    }

    func becameActive() {
        let action = PendingAction.take()
        refresh(reason: "app active")

        switch action?.kind {
        case .startBreak:
            BreakController.shared.show()
        case .checkNow:
            Task { await checkNow(rule: action?.rule) }
        case .open, nil:
            BreakController.shared.sync()
        }

        PlaceService.shared.checkLocation()
        if action?.kind != .checkNow {
            Task { await readHealth(reason: "app active") }
        }
    }

    func readHealth(reason: String) async {
        await HealthService.shared.read(reason: reason)
        refresh(reason: reason)
    }

    private func checkNow(rule id: RuleID?) async {
        let didRead = await HealthService.shared.read(reason: "check now")
        refresh(reason: "check now")

        // "Slow the feeds" is always blocking; its shield has its own way through.
        let blocking = results.filter { $0.status == .blocking && $0.rule.id != .slowFeeds }
        var lines = blocking.map { result in
            let missing = result.conditions.filter { $0.check != .notMet }.map(\.explanation)
            return "\(result.rule.name): \(missing.joined(separator: ". "))."
        }
        if !didRead, let error = HealthService.shared.lastError {
            lines.append(error)
        }

        let asked = id.flatMap { result(for: $0) }
        let title: String
        if blocking.isEmpty {
            title = "Unlocked"
        } else if let asked, asked.status != .blocking {
            title = "\(asked.rule.name) is unlocked"
            lines.insert("Still blocking:", at: 0)
        } else {
            title = "Still blocked"
        }
        checkResult = CheckResult(title: title, message: lines.joined(separator: "\n"))
        isShowingCheckResult = true
    }
}
