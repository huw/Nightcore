import Foundation
import ManagedSettings
import NightcoreCore

/// The shield buttons. A response of `.defer` redraws the shield, which also takes it
/// away if nothing is shielding the app any more.
class ShieldActionExtension: ShieldActionDelegate {
    override func handle(
        action: ShieldAction,
        for application: ApplicationToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        completionHandler(response(to: action, on: ShieldTarget(application: application)))
    }

    override func handle(
        action: ShieldAction,
        for webDomain: WebDomainToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        completionHandler(response(to: action, on: ShieldTarget(webDomain: webDomain)))
    }

    override func handle(
        action: ShieldAction,
        for category: ActivityCategoryToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        completionHandler(response(to: action, on: ShieldTarget(category: category)))
    }

    private func response(to action: ShieldAction, on target: ShieldTarget) -> ShieldActionResponse {
        let isPrimary: Bool
        switch action {
        case .primaryButtonPressed:
            isPrimary = true
        case .secondaryButtonPressed:
            isPrimary = false
        default:
            EventLog.write("shield action: unknown button on \(target.kind)")
            return .defer
        }
        let button = isPrimary ? "primary" : "secondary"

        ShieldEngine.refresh(reason: "shield \(button) button")
        guard let rule = ShieldEngine.rules(blocking: target).first?.rule.id else {
            EventLog.write("shield \(button) on \(target.kind): nothing blocks it now, redrawing")
            return .defer
        }
        let response = isPrimary ? primary(rule, target: target) : secondary(rule)
        EventLog.write("shield \(button) on \(target.kind) for \(rule.rawValue): \(response.logName)")
        return response
    }

    private func primary(_ rule: RuleID, target: ShieldTarget) -> ShieldActionResponse {
        switch rule {
        case .night, .focus:
            return .close
        case .morning, .earnFeeds:
            return openApp(.checkNow, rule: rule)
        case .eyes:
            // Nil means the break had already happened, and the refresh has cleared it.
            guard ShieldEngine.startBreak() != nil else {
                return .defer
            }
            return openApp(.startBreak, rule: rule)
        case .slowFeeds:
            // Redraws either way: to say when it opens, or to lift the shield.
            _ = ShieldEngine.tapVisit(target)
            return .defer
        }
    }

    private func secondary(_ rule: RuleID) -> ShieldActionResponse {
        switch rule {
        case .night, .focus, .eyes:
            return openApp(.open, rule: rule)
        case .morning, .earnFeeds, .slowFeeds:
            return .close
        }
    }

    private func openApp(_ kind: PendingAction.Kind, rule: RuleID) -> ShieldActionResponse {
        PendingAction.write(kind, rule: rule)
        return .openParentalControlsApp
    }
}

private extension ShieldActionResponse {
    var logName: String {
        switch self {
        case .none: return "none"
        case .close: return "close"
        case .defer: return "defer"
        case .openParentalControlsApp: return "open the app"
        @unknown default: return "unknown"
        }
    }
}
