import ActivityKit
import NightcoreCore
import Observation
import SwiftUI
import UserNotifications

/// Runs the countdown for an eye break. The break itself lives in `Facts.eyes`.
@MainActor
@Observable
final class BreakController {
    static let shared = BreakController()

    var isPresented = false
    /// The countdown under way, or nil once the break is over.
    private(set) var interval: ClosedRange<Date>?

    @ObservationIgnored private var countdown: Task<Void, Never>?
    @ObservationIgnored private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    /// Call once, at launch. iOS starts the app in the background when a push starts a Live Activity.
    func observeActivities() {
        Task {
            for await data in Activity<BreakActivityAttributes>.pushToStartTokenUpdates {
                let token = data.map { String(format: "%02x", $0) }.joined()
                if PushToStart.token != token {
                    PushToStart.token = token
                    EventLog.write("BreakController: new push-to-start token")
                }
            }
        }
        Task {
            for await activity in Activity<BreakActivityAttributes>.activityUpdates {
                endWhenOver(activity)
            }
        }
    }

    /// Takes a Live Activity away at the end of its break, if iOS lets the app run that long.
    /// If not, it says the break is over until the app is next opened.
    private func endWhenOver(_ activity: Activity<BreakActivityAttributes>) {
        let application = UIApplication.shared
        var background = UIBackgroundTaskIdentifier.invalid
        background = application.beginBackgroundTask(withName: "endActivity") {
            application.endBackgroundTask(background)
            background = .invalid
        }
        Task {
            let left = activity.content.state.endsAt.timeIntervalSinceNow
            try? await Task.sleep(for: .seconds(max(0, left) + 0.5))
            await activity.end(nil, dismissalPolicy: .immediate)
            if background != .invalid {
                application.endBackgroundTask(background)
            }
        }
    }

    func show() {
        isPresented = true
        sync()
    }

    /// Starts, continues or finishes the countdown to match the stored state. Safe to call often.
    func sync() {
        // Live Activities can only be started from the foreground.
        guard UIApplication.shared.applicationState != .background else {
            return
        }
        guard let end = StateStore.read().eyes.breakEndsAt else {
            stop()
            return
        }
        if end <= Date() {
            finish()
            return
        }
        if interval?.upperBound == end {
            return
        }
        let start = end.addingTimeInterval(-AppModel.shared.settings.breakLength)
        interval = start...end
        isPresented = true
        beginBackgroundTask()
        startActivity(from: start, to: end)
        scheduleNotification(at: end)

        countdown?.cancel()
        countdown = Task {
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            if !Task.isCancelled {
                finish()
            }
        }
    }

    private func finish() {
        let settings = AppModel.shared.settings
        StateStore.update { facts in
            facts.eyes = EyesTracker.checkBreak(facts.eyes, now: Date(), settings: settings).state
        }
        AppModel.shared.refresh(reason: "break over")
        let wasCounting = interval != nil
        interval = nil
        countdown = nil
        endActivities()
        if wasCounting && UIApplication.shared.applicationState == .active {
            AccessibilityNotification.Announcement("Break over").post()
        }
    }

    /// The break is gone without this controller ending it, or there never was one.
    private func stop() {
        if let interval {
            countdown?.cancel()
            countdown = nil
            // Cleared early by something else, so the notification would now be late.
            if interval.upperBound > Date() {
                UNUserNotificationCenter.current()
                    .removePendingNotificationRequests(withIdentifiers: [BreakNotification.id])
            }
            self.interval = nil
        }
        endActivities()
    }

    private func startActivity(from start: Date, to end: Date) {
        let existing = Activity<BreakActivityAttributes>.activities
        guard ActivityAuthorizationInfo().areActivitiesEnabled,
              !existing.contains(where: { $0.content.state.ends(at: end) })
        else {
            return
        }
        let state = BreakActivityAttributes.ContentState(startedAt: start, endsAt: end)
        do {
            _ = try Activity.request(
                attributes: BreakActivityAttributes(),
                content: ActivityContent(state: state, staleDate: end),
                pushType: nil
            )
        } catch {
            EventLog.write("BreakController: Live Activity failed: \(error)")
        }
    }

    private func endActivities() {
        let activities = Activity<BreakActivityAttributes>.activities
        guard !activities.isEmpty else {
            endBackgroundTask()
            return
        }
        Task {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            // A new break may have started while these were ending.
            if interval == nil {
                endBackgroundTask()
            }
        }
    }

    /// Scheduled up front so it arrives even if iOS suspends the app. iOS doesn't show
    /// it while the app is in front.
    private func scheduleNotification(at date: Date) {
        UNUserNotificationCenter.current().add(BreakNotification.request(at: date)) { error in
            if let error {
                EventLog.write("BreakController: notification failed: \(error)")
            }
        }
    }

    private func beginBackgroundTask() {
        endBackgroundTask()
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "eyeBreak") { [weak self] in
            MainActor.assumeIsolated {
                self?.endBackgroundTask()
            }
        }
    }

    private func endBackgroundTask() {
        if backgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
    }
}
