import SwiftUI
import MapKit

// MARK: - Community finder (join / create)

struct CommunityFinderView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var kind: CommunityKind? = nil
    @State private var showCreate = false
    @State private var focusedID: String? = nil
    @State private var location = LocationProvider()
    @State private var camera: MapCameraPosition = .region(MKCoordinateRegion(
        center: LocationProvider.fallback, span: MKCoordinateSpan(latitudeDelta: 0.26, longitudeDelta: 0.40)))

    /// List below the map (respects the type chips and the search).
    private var results: [Community] {
        store.communities
            .filter { kind == nil || $0.kind == kind }
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
            .sorted { $0.distanceKm < $1.distanceKm }
    }

    /// On the map: my communities, plus whatever I searched for or tapped, limited to the chosen type.
    /// With the "Neighborhood" filter every district is shown (mine highlighted), so you can look around.
    private var onMap: [Community] {
        store.communities.filter { c in
            guard kind == nil || c.kind == kind else { return false }
            return store.isJoined(c.id)
                || c.id == focusedID
                || (kind == .neighborhood && c.kind == .neighborhood)
                || (!query.isEmpty && c.name.localizedCaseInsensitiveContains(query))
        }
    }
    private var mapCities: [Community] { onMap.filter { $0.kind == .city && CityBoundaries.all[$0.id] != nil } }
    private var mapDistricts: [Community] { onMap.filter { $0.kind == .neighborhood && DistrictBoundaries.all[$0.id] != nil } }
    private var mapPins: [Community] { onMap.filter { $0.kind == .interest || ($0.kind == .neighborhood && DistrictBoundaries.all[$0.id] == nil) } }

    private func center(of pts: [CLLocationCoordinate2D]) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: pts.map(\.latitude).reduce(0, +) / Double(pts.count),
                               longitude: pts.map(\.longitude).reduce(0, +) / Double(pts.count))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                        TextField("Search neighborhoods, clubs, interests", text: $query)
                        if !query.isEmpty {
                            Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted) }
                                .buttonStyle(.plain)
                        }
                    }
                    .fieldStyle()

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            FilterChip(title: "All", selected: kind == nil) { kind = nil }
                            ForEach(CommunityKind.allCases) { k in
                                FilterChip(title: k.rawValue, selected: kind == k) { kind = (kind == k ? nil : k) }
                            }
                        }
                    }

                    mapView
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 10)

                ScrollView {
                    VStack(spacing: 12) {
                        if results.isEmpty {
                            EmptyState(symbol: "magnifyingglass", title: "No communities found", message: "Try another name, or start your own.")
                        }
                        ForEach(results) { c in row(c) }
                        PrimaryButton(title: "Start a new community", symbol: "plus.circle.fill", filled: false) { showCreate = true }
                            .padding(.top, 6)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 20)
                }
            }
            .background(Palette.cream)
            .navigationTitle("Find communities").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showCreate) { CreateCommunityView() }
            .onChange(of: kind) {
                // Switching the type filter drops a focus that no longer fits, and zooms back out to the user's area.
                guard let id = focusedID, !results.contains(where: { $0.id == id }) else { return }
                if !query.isEmpty, let first = results.first { focus(first) }
                else { focusedID = nil; recenterOnUser() }
            }
            .onChange(of: query) {
                // searching focuses the best match on the map; clearing goes back to the user's area
                if let first = (query.isEmpty ? nil : results.first) { focus(first) }
                else if query.isEmpty { focusedID = nil; recenterOnUser() }
            }
        }
    }

    // MARK: Map

    private func labelPosition(_ c: Community) -> CLLocationCoordinate2D {
        if c.id == "munich" { return CLLocationCoordinate2D(latitude: 48.105, longitude: 11.50) }
        let pts = CityBoundaries.all[c.id] ?? []
        guard !pts.isEmpty else { return CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude) }
        return CLLocationCoordinate2D(latitude: pts.map(\.latitude).reduce(0, +) / Double(pts.count),
                                      longitude: pts.map(\.longitude).reduce(0, +) / Double(pts.count))
    }

    /// The area to show for a community: its boundary for cities, a tight view for neighborhoods, a wider one for clubs.
    private func region(for c: Community) -> MKCoordinateRegion {
        if let pts = CityBoundaries.all[c.id] ?? DistrictBoundaries.all[c.id], let first = pts.first {
            var minLat = first.latitude, maxLat = first.latitude, minLon = first.longitude, maxLon = first.longitude
            for p in pts { minLat = min(minLat, p.latitude); maxLat = max(maxLat, p.latitude); minLon = min(minLon, p.longitude); maxLon = max(maxLon, p.longitude) }
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2),
                span: MKCoordinateSpan(latitudeDelta: (maxLat - minLat) * 1.35, longitudeDelta: (maxLon - minLon) * 1.35))
        }
        let delta = c.kind == .neighborhood ? 0.05 : 0.14
        return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude),
                                  span: MKCoordinateSpan(latitudeDelta: delta, longitudeDelta: delta * 1.4))
    }

    private func focus(_ c: Community) {
        focusedID = c.id
        withAnimation(.easeInOut(duration: 0.6)) { camera = .region(region(for: c)) }
    }

    private func recenterOnUser() {
        let center = location.coordinate ?? LocationProvider.fallback
        withAnimation(.easeInOut(duration: 0.6)) {
            camera = .region(MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: 0.26, longitudeDelta: 0.40)))
        }
    }

    private var mapView: some View {
        Map(position: $camera) {
            UserAnnotation()
            ForEach(mapDistricts) { c in
                if let pts = DistrictBoundaries.all[c.id] {
                    let joined = store.isJoined(c.id), focused = c.id == focusedID
                    MapPolygon(coordinates: pts)
                        .foregroundStyle(Palette.primary.opacity(focused ? 0.30 : (joined ? 0.22 : 0.06)))
                        .stroke(Palette.primary.opacity(focused || joined ? 1 : 0.55), lineWidth: focused ? 3 : 1.5)
                }
            }
            ForEach(mapDistricts.filter { store.isJoined($0.id) || $0.id == focusedID }) { c in
                if let pts = DistrictBoundaries.all[c.id] {
                    Annotation("", coordinate: center(of: pts), anchor: .center) {
                        Text(c.name).font(.app(11, .bold)).foregroundStyle(Palette.primary)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(.white.opacity(0.92), in: Capsule())
                            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                    }
                }
            }
            ForEach(mapCities) { c in
                if let pts = CityBoundaries.all[c.id] {
                    MapPolygon(coordinates: pts)
                        .foregroundStyle(Palette.primary.opacity(c.id == focusedID ? 0.22 : (store.isJoined(c.id) ? 0.16 : 0.07)))
                        .stroke(Palette.primary, lineWidth: c.id == focusedID ? 3.5 : 2.5)
                }
            }
            ForEach(mapCities) { c in
                Annotation("", coordinate: labelPosition(c), anchor: .center) {
                    Text(c.name).font(.app(11, .bold)).foregroundStyle(Palette.primary)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.white.opacity(0.92), in: Capsule())
                        .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                }
            }
            ForEach(mapPins) { c in
                let joined = store.isJoined(c.id)
                let focused = c.id == focusedID
                Annotation(c.name, coordinate: CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude), anchor: .center) {
                    Group {
                        if c.kind == .neighborhood {
                            Circle()
                                .fill(joined ? Palette.primary : Color.white)
                                .frame(width: focused ? 24 : 18, height: focused ? 24 : 18)
                                .overlay(Circle().stroke(joined ? Color.white : Palette.primary, lineWidth: 3))
                        } else {
                            CommunityAvatar(community: c, size: focused ? 38 : 30)
                                .overlay(Circle().stroke(joined ? Palette.primary : Color.white, lineWidth: 3))
                        }
                    }
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                }
            }
        }
        .mapControls { MapUserLocationButton(); MapCompass() }
        .frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onAppear {
            location.start()
            if !query.isEmpty, let first = results.first { focus(first) }
        }
        .onChange(of: location.coordinate?.latitude) {
            if focusedID == nil, query.isEmpty { recenterOnUser() }
        }
    }

    // MARK: List

    private func row(_ c: Community) -> some View {
        let joined = store.isJoined(c.id)
        let focused = c.id == focusedID
        return HStack(spacing: 12) {
            CommunityAvatar(community: c, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(c.name).font(.app(16, .bold)).foregroundStyle(Palette.ink)
                Text("\(c.kind.rawValue) · \(c.members.formatted()) members" + (c.distanceKm > 0 ? " · \(String(format: "%.1f", c.distanceKm)) km" : ""))
                    .font(.app(12)).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 4)
            Button(joined ? "Joined" : "Join") { withAnimation(.snappy) { store.toggleCommunity(c.id) } }
                .font(.app(14, .bold))
                .foregroundStyle(joined ? Palette.primary : Palette.onPrimary)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(joined ? Palette.primary.opacity(0.12) : Palette.primary, in: Capsule())
        }
        .padding(12).card()
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Palette.primary, lineWidth: focused ? 2 : 0))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture { focus(c) }
    }
}
