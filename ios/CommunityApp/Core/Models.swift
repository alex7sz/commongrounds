import Foundation

// Wire types of the backend API (docs/agents/api.md). APIClient converts snake_case JSON keys to camelCase.
// The Store maps them to the UI's domain models (Domain/DomainModels.swift) in Core/Backend.swift.

struct APIUser: Decodable {
    let id: String
    let name: String?
}

struct APIParticipant: Decodable {
    let id: String
    let name: String?
    let role: String      // organizer | participant
    let status: String    // pending | accepted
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
    let participants: [APIParticipant]
    let chatId: String?
    let distanceKm: Double?
    let postedAt: Date?
    let caption: String?
    let story: String?
    let impacts: [APIImpact]
    let reactions: [String: Int]
    let myReactions: [String]
}

struct APIMessage: Decodable {
    let id: String
    let chatId: String
    let userId: String?
    let userName: String?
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
        default: return "sparkles"
        }
    }

    /// Used until GET /impact-tags answered, and in the email preview (mock) session.
    static let defaults = [
        ImpactMetric(slug: "km-run", name: "Distance run", unit: "km run"),
        ImpactMetric(slug: "donations", name: "Donations", unit: "donations"),
        ImpactMetric(slug: "litter-bags", name: "Litter collected", unit: "bags of litter"),
    ]
}
