import Foundation
import UserNotifications

/// The app and the shield use the same id, so there is only ever one.
enum BreakNotification {
    static let id = "breakOver"

    static func request(at date: Date) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Break over"
        content.body = "You can go back to your apps."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, date.timeIntervalSinceNow),
            repeats: false
        )
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}
