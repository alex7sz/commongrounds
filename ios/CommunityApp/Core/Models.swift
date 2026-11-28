import Foundation

struct NearbyCommunity: Decodable, Identifiable {
    let id: UUID
    let name: String
    let description: String?
    let lat: Double
    let lon: Double
    let radiusM: Int
    let memberCount: Int
    let distanceKm: Double
}

struct CommunityCreate: Encodable {
    let name: String
    let description: String?
    let lat: Double
    let lon: Double
    let radiusM: Int
}

struct CreatedCommunity: Decodable {
    let id: UUID
    let name: String
}
