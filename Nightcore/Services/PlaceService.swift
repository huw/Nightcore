import CoreLocation
import NightcoreCore
import Observation
import SwiftUI

/// Keeps the place facts up to date.
@MainActor
@Observable
final class PlaceService: NSObject {
    static let shared = PlaceService()
    static let maximumPlaces = 20

    private(set) var places: [Place] = []
    private(set) var authorization = CLAuthorizationStatus.notDetermined
    private(set) var isPrecise = true
    private(set) var lastError: String?

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var monitorTask: Task<CLMonitor, Never>?
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    @ObservationIgnored private var serviceSession: CLServiceSession?
    @ObservationIgnored private var waiting: [CheckedContinuation<CLLocation?, Never>] = []

    private static let placesKey = "places"
    private static let askedAlwaysKey = "askedForAlwaysLocation"

    override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: Self.placesKey) {
            places = (try? JSONDecoder().decode([Place].self, from: data)) ?? []
        }
    }

    var canAddPlace: Bool { places.count < Self.maximumPlaces }

    private var isAuthorized: Bool {
        authorization == .authorizedAlways || authorization == .authorizedWhenInUse
    }

    func start() {
        guard monitorTask == nil else {
            return
        }
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        readAuthorization()

        // There can only be one monitor per name, so it is made once and shared.
        let task = Task { await CLMonitor("nightcore") }
        monitorTask = task
        syncConditions()
        Task {
            let monitor = await task.value
            await readMonitor()
            do {
                for try await event in await monitor.events {
                    handle(event)
                }
            } catch {
                EventLog.write("PlaceService: monitor events stopped: \(error)")
            }
        }
        record { _ in nil }
    }

    /// Adds the place, or replaces the one with the same id.
    func save(_ place: Place) {
        if let index = places.firstIndex(where: { $0.id == place.id }) {
            places[index] = place
        } else if canAddPlace {
            places.append(place)
        }
        placesChanged()
    }

    /// Where the starting rules apply. Places saved before there were kinds were all night places.
    func placeIDs(for kind: Place.Kind) -> Set<PlaceID> {
        Set(places.filter { ($0.kind ?? .night) == kind }.map(\.placeID))
    }

    func delete(at offsets: IndexSet) {
        places.remove(atOffsets: offsets)
        placesChanged()
    }

    func checkLocation() {
        readAuthorization()
        if isAuthorized && !places.isEmpty {
            manager.requestLocation()
        }
    }

    func currentLocation() async -> CLLocation? {
        guard isAuthorized else {
            return nil
        }
        return await withCheckedContinuation { continuation in
            waiting.append(continuation)
            manager.requestLocation()
        }
    }

    /// iOS asks for "Always" only once, after "While Using". After that only Settings can change it.
    var canAskForPermission: Bool {
        switch authorization {
        case .notDetermined: return true
        case .authorizedWhenInUse: return !UserDefaults.standard.bool(forKey: Self.askedAlwaysKey)
        default: return false
        }
    }

    func requestPermission() {
        if authorization == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if canAskForPermission {
            requestAlways()
        } else if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    private func requestAlways() {
        UserDefaults.standard.set(true, forKey: Self.askedAlwaysKey)
        manager.requestAlwaysAuthorization()
    }

    private func readAuthorization() {
        authorization = manager.authorizationStatus
        isPrecise = manager.accuracyAuthorization == .fullAccuracy
        // Creating a session asks for permission if there is none, so only once it's granted.
        if authorization == .authorizedAlways, serviceSession == nil {
            serviceSession = CLServiceSession(authorization: .always)
        }
    }

    private func authorizationChanged() {
        let before = authorization
        readAuthorization()
        if before == .notDetermined && authorization == .authorizedWhenInUse {
            requestAlways()
        }
        if before != authorization {
            EventLog.write("PlaceService: authorisation \(authorization.rawValue)")
            syncConditions()
            checkLocation()
        }
    }

    private func placesChanged() {
        UserDefaults.standard.set(try? JSONEncoder().encode(places), forKey: Self.placesKey)
        record { _ in nil }
        syncConditions()
        checkLocation()
    }

    /// Makes the monitored conditions match the saved places.
    private func syncConditions() {
        guard let monitorTask else {
            return
        }
        let previous = syncTask
        syncTask = Task {
            await previous?.value
            let monitor = await monitorTask.value
            let wanted = places
            let names = Set(wanted.map(\.id.uuidString))
            for identifier in await monitor.identifiers where !names.contains(identifier) {
                await monitor.remove(identifier)
            }
            for place in wanted {
                let identifier = place.id.uuidString
                let existing = await monitor.record(for: identifier)?.condition
                if let circle = existing as? CLMonitor.CircularGeographicCondition,
                   circle.center.latitude == place.latitude,
                   circle.center.longitude == place.longitude,
                   circle.radius == place.radius {
                    continue
                }
                await monitor.remove(identifier)
                let condition = CLMonitor.CircularGeographicCondition(center: place.coordinate, radius: place.radius)
                await monitor.add(condition, identifier: identifier)
            }
        }
    }

    /// Uses the event's own state, because the monitor's record can still hold the one before.
    private func handle(_ event: CLMonitor.Event) {
        let isInside = Self.isInside(event.state)
        let number = places.firstIndex { $0.placeID == event.identifier }.map { "\($0 + 1)" } ?? "unknown"
        let words = isInside.map { $0 ? "inside" : "outside" } ?? "can't tell (\(event.state.rawValue))"
        EventLog.write("PlaceService: place \(number), \(words)")
        record { $0.placeID == event.identifier ? isInside : nil }
        if isInside == nil {
            checkLocation()
        }
    }

    private static func isInside(_ state: CLMonitor.Event.State?) -> Bool? {
        switch state {
        case .satisfied: return true
        case .unsatisfied: return false
        default: return nil
        }
    }

    private func readMonitor() async {
        guard let monitor = await monitorTask?.value, isAuthorized, !places.isEmpty else {
            return
        }
        let current = places
        var states: [UUID: CLMonitor.Event.State] = [:]
        for place in current {
            states[place.id] = await monitor.record(for: place.id.uuidString)?.lastEvent.state
        }
        record { Self.isInside(states[$0.id]) }
    }

    private func evaluate(_ location: CLLocation) {
        guard location.horizontalAccuracy >= 0 else {
            return
        }
        record { place in
            let distance = location.distance(from: place.location)
            if distance <= place.radius {
                return true
            }
            // Otherwise the fix may be too rough to say.
            return distance - location.horizontalAccuracy > place.radius ? false : nil
        }
    }

    /// `isInside` returns nil when it can't tell. Then the last answer stands.
    private func record(isInside: (Place) -> Bool?) {
        let answers = places.map { (place: $0, isInside: isInside($0)) }
        let before = StateStore.read().places
        let after = StateStore.update { facts in
            let known = Dictionary(facts.places.map { ($0.id, $0.isInside) }) { first, _ in first }
            facts.places = answers.map { answer in
                let id = answer.place.placeID
                return PlaceFact(id: id, name: answer.place.name, isInside: answer.isInside ?? known[id].flatMap { $0 })
            }
            if answers.contains(where: { $0.isInside != nil }) {
                facts.placeReadAt = Date()
            }
        }.places
        if before != after {
            AppModel.shared.refresh(reason: "place changed")
        }
    }

    private func finishRequests(with location: CLLocation?) {
        let continuations = waiting
        waiting = []
        continuations.forEach { $0.resume(returning: location) }
    }
}

extension PlaceService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in authorizationChanged() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let location = locations.last
        Task { @MainActor in
            lastError = nil
            if let location {
                evaluate(location)
            }
            finishRequests(with: location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            lastError = "Your location couldn't be read: \(error.localizedDescription)"
            EventLog.write("PlaceService: location failed: \(error)")
            finishRequests(with: nil)
        }
    }
}
