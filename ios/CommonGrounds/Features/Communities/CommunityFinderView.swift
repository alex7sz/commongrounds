import SwiftUI
import MapKit

// MARK: - Community finder (join / create)

/// Reports how far a ScrollView is scrolled (iOS 18+; on iOS 17 the header just stays full size).
private struct ScrollOffsetTracker: ViewModifier {
    @Binding var offset: CGFloat
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, new in offset = new }
        } else {
            content
        }
    }
}

struct CommunityFinderView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var kind: CommunityKind? = nil
    /// "New" chip: hide communities I already joined, so a search doesn't start with my old ones.
    @State private var onlyNew = false
    private func inScope(_ c: Community) -> Bool { !onlyNew || !store.isJoined(c.id) }
    @State private var showCreate = false
    /// How far the list is scrolled. The header (search, chips, map) shrinks one-to-one with it, like Airbnb's.
    @State private var scrollOffset: CGFloat = 0
    private static let mapFullHeight: CGFloat = 240
    private static let mapCompactHeight: CGFloat = 84
    /// Search row + chips above the map (8 top padding, 46 search, 12 gap, 34 chips, 12 gap).
    private static let topSectionHeight: CGFloat = 112
    private static let headerBottomPadding: CGFloat = 10
    private var mapShownHeight: CGFloat {
        max(Self.mapCompactHeight, Self.mapFullHeight - max(scrollOffset, 0))
    }
    private var mapIsCompact: Bool { mapShownHeight < Self.mapFullHeight - 24 }
    @State private var focusedID: String? = nil
    @State private var location = LocationProvider()
    @State private var camera: MapCameraPosition = .region(MKCoordinateRegion(
        center: LocationProvider.fallback, span: MKCoordinateSpan(latitudeDelta: 0.26, longitudeDelta: 0.40)))

    /// List below the map (respects the type chips and the search).
    private var results: [Community] {
        store.communities
            .filter(inScope)
            .filter { kind == nil || $0.kind == kind }
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
            .sorted {
                // Communities I joined come first, then the ones that match my interests, then the nearest.
                let (a, b) = (store.isJoined($0.id), store.isJoined($1.id))
                if a != b { return a }
                let (x, y) = (store.matches(community: $0).count, store.matches(community: $1).count)
                return x != y ? x > y : $0.distanceKm < $1.distanceKm
            }
    }

    /// On the map: my communities, plus whatever I searched for or tapped, limited to the chosen type.
    /// With the "Neighborhood" filter every district is shown (mine highlighted), so you can look around.
    private var onMap: [Community] {
        store.communities.filter { c in
            guard inScope(c), kind == nil || c.kind == kind else { return false }
            return store.isJoined(c.id)
                || c.id == focusedID
                || (kind == .neighborhood && c.kind == .neighborhood)
                || (!query.isEmpty && c.name.localizedCaseInsensitiveContains(query))
        }
    }
    /// Outline of a community: stored in the backend (created in the app) or hard-coded for the seeded ones.
    private func rings(_ c: Community) -> [[CLLocationCoordinate2D]]? {
        if let stored = store.boundaries[c.id], !stored.isEmpty { return stored }
        let fixed = c.kind == .city ? CityBoundaries.all[c.id] : DistrictBoundaries.all[c.id]
        return fixed.map { [$0] }
    }
    private var mapCities: [Community] { onMap.filter { $0.kind == .city && rings($0) != nil } }
    private var mapDistricts: [Community] { onMap.filter { $0.kind == .neighborhood && rings($0) != nil } }
    private var mapPins: [Community] { onMap.filter { $0.kind == .interest || ($0.kind != .interest && rings($0) == nil) } }

    private func center(of pts: [CLLocationCoordinate2D]) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: pts.map(\.latitude).reduce(0, +) / Double(pts.count),
                               longitude: pts.map(\.longitude).reduce(0, +) / Double(pts.count))
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 12) {
                        // Room for the full-size header, which floats above the list.
                        Color.clear
                            .frame(height: Self.topSectionHeight + Self.mapFullHeight + Self.headerBottomPadding - 12)
                            .id("finder-top")
                        if results.isEmpty {
                            EmptyState(symbol: "magnifyingglass", title: "No communities found", message: "Try another name, or tap + to create your own.")
                        }
                        ForEach(results) { c in row(c) }
                    }
                    .animation(.snappy, value: results.map(\.id))
                    .padding(.horizontal, 16).padding(.bottom, 20)
                }
                .scrollDismissesKeyboard(.immediately)
                .modifier(ScrollOffsetTracker(offset: $scrollOffset))
                .overlay(alignment: .top) { header(proxy) }
            }
            .background(Palette.cream)
            .navigationTitle("Find communities").navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Palette.cream, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar { CloseToolbarButton { dismiss() } }
            .sheet(isPresented: $showCreate) { CreateCommunityView() }
            .alert("You're the only admin", isPresented: Binding(
                get: { store.leaveBlockedID != nil }, set: { if !$0 { store.leaveBlockedID = nil } }),
                   presenting: store.leaveBlockedID.flatMap { store.community($0) }) { c in
                if c.members <= 1 { Button("Delete community", role: .destructive) { store.deleteCommunity(c.id) } }
                Button("OK", role: .cancel) {}
            } message: { c in
                Text(c.members <= 1
                     ? "Nobody else is in “\(c.name)”, so you can't leave it. Delete it instead."
                     : "Make another member admin first (Profile → Manage → Members), then you can leave “\(c.name)”.")
            }
            .onChange(of: onlyNew) {
                if let id = focusedID, !results.contains(where: { $0.id == id }) { focusedID = nil; recenterOnUser() }
            }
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

    /// Search, filters and map. Floats above the list; the map shrinks while the list scrolls.
    private func header(_ proxy: ScrollViewProxy) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                SearchBar(placeholder: "Search places, clubs, groups", text: $query)
                Button { showCreate = true } label: {
                    Image(systemName: "plus").font(.system(size: 20, weight: .bold)).foregroundStyle(Palette.onPrimary)
                        .frame(width: 46, height: 46)
                        .background(Palette.primary, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                }
                .accessibilityLabel("Start a new community")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    FilterChip(title: "New", selected: onlyNew) { onlyNew.toggle() }
                    Capsule().fill(Palette.muted.opacity(0.35)).frame(width: 1, height: 20).padding(.horizontal, 2)
                    FilterChip(title: "All", selected: kind == nil) { kind = nil }
                    ForEach(CommunityKind.allCases) { k in
                        FilterChip(title: k.rawValue, selected: kind == k) { kind = (kind == k ? nil : k) }
                    }
                }
            }

            // The map keeps its full size and is only clipped, so resizing never re-lays-out MapKit.
            mapView
                .frame(height: Self.mapFullHeight)
                .frame(height: mapShownHeight)
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .allowsHitTesting(!mapIsCompact)
                .overlay {
                    if mapIsCompact {
                        // A small map is only a preview: tapping it scrolls back up and opens it again.
                        Color.clear.contentShape(Rectangle()).onTapGesture {
                            withAnimation(.snappy) { proxy.scrollTo("finder-top", anchor: .top) }
                        }
                    }
                }
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, Self.headerBottomPadding)
        .background(Palette.cream.shadow(color: .black.opacity(scrollOffset > 4 ? 0.10 : 0), radius: 6, y: 3))
    }

    // MARK: Map

    private func labelPosition(_ c: Community) -> CLLocationCoordinate2D {
        if c.id == "munich" { return CLLocationCoordinate2D(latitude: 48.105, longitude: 11.50) }
        let pts = rings(c).map { Array($0.joined()) } ?? []
        guard !pts.isEmpty else { return CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude) }
        return CLLocationCoordinate2D(latitude: pts.map(\.latitude).reduce(0, +) / Double(pts.count),
                                      longitude: pts.map(\.longitude).reduce(0, +) / Double(pts.count))
    }

    /// The area to show for a community: its boundary for cities, a tight view for neighborhoods, a wider one for clubs.
    private func region(for c: Community) -> MKCoordinateRegion {
        if let all = rings(c), case let pts = Array(all.joined()), let first = pts.first {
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
                if let all = rings(c) {
                    let joined = store.isJoined(c.id), focused = c.id == focusedID
                    ForEach(Array(all.enumerated()), id: \.offset) { _, pts in
                        MapPolygon(coordinates: pts)
                            .foregroundStyle(Palette.primary.opacity(focused ? 0.30 : (joined ? 0.22 : 0.06)))
                            .stroke(Palette.primary.opacity(focused || joined ? 1 : 0.55), lineWidth: focused ? 3 : 1.5)
                    }
                }
            }
            ForEach(mapDistricts.filter { store.isJoined($0.id) || $0.id == focusedID }) { c in
                if let all = rings(c), case let pts = Array(all.joined()), !pts.isEmpty {
                    Annotation("", coordinate: center(of: pts), anchor: .center) {
                        Text(c.name).font(.app(11, .bold)).foregroundStyle(Palette.primary)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Palette.surface.opacity(0.94), in: Capsule())
                            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                    }
                }
            }
            ForEach(mapCities) { c in
                if let all = rings(c) {
                    ForEach(Array(all.enumerated()), id: \.offset) { _, pts in
                        MapPolygon(coordinates: pts)
                            .foregroundStyle(Palette.primary.opacity(c.id == focusedID ? 0.22 : (store.isJoined(c.id) ? 0.16 : 0.07)))
                            .stroke(Palette.primary, lineWidth: c.id == focusedID ? 3.5 : 2.5)
                    }
                }
            }
            ForEach(mapCities) { c in
                Annotation("", coordinate: labelPosition(c), anchor: .center) {
                    Text(c.name).font(.app(11, .bold)).foregroundStyle(Palette.primary)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Palette.surface.opacity(0.94), in: Capsule())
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
                if !joined, let why = store.matches(community: c).first { ForYouPill(interest: why).padding(.top, 2) }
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
