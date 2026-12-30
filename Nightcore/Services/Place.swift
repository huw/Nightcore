import CoreLocation

struct Place: Codable, Identifiable, Hashable {
    static let defaultRadius: Double = 150

    var id = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    var radius = Place.defaultRadius

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var location: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }
}
