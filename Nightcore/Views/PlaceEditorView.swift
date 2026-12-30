import MapKit
import NightcoreCore
import SwiftUI

struct PlaceEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var place: Place
    @State private var position: MapCameraPosition

    init(place: Place) {
        _place = State(initialValue: place)
        // Always a fixed region. An automatic position frames the circle, which follows the
        // map, so the two would chase each other.
        if place.latitude == 0 && place.longitude == 0 {
            let region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 20, longitude: 0),
                span: MKCoordinateSpan(latitudeDelta: 90, longitudeDelta: 90)
            )
            _position = State(initialValue: .region(region))
        } else {
            let region = MKCoordinateRegion(
                center: place.coordinate,
                latitudinalMeters: place.radius * 5,
                longitudinalMeters: place.radius * 5
            )
            _position = State(initialValue: .region(region))
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Map(position: $position) {
                    UserAnnotation()
                    MapCircle(center: place.coordinate, radius: place.radius)
                        .foregroundStyle(.tint.opacity(0.2))
                        .stroke(.tint, lineWidth: 2)
                }
                .onMapCameraChange(frequency: .continuous) { context in
                    place.latitude = context.region.center.latitude
                    place.longitude = context.region.center.longitude
                }
                .overlay {
                    Image(systemName: "plus")
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
                .accessibilityLabel("Map. The place is at the centre.")

                Form {
                    Section {
                        TextField("Name", text: $place.name)
                        Stepper(
                            "Radius: \(Int(place.radius)) m",
                            value: $place.radius,
                            in: 100...1000,
                            step: 50
                        )
                    } footer: {
                        Text("Move the map to put the place at the centre.")
                    }
                    Section {
                        Picker("Used for", selection: $place.kind) {
                            ForEach(PlaceKind.allCases, id: \.self) { kind in
                                Text(kind.name).tag(kind)
                            }
                        }
                        .pickerStyle(.segmented)
                    } footer: {
                        Text(place.kind.explanation)
                    }
                }
            }
            .navigationTitle("Place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        PlaceService.shared.save(place)
                        dismiss()
                    }
                    .disabled(isIncomplete)
                }
            }
        }
    }

    private var isIncomplete: Bool {
        place.name.trimmingCharacters(in: .whitespaces).isEmpty || (place.latitude == 0 && place.longitude == 0)
    }
}
