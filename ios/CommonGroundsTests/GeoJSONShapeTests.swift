import XCTest
import CoreLocation
@testable import CommonGrounds

final class GeoJSONShapeTests: XCTestCase {
    private let decoder: JSONDecoder = { let d = JSONDecoder(); d.keyDecodingStrategy = .convertFromSnakeCase; return d }()

    func testDecodesPolygonKeepingTheExteriorRing() throws {
        let json = #"{"type":"Polygon","coordinates":[[[11.6,48.2],[11.7,48.2],[11.7,48.3],[11.6,48.2]],[[11.62,48.22],[11.63,48.22],[11.63,48.23],[11.62,48.22]]]}"#
        let shape = try decoder.decode(GeoJSONShape.self, from: Data(json.utf8))
        XCTAssertEqual(shape.rings.count, 1)
        XCTAssertEqual(shape.coordinates[0][0].latitude, 48.2, accuracy: 1e-9)  // GeoJSON is [lon, lat]
        XCTAssertEqual(shape.coordinates[0][0].longitude, 11.6, accuracy: 1e-9)
    }

    func testDecodesMultiPolygonAndEncodesAsMultiPolygon() throws {
        let json = #"{"type":"MultiPolygon","coordinates":[[[[1,2],[3,2],[3,4],[1,2]]],[[[5,6],[7,6],[7,8],[5,6]]]]}"#
        let shape = try decoder.decode(GeoJSONShape.self, from: Data(json.utf8))
        XCTAssertEqual(shape.rings.count, 2)
        let out = try JSONSerialization.jsonObject(with: JSONEncoder().encode(shape)) as? [String: Any]
        XCTAssertEqual(out?["type"] as? String, "MultiPolygon")
        XCTAssertEqual((out?["coordinates"] as? [Any])?.count, 2)
    }

    func testPointGeometryHasNoRings() throws {
        let shape = try decoder.decode(GeoJSONShape.self, from: Data(#"{"type":"Point","coordinates":[1,2]}"#.utf8))
        XCTAssertTrue(shape.rings.isEmpty)
    }

    func testCappedKeepsRingsClosedAndUnderTheLimit() {
        let ring = (0..<9000).map { CLLocationCoordinate2D(latitude: 48 + Double($0) / 100_000, longitude: 11) }
        let capped = PlaceSearch.capped([ring + [ring[0]]])
        XCTAssertLessThanOrEqual(capped.reduce(0) { $0 + $1.count }, PlaceSearch.maxPoints)
        XCTAssertEqual(capped[0].first?.latitude, capped[0].last?.latitude)
    }

    func testRadiusIsClampedToWhatTheBackendAccepts() {
        XCTAssertEqual(PlaceSearch.clamp(5), 300)
        XCTAssertEqual(PlaceSearch.clamp(250_000), 100_000)
    }
}

final class PlaceResultTests: XCTestCase {
    func testRadiusIsDistanceToFarthestOutlinePoint() {
        let ring = [(48.10, 11.50), (48.10, 11.60), (48.20, 11.60), (48.20, 11.50), (48.10, 11.50)]
            .map { CLLocationCoordinate2D(latitude: $0.0, longitude: $0.1) }
        let r = PlaceResult(id: 1, name: "Box", subtitle: "", kind: .neighborhood, center: CLLocationCoordinate2D(latitude: 48.15, longitude: 11.55), outline: [ring])
        XCTAssertEqual(Double(r.radiusM), 6_690, accuracy: 100)  // half of the ~11.1 x ~7.4 km box diagonal
    }
}

@MainActor
final class SimilarCommunityTests: XCTestCase {
    func testSameNameAndKindIsADuplicateIgnoringCaseAndSpaces() throws {
        let store = Store()
        let existing = try XCTUnwrap(store.communities.first { $0.kind == .neighborhood })
        let center = CLLocationCoordinate2D(latitude: existing.latitude, longitude: existing.longitude)
        XCTAssertEqual(store.similarCommunity(name: "  \(existing.name.uppercased()) ", kind: .neighborhood, center: center)?.id, existing.id)
        XCTAssertNil(store.similarCommunity(name: existing.name, kind: .interest, center: center))
    }

    func testAreaCommunitiesWithTheSameCenterAreDuplicatesButInterestsAreNot() throws {
        let store = Store()
        let existing = try XCTUnwrap(store.communities.first { $0.kind == .neighborhood })
        let center = CLLocationCoordinate2D(latitude: existing.latitude, longitude: existing.longitude)
        XCTAssertEqual(store.similarCommunity(name: "Something else", kind: .neighborhood, center: center)?.id, existing.id)
        XCTAssertNil(store.similarCommunity(name: "Something else", kind: .interest, center: center))
        // (the demo data has neighborhoods whose centers are < 500 m apart, so only check the excluded one is skipped)
        XCTAssertNotEqual(store.similarCommunity(name: "Something else", kind: .neighborhood, center: center, excluding: existing.id)?.id, existing.id)
    }

    func testSameNameFarAwayIsNotADuplicate() throws {
        let store = Store()
        let existing = try XCTUnwrap(store.communities.first { $0.kind == .interest })
        let berlin = CLLocationCoordinate2D(latitude: 52.52, longitude: 13.405)
        XCTAssertNil(store.similarCommunity(name: existing.name, kind: .interest, center: berlin))
    }
}

final class PlaceKindTests: XCTestCase {
    private func kind(_ addresstype: String?, rank: Int = 20) throws -> CommunityKind {
        let extra = addresstype.map { #","addresstype":"\#($0)""# } ?? ""
        let json = #"{"place_id":1,"category":"boundary","type":"administrative","place_rank":\#(rank),"display_name":"X","lat":"1","lon":"2"\#(extra)}"#
        return PlaceSearch.kind(of: try JSONDecoder().decode(PlaceSearch.Hit.self, from: Data(json.utf8)))
    }

    func testTownsAndCitiesAreCities() throws {
        for t in ["city", "town", "village", "municipality"] { XCTAssertEqual(try kind(t), .city, t) }
    }

    func testDistrictsAndSuburbsAreNeighborhoods() throws {
        for t in ["city_district", "neighbourhood", "suburb", "quarter", "borough"] { XCTAssertEqual(try kind(t), .neighborhood, t) }
    }

    func testUnknownTypeFallsBackToThePlaceRank() throws {
        XCTAssertEqual(try kind(nil, rank: 16), .city)
        XCTAssertEqual(try kind("something", rank: 18), .neighborhood)
    }
}
