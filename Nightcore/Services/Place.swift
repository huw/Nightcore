import CoreLocation
import NightcoreCore

struct Place: Codable, Identifiable, Hashable {
    static let defaultRadius: Double = 150

    var id = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    var radius = Place.defaultRadius
    var kind = PlaceKind.night

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var location: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }
}

extension Place {
    /// Places saved before there were kinds were all night places.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decode(UUID.self, forKey: .id),
            name: try values.decode(String.self, forKey: .name),
            latitude: try values.decode(Double.self, forKey: .latitude),
            longitude: try values.decode(Double.self, forKey: .longitude),
            radius: try values.decode(Double.self, forKey: .radius),
            kind: try values.decodeIfPresent(PlaceKind.self, forKey: .kind) ?? .night
        )
    }
}

extension PlaceKind {
    var name: String {
        switch self {
        case .night: return "Night"
        case .focus: return "Focus"
        }
    }

    var explanation: String {
        switch self {
        case .night: return "The Night rule works here. For home, or anywhere you sleep."
        case .focus: return "The Focus rule works here, at any time of day. For a library or office."
        }
    }
}
