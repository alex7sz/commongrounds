import SwiftUI
import MapKit

extension Store {
    /// Outline of a community: stored in the backend (created in the app) or hard-coded for the seeded ones.
    func rings(for c: Community) -> [[CLLocationCoordinate2D]]? {
        if let stored = boundaries[c.id], !stored.isEmpty { return stored }
        let fixed = c.kind == .city ? CityBoundaries.all[c.id] : DistrictBoundaries.all[c.id]
        return fixed.map { [$0] }
    }
}

/// Small read-only map of a community: its outline, or a pin when it only has a point.
struct CommunityMap: View {
    let community: Community
    let rings: [[CLLocationCoordinate2D]]?

    private var region: MKCoordinateRegion {
        let pts = (rings ?? []).flatMap { $0 }
        guard let first = pts.first else {
            return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: community.latitude, longitude: community.longitude),
                                      span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04))
        }
        var minLat = first.latitude, maxLat = first.latitude, minLon = first.longitude, maxLon = first.longitude
        for p in pts {
            minLat = min(minLat, p.latitude); maxLat = max(maxLat, p.latitude)
            minLon = min(minLon, p.longitude); maxLon = max(maxLon, p.longitude)
        }
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2),
            span: MKCoordinateSpan(latitudeDelta: max((maxLat - minLat) * 1.4, 0.01), longitudeDelta: max((maxLon - minLon) * 1.4, 0.01)))
    }

    var body: some View {
        Map(initialPosition: .region(region), interactionModes: []) {
            if let rings, !rings.isEmpty {
                ForEach(Array(rings.enumerated()), id: \.offset) { _, pts in
                    MapPolygon(coordinates: pts)
                        .foregroundStyle(Palette.primary.opacity(0.22))
                        .stroke(Palette.primary, lineWidth: 2.5)
                }
            } else {
                Annotation(community.name, coordinate: CLLocationCoordinate2D(latitude: community.latitude, longitude: community.longitude)) {
                    Image(systemName: community.symbol).foregroundStyle(.white)
                        .frame(width: 32, height: 32).background(community.tint, in: Circle())
                }
            }
        }
        .frame(height: 180)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
