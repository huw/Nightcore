import CoreLocation
import NightcoreCore

struct Place: Codable, Identifiable, Hashable {
    static let defaultRadius: Double = 150

    var id = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    var radius = Place.defaultRadius
    /// What it was for when rules were fixed. Only used to make the starting rules.
    var kind: Kind?

    enum Kind: String, Codable {
        case night, focus
    }

    var placeID: PlaceID { id.uuidString }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var location: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }
}
