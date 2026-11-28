import Foundation
import CoreLocation

/// A place found by name, with its real outline from OpenStreetMap (places without an outline are never offered).
struct PlaceResult: Identifiable {
    let id: Int
    let name: String
    let subtitle: String
    /// City or neighborhood, worked out from what OpenStreetMap says the place is.
    var kind: CommunityKind
    let center: CLLocationCoordinate2D
    /// Exterior rings, simplified.
    let outline: [[CLLocationCoordinate2D]]
    /// Already a community in the app (one of the bundled Munich areas).
    var existing = false

    /// Distance from the center to the farthest outline point, clamped to what the backend accepts.
    var radiusM: Int {
        let c = CLLocation(latitude: center.latitude, longitude: center.longitude)
        let far = outline.joined().map { c.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) }.max() ?? 0
        return PlaceSearch.clamp(Int(far.rounded()))
    }
}

/// Place search against OpenStreetMap's Nominatim (public instance: only on submit, never while typing, and
/// at most a few requests per search). Outlines are © OpenStreetMap contributors, ODbL.
///
/// Only places with a real outline are returned. Many neighborhoods ("Giesing") are just a point in
/// OpenStreetMap, so for those the district that contains the point is looked up instead.
enum PlaceSearch {
    static let maxPoints = 4000
    static func clamp(_ radiusM: Int) -> Int { min(max(radiusM, 300), 100_000) }

    struct Hit: Decodable {
        let placeId: Int
        let name: String?
        let category: String?
        let type: String
        let addresstype: String?
        let placeRank: Int?
        let displayName: String
        let lat: String
        let lon: String
        let geojson: GeoJSONShape?
        enum CodingKeys: String, CodingKey { case placeId = "place_id", name, category, type, addresstype, placeRank = "place_rank", displayName = "display_name", lat, lon, geojson }
    }

    /// The areas bundled with the app (Munich's districts and nearby cities, outlines from OpenStreetMap) whose
    /// name contains the query, like the community finder does. Instant, works offline.
    static func bundled(_ query: String) -> [PlaceResult] {
        func fold(_ t: String) -> String { t.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) }
        let q = fold(query.trimmingCharacters(in: .whitespaces))
        guard !q.isEmpty else { return [] }
        return MockData.communities.enumerated().compactMap { i, c in
            guard c.kind != .interest, fold(c.name).contains(q),
                  let pts = c.kind == .city ? CityBoundaries.all[c.id] : DistrictBoundaries.all[c.id] else { return nil }
            return PlaceResult(id: -(i + 1), name: c.name, subtitle: c.kind == .city ? "City" : "District of Munich", kind: c.kind,
                               center: CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude),
                               outline: [pts], existing: true)
        }
    }

    static func search(_ query: String) async throws -> [PlaceResult] {
        let hits: [Hit] = try await fetch("search", [
            .init(name: "q", value: query), .init(name: "limit", value: "12")])
        var results = hits.compactMap { result(from: $0, covering: nil) }
        // Point-only places (suburbs, quarters, towns): look up the administrative area around them.
        let points = hits.filter { $0.category == "place" && ($0.geojson?.rings.isEmpty ?? true) }.prefix(2)
        for hit in points where results.count < 4 {
            let zoom = ["city", "town", "village"].contains(hit.type) ? "10" : "12"
            try await Task.sleep(for: .seconds(1.1))
            guard let area: Hit = try? await fetch("reverse", [
                .init(name: "lat", value: hit.lat), .init(name: "lon", value: hit.lon), .init(name: "zoom", value: zoom)]),
                  !results.contains(where: { $0.id == area.placeId }),
                  let found = result(from: area, covering: hit.name ?? hit.displayName.components(separatedBy: ",").first) else { continue }
            results.append(found)
        }
        return results
    }

    private static func fetch<T: Decodable>(_ endpoint: String, _ items: [URLQueryItem]) async throws -> T {
        var parts = URLComponents(string: "https://nominatim.openstreetmap.org/\(endpoint)")!
        parts.queryItems = items + [
            .init(name: "format", value: "jsonv2"), .init(name: "polygon_geojson", value: "1"),
            .init(name: "polygon_threshold", value: "0.0005"),
            .init(name: "accept-language", value: Locale.preferredLanguages.first ?? "en")]
        var request = URLRequest(url: parts.url!)
        request.setValue("CommonGround-HackaTUM", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 12
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    /// nil unless the hit is a boundary or place with a real outline (no shops, stations or land use areas).
    private static func result(from hit: Hit, covering inner: String?) -> PlaceResult? {
        // Regions (Landkreis, state, ...) are neither a city nor a neighborhood.
        guard !["county", "state", "country", "region", "state_district"].contains(hit.addresstype ?? ""),
              hit.category == "boundary" || hit.category == "place",
              let lat = Double(hit.lat), let lon = Double(hit.lon),
              let shape = hit.geojson else { return nil }
        let outline = capped(shape.coordinates.filter { $0.count >= 4 })
        guard !outline.isEmpty else { return nil }
        let title = (hit.name?.isEmpty == false ? hit.name : nil) ?? hit.displayName.components(separatedBy: ",").first ?? hit.displayName
        let subtitle = inner.map { "Covers \($0) · " + hit.displayName } ?? hit.displayName
        return PlaceResult(id: hit.placeId, name: title, subtitle: subtitle, kind: kind(of: hit),
                           center: CLLocationCoordinate2D(latitude: lat, longitude: lon), outline: outline)
    }

    /// City / town / village = city; districts, suburbs, quarters = neighborhood. Falls back to the place rank.
    static func kind(of hit: Hit) -> CommunityKind {
        switch hit.addresstype ?? hit.type {
        case "city", "town", "village", "municipality", "hamlet": return .city
        case "city_district", "district", "borough", "suburb", "quarter", "neighbourhood", "neighborhood": return .neighborhood
        default: return (hit.placeRank ?? 20) <= 16 ? .city : .neighborhood
        }
    }

    /// Keeps the total number of outline points under the backend's limit by thinning every ring evenly.
    static func capped(_ rings: [[CLLocationCoordinate2D]]) -> [[CLLocationCoordinate2D]] {
        let total = rings.reduce(0) { $0 + $1.count }
        guard total > maxPoints else { return rings }
        let keep = Double(maxPoints) / Double(total)
        return rings.map { ring in
            let n = max(4, Int(Double(ring.count) * keep))
            guard ring.count > n else { return ring }
            var thinned = (0..<n - 1).map { ring[$0 * ring.count / (n - 1)] }
            thinned.append(thinned[0])
            return thinned
        }
    }
}
