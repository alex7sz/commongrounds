import SwiftUI
import MapKit
import PhotosUI

/// Create an event, or edit a planned one (`editing`). Everything is on one page: what, what kind, details,
/// when, where, places, photos. The pinned button at the bottom saves.
struct EventFormView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var editing: Event? = nil

    @State private var title = ""
    /// Nothing is preselected: the organizer picks the kind of event.
    @State private var type: EventType?
    @State private var details = ""
    // next week at 18:00: a usual time for a meet-up, not the minute the form was opened
    @State private var date: Date = {
        let inAWeek = Calendar.current.date(byAdding: .day, value: 7, to: Date())!
        return Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: inAWeek) ?? inAWeek
    }()
    @State private var place = ""
    @State private var coordinate: CLLocationCoordinate2D?
    @State private var limited = false
    @State private var capacity = 10
    @State private var communityID = ""
    @State private var images: [UIImage] = []
    /// While editing: the photos the event has now, in the order they will be saved (first = cover).
    @State private var kept: [PhotoTile] = []
    @State private var picked: [PhotosPickerItem] = []
    @State private var search = MeetingPointSearch()
    @State private var loaded = false
    @FocusState private var focus: Field?
    private enum Field { case title, place }

    private var cleanTitle: String { title.trimmingCharacters(in: .whitespaces) }
    /// When editing, nobody who already joined may be pushed out.
    private var minCapacity: Int { max(1, editing?.joinedCount ?? 1) }
    private var communityCenter: CLLocationCoordinate2D? {
        store.community(editing?.communityID ?? communityID).map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
    }
    private var canSave: Bool { !cleanTitle.isEmpty && type != nil && (editing != nil || !communityID.isEmpty) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 24) {
                    TextField("What are you organizing?", text: $title, axis: .vertical)
                        .font(.screenTitle).foregroundStyle(Palette.ink).focused($focus, equals: .title).lineLimit(1...3)

                    FieldLabel(title: "What kind of event?") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(EventType.allCases) { t in
                                    FilterChip(title: t.rawValue, symbol: t.symbol, selected: type == t) { type = t }
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                        .padding(.horizontal, -16)
                    }

                    DescriptionBox(placeholder: "What should people know or bring?", text: $details)

                    whenAndWhere
                    placesLimit

                    if editing == nil { FieldLabel(title: "Post in") { CommunityPicker(selection: $communityID) } }

                    photoSection
                }
                .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 24)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.cream)
        .navigationTitle(editing == nil ? "New event" : "Edit event").navigationBarTitleDisplayMode(.inline)
        .createBottomBar(editing == nil ? "Create event" : "Save changes",
                         symbol: editing == nil ? "calendar.badge.plus" : "checkmark", enabled: canSave, action: save)
        .onAppear(perform: load)
        .onChange(of: picked) { loadPicked() }
    }

    // MARK: Sections

    /// The banner on top: the cover photo once there is one, otherwise the colored banner. The button adds photos.
    private var hero: some View {
        ZStack(alignment: .bottomTrailing) {
            if let tile = kept.first {
                Color.clear.overlay { PhotoTileView(tile: tile) }.clipped()
            } else if let image = images.first {
                Color.clear.overlay(Image(uiImage: image).resizable().scaledToFill()).clipped()
            } else {
                CreateHero(symbol: type?.symbol ?? "calendar.badge.plus",
                           colors: type?.gradient ?? (Palette.primary, Palette.primary.opacity(0.65)))
            }
            if images.count < 5 {
                PhotosPicker(selection: $picked, maxSelectionCount: 5 - images.count, matching: .images) {
                    Label(kept.isEmpty && images.isEmpty ? "Add photos" : "Add more", systemImage: "camera.fill")
                        .font(.app(14, .bold))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .photoBadge()
                }
                .buttonStyle(.plain)
                .padding(12)
            }
        }
        .frame(height: 180).clipped()
    }

    private var whenAndWhere: some View {
        VStack(alignment: .leading, spacing: 4) {
            CreateRow(symbol: "calendar") {
                DatePicker("", selection: $date, in: min(Date(), editing?.date ?? Date())...).labelsHidden()
                    .datePickerStyle(.compact).tint(Palette.primary)
                Spacer(minLength: 0)
            }
            CreateRow(symbol: "mappin.and.ellipse") {
                TextField("Where? Search or type a meeting point", text: $place)
                    .focused($focus, equals: .place)
                    .onChange(of: place) { if focus == .place { coordinate = nil; search.update(query: place, near: communityCenter) } }
                if coordinate != nil { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.primary) }
            }
            ForEach(search.suggestions, id: \.self) { s in
                Button { pick(s) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.title).font(.app(15, .semibold)).foregroundStyle(Palette.ink)
                        if !s.subtitle.isEmpty { Text(s.subtitle).font(.app(13)).foregroundStyle(Palette.muted) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8).padding(.leading, 36)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var placesLimit: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Limit how many people can join", isOn: $limited.animation()).tint(Palette.primary).font(.app(15))
            if limited {
                Stepper(value: $capacity, in: minCapacity...200) {
                    Text("\(capacity) people (you not counted)").font(.app(15, .semibold)).foregroundStyle(Palette.ink)
                }
            }
        }
    }

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !kept.isEmpty {
                FieldLabel(title: "Current photos · the first one is the cover") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(kept.enumerated()), id: \.element.id) { i, tile in keptPhoto(i, tile) }
                        }
                    }
                }
            }
            if !images.isEmpty { FieldLabel(title: kept.isEmpty ? "Photos · the first one is the cover" : "New photos") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(images.enumerated()), id: \.offset) { i, image in
                            Image(uiImage: image).resizable().scaledToFill().frame(width: 96, height: 96)
                                .clipShape(RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
                                .overlay(alignment: .topTrailing) {
                                    Button { images.remove(at: i) } label: {
                                        Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, .black.opacity(0.6)).padding(4)
                                    }
                                    .accessibilityLabel("Remove photo")
                                }
                        }
                    }
                }
            } }
        }
    }

    /// One existing photo while editing: move it left or right (the first is the cover) or remove it.
    private func keptPhoto(_ i: Int, _ tile: PhotoTile) -> some View {
        VStack(spacing: 6) {
            PhotoTileView(tile: tile).frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    Button { withAnimation { kept.removeAll { $0.id == tile.id } } } label: {
                        Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .black.opacity(0.6)).padding(4)
                    }
                    .accessibilityLabel("Remove photo")
                }
                .overlay(alignment: .bottomLeading) {
                    if i == 0 {
                        Text("Cover").font(.app(11, .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 7).padding(.vertical, 3).background(Palette.primary, in: Capsule()).padding(5)
                    }
                }
            HStack(spacing: 18) {
                Button { move(i, by: -1) } label: { Image(systemName: "arrow.left") }.disabled(i == 0)
                    .accessibilityLabel("Move photo earlier")
                Button { move(i, by: 1) } label: { Image(systemName: "arrow.right") }.disabled(i == kept.count - 1)
                    .accessibilityLabel("Move photo later")
            }
            .font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.primary)
        }
    }

    private func move(_ i: Int, by delta: Int) {
        let j = i + delta
        guard kept.indices.contains(j) else { return }
        withAnimation { kept.swapAt(i, j) }
    }

    // MARK: Actions

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let e = editing {
            title = e.title; type = e.type; details = e.details; date = e.date
            place = e.place == "To be announced" ? "" : e.place
            limited = e.capacity != nil
            capacity = max(e.capacity ?? 10, minCapacity)
            communityID = e.communityID
            kept = e.photos
        } else {
            focus = .title
        }
    }

    private func pick(_ s: MKLocalSearchCompletion) {
        Task {
            guard let hit = await search.resolve(s) else { return }
            place = hit.name
            coordinate = hit.coordinate
            search.clear()
            focus = nil
        }
    }

    private func loadPicked() {
        guard !picked.isEmpty else { return }
        let items = picked
        picked = []
        Task {
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { images.append(image) }
            }
        }
    }

    private func save() {
        focus = nil
        guard let type else { return }
        let limit = limited ? capacity : nil
        if let e = editing {
            store.updateEventDetails(e.id, title: cleanTitle, type: type, date: date, place: place, details: details,
                                     coordinate: coordinate, capacity: limit)
            store.updateEventPhotos(e.id, keep: kept, images: images)
        } else {
            store.createEvent(title: cleanTitle, communityID: communityID, type: type, date: date, place: place, details: details,
                              coordinate: coordinate, capacity: limit, images: images)
        }
        dismiss()
    }
}
