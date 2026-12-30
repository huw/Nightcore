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
                            Text("\(place.kind.name) · \(Int(place.radius)) m radius")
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
                Text("Night only blocks at night places, and Focus only at focus places. Places stay on this device.")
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
            longitude: location.coordinate.longitude,
            kind: defaultKind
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
        draft = Place(name: defaultName, latitude: start.latitude, longitude: start.longitude, kind: defaultKind)
    }

    /// Home comes first, so later places are more likely to be for focus.
    private var defaultKind: PlaceKind {
        service.places.isEmpty ? .night : .focus
    }
}
