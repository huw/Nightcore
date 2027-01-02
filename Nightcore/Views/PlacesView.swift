import CoreLocation
import NightcoreCore
import SwiftUI

struct PlacesView: View {
    @State private var draft: Place?
    @State private var isLocating = false
    @State private var locationFailed = false

    private var service: PlaceService { .shared }

    var body: some View {
        List {
            Section {
                ForEach(service.places) { place in
                    Button {
                        draft = place
                    } label: {
                        VStack(alignment: .leading) {
                            Text(place.name)
                            Text(describe(place))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.primary)
                }
                .onDelete { service.delete(at: $0) }
                if service.places.isEmpty {
                    Text("No places yet")
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("A rule can block only at places you choose, or only away from them. Places stay on this device.")
            }

            Section {
                Button("Add current location") {
                    Task { await addCurrentLocation() }
                }
                .disabled(isLocating || !service.canAddPlace)
                Button("Add from a map") {
                    Task { await addFromMap() }
                }
                .disabled(isLocating || !service.canAddPlace)
            } footer: {
                Text(footer)
            }
        }
        .navigationTitle("Places")
        .toolbar { EditButton() }
        .sheet(item: $draft) { place in
            PlaceEditorView(place: place)
        }
        .alert("Location unavailable", isPresented: $locationFailed) {
            Button("OK") {}
        } message: {
            Text("Allow location access in Set-up, or add the place from a map.")
        }
    }

    private var footer: String {
        if !service.canAddPlace {
            return "You can save up to \(PlaceService.maximumPlaces) places."
        }
        if service.authorization != .authorizedAlways {
            return "Location access isn't set to Always, so arriving and leaving may be missed. See Set-up."
        }
        return isLocating ? "Finding your location" : ""
    }

    private func addCurrentLocation() async {
        isLocating = true
        defer { isLocating = false }
        guard let location = await service.currentLocation() else {
            locationFailed = true
            return
        }
        draft = Place(
            name: defaultName,
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        )
    }

    private var defaultName: String {
        service.places.isEmpty ? "Home" : "Place \(service.places.count + 1)"
    }

    /// Starts where you are if that's known, or else at a saved place.
    private func addFromMap() async {
        isLocating = true
        defer { isLocating = false }
        let start = await service.currentLocation()?.coordinate
            ?? service.places.first?.coordinate
            ?? CLLocationCoordinate2D(latitude: 0, longitude: 0)
        draft = Place(name: defaultName, latitude: start.latitude, longitude: start.longitude)
    }

    private func describe(_ place: Place) -> String {
        let rules = AppModel.shared.setup.rules.filter { $0.places.contains(place.placeID) }.map(\.name)
        let radius = "\(Int(place.radius)) m radius"
        return rules.isEmpty ? "\(radius), not in any rule" : "\(radius), \(rules.joined(separator: ", "))"
    }
}

extension Rule {
    /// Every place it mentions.
    var places: Set<PlaceID> {
        clauses.reduce(into: []) { places, clause in
            if case let .atPlace(ids) = clause.condition {
                places.formUnion(ids)
            }
        }
    }

    var hasPlaces: Bool { placeClause != nil }

    private var placeClause: Int? {
        clauses.firstIndex { clause in
            if case .atPlace = clause.condition { return true }
            return false
        }
    }

    /// Adds to the rule's first place condition, or removes from all of them.
    mutating func setPlace(_ id: PlaceID, isUsed: Bool) {
        guard let first = placeClause, places.contains(id) != isUsed else {
            return
        }
        for index in clauses.indices {
            guard case var .atPlace(ids) = clauses[index].condition else {
                continue
            }
            if isUsed && index == first {
                ids.insert(id)
            } else if !isUsed {
                ids.remove(id)
            }
            clauses[index].condition = .atPlace(ids)
        }
    }
}
