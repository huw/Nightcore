import DeviceActivity
import Foundation

/// Every callback can be early, late, repeated or missing, so each one only says
/// "look again": the refresh works out what is true from stored facts and the clock.
class MonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        guard Scheduler.isRealStart(activity, now: Date()) else {
            return
        }
        EventLog.write("intervalDidStart \(activity.rawValue)")
        ShieldEngine.refresh(reason: "\(activity.rawValue) started")
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard Scheduler.isRealEnd(activity, now: Date()) else {
            return
        }
        EventLog.write("intervalDidEnd \(activity.rawValue)")
        Scheduler.activityEnded(activity, now: Date())
        ShieldEngine.refresh(reason: "\(activity.rawValue) ended")
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        EventLog.write("eventDidReachThreshold \(event.rawValue) of \(activity.rawValue)")
        guard
            Scheduler.isCurrentEyes(activity),
            event.rawValue.hasPrefix("tick"),
            let minutes = Int(event.rawValue.dropFirst("tick".count))
        else {
            EventLog.write("not from the current counter, ignored")
            return
        }
        ShieldEngine.eyesTick(use: TimeInterval(minutes * 60))
    }
}
