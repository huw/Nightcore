import CoreLocation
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
                            Text("\(Int(place.radius)) m radius")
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
                Text("The Night rule only blocks at a saved place. Places stay on this device.")
            }

            Section {
                Button("Add current location") {
                    Task { await addCurrentLocation() }
                }
                .disabled(isLocating || !service.canAddPlace)
                Button("Add from a map") {
                    draft = mapDraft()
                }
                .disabled(!service.canAddPlace)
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

    private func mapDraft() -> Place {
        let start = service.places.first?.coordinate ?? CLLocationCoordinate2D(latitude: 0, longitude: 0)
        return Place(name: defaultName, latitude: start.latitude, longitude: start.longitude)
    }
}
