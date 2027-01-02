import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Also runs when HealthKit or Core Location launches the app in the background, so the
    /// observers have to be registered here rather than by a view.
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        EventLog.write("app launched, \(application.applicationState == .background ? "background" : "foreground")")
        SetupStore.createIfMissing(
            nightPlaces: PlaceService.shared.placeIDs(for: .night),
            focusPlaces: PlaceService.shared.placeIDs(for: .focus)
        )
        NightcoreShortcuts.updateAppShortcutParameters()
        HealthService.shared.startObserving()
        BreakController.shared.observeActivities()
        PlaceService.shared.start()
        ShieldEngine.refresh(reason: "app launch")
        return true
    }
}
