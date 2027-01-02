import ActivityKit
import Foundation
import ManagedSettings
import NightcoreCore
import UserNotifications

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

        guard SetupStore.read() != nil else {
            EventLog.write("shield \(button): no rules yet, opening the app to make them")
            return isPrimary ? .openParentalControlsApp : .close
        }
        ShieldEngine.refresh(reason: "shield \(button) button")
        guard let rule = ShieldEngine.rules(blocking: target).first?.rule else {
            EventLog.write("shield \(button) on \(target.kind): nothing blocks it now, redrawing")
            return .defer
        }
        let response = isPrimary ? primary(rule, target: target) : .close
        EventLog.write("shield \(button) on \(target.kind) for \(rule.id): \(response.logName)")
        return response
    }

    /// Matches the button that `ShieldText` gives the rule.
    private func primary(_ rule: Rule, target: ShieldTarget) -> ShieldActionResponse {
        if let limit = rule.useLimit {
            // Nil means the break had already happened, and the refresh has cleared it.
            guard let end = ShieldEngine.startBreak() else {
                return .defer
            }
            openShield(at: end, after: "break")
            let start = end.addingTimeInterval(-limit.breakLength)
            return startActivity(from: start, to: end) ? .defer : openApp(.startBreak, rule: rule.id)
        }
        if rule.isVisitable {
            // Redraws either way: to say when it opens, or to lift the shield.
            if let opens = ShieldEngine.tapVisit(target) {
                openShield(at: opens, after: "wait")
            }
            return .defer
        }
        return rule.usesHealth ? openApp(.checkNow, rule: rule.id) : .close
    }

    /// Asks iOS to keep this process running until `date`, then updates the shields. It may
    /// stop us sooner, so the same moment is also scheduled with `DeviceActivityCenter`.
    private func openShield(at date: Date, after name: String) {
        guard date > Date() else {
            return
        }
        let stop = DispatchSemaphore(value: 0)
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Open the shield after a \(name)") { isExpired in
            // Called a second time, on another thread, if time runs out.
            if isExpired {
                EventLog.write("shield: iOS ended the \(name) \(Int(date.timeIntervalSinceNow.rounded(.up)))s early")
                stop.signal()
                return
            }
            // A moment late, so that the clock is certainly past it.
            if stop.wait(timeout: .now() + date.timeIntervalSinceNow + 0.1) == .timedOut {
                ShieldEngine.refresh(reason: "\(name) over, from the shield")
            }
        }
    }

    /// Apple says only the app can start a Live Activity. If iOS refuses, Apple's push service is asked to,
    /// and if that fails too, the app is opened to do it.
    private func startActivity(from start: Date, to end: Date) -> Bool {
        if Activity<BreakActivityAttributes>.activities.contains(where: { $0.content.state.ends(at: end) }) {
            return true
        }
        let state = BreakActivityAttributes.ContentState(startedAt: start, endsAt: end)
        do {
            _ = try Activity.request(
                attributes: BreakActivityAttributes(),
                content: ActivityContent(state: state, staleDate: end),
                pushType: nil
            )
        } catch {
            EventLog.write("shield: Live Activity refused: \(error)")
            guard PushToStart.startBreak(from: start, to: end) else {
                return false
            }
        }
        EventLog.write("shield: Live Activity started")
        UNUserNotificationCenter.current().add(BreakNotification.request(at: end))
        return true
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
