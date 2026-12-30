import Foundation
import NightcoreCore

/// What a shield button wants the app to do once it has opened.
struct PendingAction: Codable {
    enum Kind: String, Codable {
        /// The break has already been started in `Facts.eyes`; show the countdown.
        case startBreak
        /// Read Health and refresh.
        case checkNow
        case open
    }

    let kind: Kind
    let rule: RuleID?
    let date: Date

    private static let key = "pendingAction"
    private static let lifetime: TimeInterval = 2 * 60

    static func write(_ kind: Kind, rule: RuleID?) {
        let action = PendingAction(kind: kind, rule: rule, date: Date())
        AppGroup.defaults.set(try? JSONEncoder().encode(action), forKey: key)
    }

    /// Removes the waiting action and returns it, unless it is stale.
    static func take(now: Date = Date()) -> PendingAction? {
        guard let data = AppGroup.defaults.data(forKey: key) else {
            return nil
        }
        AppGroup.defaults.removeObject(forKey: key)
        guard let action = try? JSONDecoder().decode(PendingAction.self, from: data) else {
            return nil
        }
        return now.timeIntervalSince(action.date) <= lifetime ? action : nil
    }
}
