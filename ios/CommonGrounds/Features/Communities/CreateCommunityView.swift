import SwiftUI
import MapKit

/// Create a community, or edit one (`editing`). The location is chosen on a map:
/// Other = drag the map under a fixed pin and size a circle. Place = search a city or district; its real
/// outline is shown and the type (City or Neighborhood) is worked out from what the place is.
struct CreateCommunityView: View {
    var editing: Community? = nil
    /// Called after the community was deleted from the edit screen.
    var onDeleted: (() -> Void)? = nil

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    private enum Mode: String, CaseIterable, Identifiable { case place = "Place", interest = "Other"; var id: String { rawValue } }
    @State private var mode: Mode = .place
    /// Set when the user corrects the automatically detected type of the picked place.
    @State private var kindOverride: CommunityKind?
    @State private var details = ""
    @State private var radiusKm = 1.5
    @State private var pinCenter = LocationProvider.fallback
    @State private var visibleLatSpan = 0.12
    @State private var camera: MapCameraPosition = .region(MKCoordinateRegion(
        center: LocationProvider.fallback, span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.16)))
    @State private var location = LocationProvider()
    @State private var centeredOnUser = false
    @State private var query = ""
    @State private var online: [PlaceResult] = []
    @State private var onlineQuery: String?
    @State private var searchOpen = false
    @State private var place: PlaceResult?
    @State private var searching = false
    @State private var searchMessage: String?
    @State private var autoName = ""
    @State private var confirmDelete = false
    @FocusState private var field: Field?
    private enum Field { case name, details, address }
    @State private var addressQuery = ""
    @State private var addressResults: [MKMapItem] = []
    @State private var addressSearching = false
    @State private var addressMessage: String?

    private var isInterest: Bool { mode == .interest }
    private var isLocked: Bool { editing?.isSeeded == true }
    /// The type of the community: Other (shown to people as "Other"), or the picked place's City / Neighborhood (detected, can be corrected).
    private var kind: CommunityKind {
        isInterest ? .interest : (kindOverride ?? place?.kind ?? editing?.kind ?? .neighborhood)
    }
    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }
    /// Matches among the areas bundled in the app: instant, updated on every keystroke.
    private var localResults: [PlaceResult] { PlaceSearch.bundled(trimmedQuery) }
    private var results: [PlaceResult] {
        let names = Set(localResults.map(\.name))
        return localResults + online.filter { !names.contains($0.name) }
    }
    private var showSearch: Bool { place == nil && (editing == nil || searchOpen) }
    /// A place needs to be picked when creating; when editing, the current location counts.
    private var hasLocation: Bool { isInterest || place != nil || editing != nil }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && hasLocation && duplicate == nil }

    /// An existing community that is the same as this one (see `Store.similarCommunity`).
    private var duplicate: Community? {
        // Editing: only when the name or the place was changed, so old data never blocks a description edit.
        if let editing, name == editing.name, place == nil { return nil }
        let center: CLLocationCoordinate2D? = isInterest ? pinCenter : place?.center
        guard isInterest || place != nil else { return nil }
        return store.similarCommunity(name: name, kind: kind, center: center, excluding: editing?.id)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    label("What kind of community?")
                    Picker("Kind", selection: $mode) { ForEach(Mode.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented).disabled(editing != nil)
                    Text(editing != nil ? "This can't be changed after creating."
                         : isInterest ? "Anything that isn't a city or district: a club, a hobby, a cause. You set a pin and a radius."
                                      : "A city or district, shown with its real outline. Like Giesing or Freising.")
                        .font(.app(12)).foregroundStyle(Palette.muted)

                    locationSection

                    label("Name")
                    TextField(isInterest ? "e.g. Sunday Runners" : "e.g. Milbertshofen Neighbors", text: $name)
                        .focused($field, equals: .name).submitLabel(.done).onSubmit { field = nil }.fieldStyle()
                    label("Description")
                    TextField("What is this community about?", text: $details, axis: .vertical).lineLimit(3...5)
                        .focused($field, equals: .details).submitLabel(.done)
                        // Return closes the keyboard (like the name field) instead of adding a line.
                        .onChange(of: details) {
                            if details.contains("\n") {
                                details = details.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                                field = nil
                            }
                        }
                        .fieldStyle()

                    if let duplicate { duplicateCard(duplicate) }

                    PrimaryButton(title: editing == nil ? "Create community" : "Save changes",
                                  symbol: editing == nil ? "plus.circle.fill" : "checkmark.circle.fill") { save() }
                        .disabled(!canSave).opacity(canSave ? 1 : 0.45)
                        .padding(.top, 8)

                    if let editing, !editing.isSeeded {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("Delete community", systemImage: "trash").font(.app(15, .semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .foregroundStyle(Palette.terracotta).padding(.top, 6)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.cream)
            .navigationTitle(editing == nil ? "New community" : "Edit community").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .confirmationDialog("Delete \(editing?.name ?? "this community")?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete community", role: .destructive) {
                    if let editing { store.deleteCommunity(editing.id) }
                    dismiss()
                    onDeleted?()
                }
            } message: {
                Text("It disappears for all \(editing?.members ?? 0) members, with its chat and events. This can't be undone.")
            }
        }
        .presentationDetents([.large])
        .onAppear(perform: setUp)
        .onChange(of: mode) { place = nil; kindOverride = nil; online = []; onlineQuery = nil; searchMessage = nil }
        .onChange(of: query) { online = []; onlineQuery = nil; searchMessage = nil }
        .onChange(of: location.coordinate?.latitude) { recenterOnUser() }
    }

    // MARK: Location

    @ViewBuilder private var locationSection: some View {
        if isLocked {
            HStack(spacing: 10) {
                Image(systemName: "lock.fill").foregroundStyle(Palette.muted)
                Text("The location of this community is fixed.").font(.app(14)).foregroundStyle(Palette.muted)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).card()
        } else if isInterest {
            label("Where is it centered?")
            HStack(spacing: 8) {
                TextField("Search an address, e.g. Arcisstraße 21", text: $addressQuery)
                    .focused($field, equals: .address).submitLabel(.search).onSubmit(searchAddress).fieldStyle()
                Button(action: searchAddress) {
                    Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 46, height: 46).background(Palette.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .disabled(addressQuery.trimmingCharacters(in: .whitespaces).isEmpty || addressSearching)
            }
            if addressSearching { ProgressView().frame(maxWidth: .infinity) }
            if let addressMessage { Text(addressMessage).font(.app(13)).foregroundStyle(Palette.terracotta) }
            ForEach(addressResults, id: \.self) { item in addressRow(item) }
            pinMap
            Text("Search an address or drag the map to move the pin. The slider goes as far as the outline fits on the map. Zoom out for a bigger radius; zooming in shrinks it to fit.")
                .font(.app(12)).foregroundStyle(Palette.muted)
            HStack {
                label("Radius")
                Spacer()
                Text("\(String(format: "%.1f", radiusKm)) km").font(.app(13, .bold)).foregroundStyle(Palette.primary)
            }
            Slider(value: radiusSlider, in: 0...1).tint(Palette.primary)
        } else {
            placeSection
        }
    }

    @ViewBuilder private var placeSection: some View {
        label("Which city or district?")
        if let place {
            selectedCard(name: place.name, subtitle: place.subtitle, kindLabel: editing == nil) {
                self.place = nil; kindOverride = nil; searchOpen = true
            }
        } else if let editing, !searchOpen {
            selectedCard(name: editing.name, subtitle: "Current location", kindLabel: false) { searchOpen = true }
        }
        if showSearch {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                TextField("Type a city or district, e.g. Giesing", text: $query)
                    .submitLabel(.search).onSubmit(searchOnline).autocorrectionDisabled()
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted) }
                }
            }
            .fieldStyle()
            ForEach(results) { r in resultRow(r) }
            if trimmedQuery.count >= 2 { onlineRow }
            if let searchMessage { Text(searchMessage).font(.app(13)).foregroundStyle(Palette.terracotta) }
            if trimmedQuery.isEmpty {
                Text("Start typing: districts of Munich show up right away.").font(.app(12)).foregroundStyle(Palette.muted)
            }
        }
        outlineMap
        footnote
    }

    /// The place that is picked: it stays visible, with its detected type and a way to change it.
    private func selectedCard(name: String, subtitle: String, kindLabel: Bool, change: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(Palette.primary)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.app(16, .bold))
                Text(subtitle).font(.app(12)).foregroundStyle(Palette.muted).lineLimit(2)
                if kindLabel {
                    Menu {
                        ForEach([CommunityKind.city, .neighborhood]) { k in
                            Button(k.rawValue, systemImage: k == kind ? "checkmark" : "") { kindOverride = k }
                        }
                    } label: {
                        Label("\(kind.rawValue) · change", systemImage: kind.symbol).font(.app(12, .semibold))
                    }
                }
            }
            Spacer(minLength: 4)
            Button("Change", action: change).font(.app(14, .bold)).foregroundStyle(Palette.primary)
        }
        .padding(12).card()
    }

    /// Searching OpenStreetMap needs an explicit tap: its public service doesn't allow search-as-you-type.
    @ViewBuilder private var onlineRow: some View {
        if searching {
            HStack(spacing: 10) { ProgressView(); Text("Searching online…").font(.app(14)).foregroundStyle(Palette.muted) }
                .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        } else if onlineQuery != trimmedQuery {
            Button(action: searchOnline) {
                HStack(spacing: 10) {
                    Image(systemName: "globe").foregroundStyle(Palette.primary)
                    Text("Search online for “\(trimmedQuery)”").font(.app(15, .semibold)).foregroundStyle(Palette.primary)
                    Spacer()
                }
                .padding(12).card()
            }
            .buttonStyle(.plain)
        }
    }

    /// The slider sets the radius, pinching only zooms; the circle is drawn at the true radius for the current zoom.
    private static let circleFraction = 0.7
    private static let mapHeight: CGFloat = 300

    /// Log scale 0.5-25 km. Moving it only resizes the circle; the map zoom and pin stay as they are.
    private var radiusSlider: Binding<Double> {
        Binding(
            get: { min(max(log(radiusKm / 0.5) / log(maxFitKm / 0.5), 0), 1) },
            set: { t in
                let r = 0.5 * pow(maxFitKm / 0.5, t)
                radiusKm = min(max(r < 5 ? (r * 10).rounded() / 10 : (r * 2).rounded() / 2, 0.5), maxFitKm)
            })
    }

    /// Largest radius whose whole outline is still visible on the map at the current zoom, capped at 100 km (the backend / DB limit).
    /// Zoom out to allow a bigger one.
    private var maxFitKm: Double {
        let metersPerPoint = max(visibleLatSpan * 111_320 / Self.mapHeight, 0.01)
        return min(max(Self.mapHeight * 0.45 * metersPerPoint / 1000, 0.6), 100)
    }

    private var pinMap: some View {
        // True size of the radius at the current zoom: zooming in/out changes the circle, never the radius.
        let metersPerPoint = max(visibleLatSpan * 111_320 / Self.mapHeight, 0.01)
        let diameter = min(radiusKm * 2000 / metersPerPoint, 3000)
        // Everything but the map is an overlay, so a huge circle can never change the card's layout.
        return Map(position: $camera) { UserAnnotation() }
            .simultaneousGesture(TapGesture().onEnded { hideKeyboard() })
            .onMapCameraChange(frequency: .continuous) {
                visibleLatSpan = $0.region.span.latitudeDelta
                // Zooming in shrinks the radius so the whole outline always stays visible.
                if radiusKm > maxFitKm { radiusKm = max((maxFitKm * 10).rounded(.down) / 10, 0.5) }
            }
            .onMapCameraChange(frequency: .onEnd) { pinCenter = $0.region.center }
            .mapControls { MapUserLocationButton(); MapCompass() }
            .frame(maxWidth: .infinity).frame(height: Self.mapHeight)
            .overlay {
                Circle().fill(Palette.primary.opacity(0.16))
                    .overlay(Circle().stroke(Palette.primary, lineWidth: 2))
                    .frame(width: diameter, height: diameter)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped().allowsHitTesting(false)
            }
            .overlay {
                Circle().fill(Palette.terracotta).frame(width: 16, height: 16)
                    .overlay(Circle().stroke(.white, lineWidth: 3))
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1).allowsHitTesting(false)
            }
            .overlay(alignment: .top) {
                Text("\(String(format: "%.1f", radiusKm)) km")
                    .font(.app(13, .bold)).padding(.horizontal, 10).padding(.vertical, 5)
                    .background(.thinMaterial, in: Capsule())
                    .padding(10).allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func addressRow(_ item: MKMapItem) -> some View {
        Button { pickAddress(item) } label: {
            HStack(spacing: 10) {
                Image(systemName: "mappin.circle.fill").foregroundStyle(Palette.primary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name ?? "Address").font(.app(15, .semibold)).foregroundStyle(.primary)
                    Text(item.placemark.title ?? "")
                        .font(.app(12)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer()
            }
            .padding(12).card()
        }
        .buttonStyle(.plain)
    }

    private func searchAddress() {
        let q = addressQuery.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, !addressSearching else { return }
        hideKeyboard()
        addressSearching = true; addressMessage = nil
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = q
        request.region = MKCoordinateRegion(center: pinCenter, span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5))
        Task {
            defer { addressSearching = false }
            do {
                let items = try await MKLocalSearch(request: request).start().mapItems
                addressResults = Array(items.prefix(4))
                if items.isEmpty { addressMessage = "No address found. Try adding the city." }
            } catch {
                addressResults = []
                addressMessage = "Couldn't find that address. Check your connection and try again."
            }
        }
    }

    private func hideKeyboard() {
        field = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func pickAddress(_ item: MKMapItem) {
        hideKeyboard()
        addressResults = []; addressMessage = nil
        addressQuery = item.name ?? addressQuery
        pinCenter = item.placemark.coordinate
        showCircle()
    }

    private var outlineMap: some View {
        let rings = place?.outline ?? (place == nil ? editing.flatMap { store.boundaries[$0.id] } : nil)
        // An older community without an outline shows its pin until a new place is picked.
        let pin: CLLocationCoordinate2D? = place == nil && rings == nil
            ? editing.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) } : nil
        return Map(position: $camera) {
            UserAnnotation()
            ForEach(Array((rings ?? []).enumerated()), id: \.offset) { _, ring in
                MapPolygon(coordinates: ring).foregroundStyle(Palette.primary.opacity(0.22)).stroke(Palette.primary, lineWidth: 3)
            }
            if let pin { Marker(editing?.name ?? "", coordinate: pin).tint(Palette.terracotta) }
        }
        .frame(height: 240).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            if place == nil && rings == nil && pin == nil {
                Text("Search for a place to see its outline").font(.app(13, .semibold)).foregroundStyle(Palette.muted)
                    .padding(8).background(.white.opacity(0.9), in: Capsule())
            }
        }
    }

    private var footnote: some View {
        Text("Outlines © OpenStreetMap contributors").font(.app(11)).foregroundStyle(Palette.muted)
    }

    private func resultRow(_ r: PlaceResult) -> some View {
        Button { pick(r) } label: {
            HStack(spacing: 10) {
                Image(systemName: "map.fill").foregroundStyle(Palette.primary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.name).font(.app(15, .semibold)).foregroundStyle(.primary)
                    Text((r.existing ? "Already a community · " : "") + r.kind.rawValue + " · " + r.subtitle)
                        .font(.app(12)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer()
            }
            .padding(12).card()
        }
        .buttonStyle(.plain)
    }

    private func duplicateCard(_ c: Community) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.terracotta)
            VStack(alignment: .leading, spacing: 4) {
                Text("“\(c.name)” already exists").font(.app(15, .bold))
                Text(store.isJoined(c.id) ? "You're already a member, so there's no need for a second one."
                                          : "Join it instead of starting another one.")
                    .font(.app(13)).foregroundStyle(Palette.muted)
                if !store.isJoined(c.id) {
                    Button("Join \(c.name)") { store.toggleCommunity(c.id); dismiss() }
                        .font(.app(14, .bold)).foregroundStyle(Palette.primary).padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12).card()
    }

    // MARK: Actions

    private func setUp() {
        if let c = editing {
            name = c.name; mode = c.kind == .interest ? .interest : .place; details = c.details
            radiusKm = max(0.5, (c.radiusMeters / 1000 * 2).rounded() / 2)
            pinCenter = CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude)
            if let rings = store.boundaries[c.id], !rings.isEmpty { fit(rings) } else { showCircle() }
            centeredOnUser = true
        } else {
            location.start()
            if let user = location.coordinate { pinCenter = user; centeredOnUser = true }
            showCircle()
        }
    }

    private func recenterOnUser() {
        guard editing == nil, !centeredOnUser, let user = location.coordinate else { return }
        centeredOnUser = true
        pinCenter = user
        showCircle()
    }

    /// Zooms so the radius circle fits with some room around it.
    private func showCircle() {
        let latSpan = max(2 * radiusKm * 1000 / (Self.circleFraction * 111_320), 0.01)
        withAnimation(.easeInOut(duration: 0.3)) {
            camera = .region(MKCoordinateRegion(center: pinCenter, span: MKCoordinateSpan(latitudeDelta: latSpan, longitudeDelta: latSpan * 1.3)))
        }
    }

    private func fit(_ rings: [[CLLocationCoordinate2D]]) {
        let pts = Array(rings.joined())
        guard let first = pts.first else { return }
        var minLat = first.latitude, maxLat = first.latitude, minLon = first.longitude, maxLon = first.longitude
        for p in pts { minLat = min(minLat, p.latitude); maxLat = max(maxLat, p.latitude); minLon = min(minLon, p.longitude); maxLon = max(maxLon, p.longitude) }
        withAnimation(.easeInOut(duration: 0.4)) {
            camera = .region(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2),
                span: MKCoordinateSpan(latitudeDelta: max((maxLat - minLat) * 1.4, 0.01), longitudeDelta: max((maxLon - minLon) * 1.4, 0.01))))
        }
    }

    private func searchOnline() {
        let q = trimmedQuery
        guard q.count >= 2, !searching, onlineQuery != q else { return }
        searching = true; searchMessage = nil
        Task {
            defer { searching = false }
            do {
                let found = try await PlaceSearch.search(q)
                guard q == trimmedQuery else { return }   // the text changed meanwhile
                online = found; onlineQuery = q
                if results.isEmpty { searchMessage = "Nothing with an outline found for “\(q)”. Try the official name." }
            } catch {
                guard q == trimmedQuery else { return }
                searchMessage = "Couldn't reach OpenStreetMap. Check your connection and try again."
            }
        }
    }

    private func pick(_ r: PlaceResult) {
        place = r; kindOverride = nil; searchMessage = nil; searchOpen = false
        if name.isEmpty || name == autoName { name = r.name }
        autoName = r.name
        fit(r.outline)
    }

    private func save() {
        let title = name.trimmingCharacters(in: .whitespaces)
        var target: CommunityLocation?
        if isInterest {
            target = CommunityLocation(latitude: pinCenter.latitude, longitude: pinCenter.longitude,
                                       radiusM: PlaceSearch.clamp(Int(radiusKm * 1000)), outline: nil)
        } else if let place {
            target = CommunityLocation(latitude: place.center.latitude, longitude: place.center.longitude,
                                       radiusM: place.radiusM, outline: place.outline)
        }
        if let editing {
            store.updateCommunity(editing.id, name: title, details: details, location: isLocked ? nil : target)
        } else if let target {
            store.createCommunity(name: title, kind: kind, details: details, location: target)
        }
        dismiss()
    }

    private func label(_ t: String) -> some View {
        Text(t).font(.app(13, .bold)).foregroundStyle(Palette.muted)
    }
}
