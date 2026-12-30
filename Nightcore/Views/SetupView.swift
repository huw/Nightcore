import ActivityKit
import FamilyControls
import NightcoreCore
import SwiftUI
import UserNotifications

struct SetupView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var screenTime = AuthorizationCenter.shared.authorizationStatus
    @State private var screenTimeError: String?
    @State private var needsHealthRequest = true
    @State private var notifications = UNAuthorizationStatus.notDetermined

    private var health: HealthService { .shared }
    private var places: PlaceService { .shared }

    var body: some View {
        List {
            screenTimeSection
            healthSection
            locationSection
            notificationSection
        }
        .navigationTitle("Set-up")
        .task(id: scenePhase) { await readStatuses() }
    }

    private var screenTimeSection: some View {
        Section {
            switch screenTime {
            case .notDetermined:
                status("Not asked yet", isDone: false)
                Button("Allow Screen Time access") { Task { await requestScreenTime() } }
            case .denied:
                status("Not allowed", isDone: false)
                Button("Try again") { Task { await requestScreenTime() } }
            default:
                status("Allowed", isDone: true)
                Button("Refresh shields") { AppModel.shared.refresh(reason: "set-up") }
            }
        } header: {
            Text("Screen Time")
        } footer: {
            Text(
                screenTimeError ?? """
                Needed to block apps. Each rule also stays off until you have confirmed its app list, \
                which you do from the rule's screen.
                """
            )
        }
    }

    private var healthSection: some View {
        Section {
            if !health.isAvailable {
                status("Not available on this device", isDone: false)
            } else if needsHealthRequest {
                status("Not asked yet", isDone: false)
                Button("Allow Health access") {
                    Task {
                        await health.requestAccess()
                        await readStatuses()
                        AppModel.shared.refresh(reason: "health access")
                    }
                }
            } else {
                status("Asked", isDone: true)
                LabeledContent("Woke", value: wakingText)
                LabeledContent("Daylight", value: minutes(AppModel.shared.facts.daylight))
                LabeledContent("Workouts", value: minutes(AppModel.shared.facts.workout))
                LabeledContent("Meditation", value: minutes(AppModel.shared.facts.meditation))
                Button("Read Health again") {
                    Task { await AppModel.shared.readHealth(reason: "set-up") }
                }
            }
        } header: {
            Text("Health")
        } footer: {
            Text(healthFooter)
        }
    }

    private var locationSection: some View {
        Section {
            status(locationWords, isDone: places.authorization == .authorizedAlways && places.isPrecise)
            if places.authorization != .authorizedAlways || !places.isPrecise {
                Button(places.canAskForPermission ? "Allow location access" : "Open Settings") {
                    places.requestPermission()
                }
            } else {
                Button("Check location now") { places.checkLocation() }
            }
        } header: {
            Text("Location")
        } footer: {
            Text(places.lastError ?? "Set to Always, with Precise Location on, so arriving and leaving are noticed.")
        }
    }

    private var notificationSection: some View {
        Section {
            switch notifications {
            case .notDetermined:
                status("Not asked yet", isDone: false)
                Button("Allow notifications") { Task { await requestNotifications() } }
            case .denied:
                status("Not allowed", isDone: false)
                Button("Open Settings") { openSettings(UIApplication.openNotificationSettingsURLString) }
            default:
                status("Allowed", isDone: true)
                Button("Open Settings") { openSettings(UIApplication.openNotificationSettingsURLString) }
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text(
                ActivityAuthorizationInfo().areActivitiesEnabled
                    ? "Used to tell you a break is over when Nightcore isn't in front."
                    : "Used to tell you a break is over. Live Activities are off, so there is no countdown outside."
            )
        }
    }

    private func status(_ text: String, isDone: Bool) -> some View {
        Label(text, systemImage: isDone ? "checkmark.circle.fill" : "exclamationmark.circle")
    }

    private var healthFooter: String {
        let explanation = """
        Health doesn't tell apps whether reading was refused, so check these values against the Health app. \
        To change access, go to Settings, Privacy & Security, Health, Nightcore.
        """
        return health.lastError.map { "\($0)\n\n\(explanation)" } ?? explanation
    }

    private var wakingText: String {
        guard let waking = AppModel.shared.facts.recordedWaking else {
            return "No sleep data"
        }
        return waking.formatted(.dateTime.weekday().hour().minute())
    }

    private func minutes(_ interval: TimeInterval?) -> String {
        interval.map { NightcoreFormat.duration($0) } ?? "Not read"
    }

    private var locationWords: String {
        switch places.authorization {
        case .notDetermined: return "Not asked yet"
        case .authorizedAlways: return places.isPrecise ? "Always" : "Always, but not precise"
        case .authorizedWhenInUse: return "Only while using the app"
        default: return "Not allowed"
        }
    }

    private func readStatuses() async {
        screenTime = AuthorizationCenter.shared.authorizationStatus
        needsHealthRequest = await health.needsRequest()
        notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func requestScreenTime() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            screenTimeError = nil
        } catch {
            screenTimeError = "Screen Time access failed: \(error.localizedDescription)"
            EventLog.write("SetupView: Screen Time request failed: \(error)")
        }
        screenTime = AuthorizationCenter.shared.authorizationStatus
        AppModel.shared.refresh(reason: "Screen Time access")
    }

    private func requestNotifications() async {
        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            EventLog.write("SetupView: notification request failed: \(error)")
        }
        await readStatuses()
    }

    private func openSettings(_ string: String) {
        if let url = URL(string: string) {
            UIApplication.shared.open(url)
        }
    }
}
