import Foundation

// Wire types of the backend API (docs/agents/api.md). APIClient converts snake_case JSON keys to camelCase.
// The Store maps them to the UI's domain models (Domain/DomainModels.swift) in Core/Backend.swift.

struct APIUser: Decodable {
    let id: String
    let name: String?
    let email: String?
    let accountType: String?
    let photoUrl: String?
}

struct APICharity: Decodable {
    let id: String
    let legalName: String
    let websiteURL: String
    let donationURL: String
    let city: String
    let verificationStatus: String
    let verifiedAt: Date?
    let websiteHost: String
    let proofToken: String?
    let emailConfirmed: Bool
    let websiteProven: Bool
}

struct APIActionResult: Decodable { let message: String }

struct APIParticipant: Decodable {
    let id: String
    let name: String?
    let role: String      // organizer | participant
    let status: String    // pending | accepted
    let photoUrl: String?
}

struct APIImpact: Decodable {
    let slug: String
    let name: String
    let unit: String
    let amount: Double
}

struct APIImpactTag: Decodable {
    let slug: String
    let name: String
    let unit: String
}

struct APICommunity: Decodable {
    let id: String
    let name: String
    let description: String?
    let kind: String      // city | neighborhood | interest
    let slug: String?     // set for seeded communities with an outline hard-coded in the app
    let lat: Double
    let lon: Double
    let radiusM: Int
    let boundary: GeoJSONShape?
    let memberCount: Int
    let isMember: Bool
    let role: String?
    let chatId: String?
    let postedEventCount: Int
    let impact: [APIImpact]
    let distanceKm: Double?
}

/// An event, need or offer (`kind`). Needs and offers fill the Help and Share tabs for now.
struct APIPost: Decodable {
    let id: String
    let communityId: String
    let kind: String      // event | need | offer
    let name: String
    let description: String?
    let startsAt: Date?
    let place: String?
    let lat: Double?
    let lon: Double?
    let type: String?
    let status: String    // planned | took_place | cancelled (events), open | done | cancelled (needs, offers)
    let capacity: Int?
    let createdAt: Date
    let organizerId: String?
    let organizerIsCharity: Bool?
    let participants: [APIParticipant]
    let chatId: String?
    let distanceKm: Double?
    let postedAt: Date?
    let caption: String?
    let story: String?
    let reminderAt: Date?
    let reminderMessage: String?
    let spotsLeft: Int?
    let impacts: [APIImpact]
    let reactions: [String: Int]
    let myReactions: [String]
    let photos: [APIPhoto]
}

/// An uploaded photo of a post. `url` is public and never changes (docs/agents/decisions.md, photos).
struct APIPhoto: Decodable {
    let id: String
    let url: URL
    let uploadedBy: String?
    let width: Int?
    let height: Int?
    let position: Int
}

struct APIMessage: Decodable {
    let id: String
    let chatId: String
    let userId: String?
    let userName: String?
    let userPhotoUrl: String?
    let text: String
    let createdAt: Date
}

struct APIChat: Decodable {
    let id: String
    let kind: String      // event | community | direct
    let title: String?
    let eventId: String?
    let eventKind: String?
    let eventType: String?
    let communityId: String?
    let members: [APIUser]
    let lastMessage: APIMessage?
    let unread: Int
}

// MARK: Request bodies

struct CommunityCreateBody: Encodable {
    let name: String
    let description: String?
    let kind: String
    let lat: Double
    let lon: Double
    let radiusM: Int
    var boundary: GeoJSONShape? = nil
}

/// Partial community update. Without `location` only name and description are sent (seeded communities
/// refuse location changes); with it the outline is always sent too, as `null` when there is none.
struct CommunityPatchBody: Encodable {
    var name: String
    var description: String?
    var location: (lat: Double, lon: Double, radiusM: Int, boundary: GeoJSONShape?)?

    private enum Keys: String, CodingKey { case name, description, lat, lon, radiusM, boundary }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(name, forKey: .name)
        try c.encode(description, forKey: .description)
        if let location {
            try c.encode(location.lat, forKey: .lat)
            try c.encode(location.lon, forKey: .lon)
            try c.encode(location.radiusM, forKey: .radiusM)
            try c.encode(location.boundary, forKey: .boundary)
        }
    }
}

struct APIMember: Decodable {
    let userId: String
    let name: String
    let role: String      // member | admin
}

struct MemberRoleBody: Encodable { let role: String }

/// GeoJSON outline of a community: the exterior ring of each polygon, as `[lon, lat]` pairs.
/// Decodes Polygon and MultiPolygon; always encodes as a MultiPolygon.
struct GeoJSONShape: Codable {
    var rings: [[[Double]]]

    init(rings: [[[Double]]]) { self.rings = rings }

    private enum Keys: String, CodingKey { case type, coordinates }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        switch try c.decode(String.self, forKey: .type) {
        case "Polygon":
            rings = try c.decode([[[Double]]].self, forKey: .coordinates).prefix(1).map { $0 }
        case "MultiPolygon":
            rings = try c.decode([[[[Double]]]].self, forKey: .coordinates).compactMap { $0.first }
        default:
            rings = []
        }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode("MultiPolygon", forKey: .type)
        try c.encode(rings.map { [$0] }, forKey: .coordinates)
    }
}

struct PostCreateBody: Encodable {
    let kind: String
    let name: String
    var description: String? = nil
    var startsAt: Date? = nil
    var place: String? = nil
    var lat: Double? = nil
    var lon: Double? = nil
    var type: String? = nil
    var capacity: Int? = nil
}

struct StatusBody: Encodable { let status: String }

/// A full edit of a planned event. Every field is sent, `nil` as an explicit null, so clearing a capacity works.
struct EventUpdateBody: Encodable {
    let name: String
    let description: String?
    let startsAt: Date
    let place: String?
    let lat: Double?
    let lon: Double?
    let type: String
    let capacity: Int?

    enum CodingKeys: String, CodingKey { case name, description, startsAt, place, lat, lon, type, capacity }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(description, forKey: .description)
        try c.encode(startsAt, forKey: .startsAt)
        try c.encode(place, forKey: .place)
        try c.encode(lat, forKey: .lat)
        try c.encode(lon, forKey: .lon)
        try c.encode(type, forKey: .type)
        try c.encode(capacity, forKey: .capacity)
    }
}

struct ReminderBody: Encodable { let message: String? }
struct PhotoOrderBody: Encodable { let ids: [String] }

struct ImpactBody: Encodable {
    let tag: String
    let amount: Double
}

struct PublishBody: Encodable {
    let caption: String?
    let story: String?
    let impacts: [ImpactBody]
}

struct MessageBody: Encodable { let text: String }
struct DeviceTokenBody: Encodable { let token: String; let platform: String = "ios" }

struct DirectChatBody: Encodable { let userId: String }

/// An impact metric the organizer can record when posting an event (GET /impact-tags).
struct ImpactMetric: Identifiable, Hashable {
    let slug: String
    let name: String
    let unit: String
    var id: String { slug }

    var symbol: String {
        switch slug {
        case "litter-bags": return "trash.fill"
        case "km-run": return "figure.run"
        case "donations": return "gift.fill"
        default: return "chart.bar.fill"
        }
    }

    /// Used until GET /impact-tags answered, and in the email preview (mock) session.
    static let defaults = [
        ImpactMetric(slug: "km-run", name: "Distance run", unit: "km run"),
        ImpactMetric(slug: "donations", name: "Donations", unit: "donations"),
        ImpactMetric(slug: "litter-bags", name: "Litter collected", unit: "bags of litter"),
    ]
}
