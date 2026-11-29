import SwiftUI
import MapKit
import PhotosUI

enum EventSort: String, CaseIterable, Identifiable {
    case forYou = "For you", soonest = "Date", popular = "Popular", nearest = "Distance"
    var id: String { rawValue }
    var symbol: String {
        switch self { case .forYou: return "heart"; case .soonest: return "clock"; case .popular: return "person.2"; case .nearest: return "location" }
    }
}

enum EventWhen: String, CaseIterable, Identifiable {
    case any = "Any time", today = "Today", week = "Next 7 days", month = "Next 30 days"
    var id: String { rawValue }
}

struct EventFilter: Equatable {
    var when: EventWhen = .any
    /// A single day picked in the calendar. Replaces the quick ranges above while it is set.
    var day: Date? = nil
    /// Only events organized by a verified charity.
    var charityOnly = false
    var count: Int { (when == .any ? 0 : 1) + (day == nil ? 0 : 1) + (charityOnly ? 1 : 0) }
}

struct EventsView: View {
    @Environment(Store.self) private var store
    @State private var filter = EventFilter()
    /// nil = the default order: "For you" once interests are known, otherwise by date.
    @State private var sortChoice: EventSort?
    private var defaultSort: EventSort { store.myInterests.isEmpty ? .soonest : .forYou }
    private var sort: EventSort { sortChoice ?? defaultSort }
    @State private var showFilter = false
    @State private var showCalendar = false
    #if DEBUG
    @State private var debugEvent: String?
    #endif
    @State private var query = ""
    @State private var scope = 0   // 0 all, 1 going, 2 organizing
    @State private var showCreate = false
    @State private var scrolling = false

    /// Pretend home location (Freimann) for the "Nearest" sort.
    private let home = CLLocation(latitude: 48.1965, longitude: 11.6100)
    private func km(_ e: Event) -> Double { CLLocation(latitude: e.latitude, longitude: e.longitude).distance(from: home) / 1000 }

    private var events: [Event] {
        let now = Date(), cal = Calendar.current
        var list = store.events.filter { $0.status == .upcoming && store.active.contains($0.communityID) }
        switch scope {
        case 1: list = list.filter { $0.attendeeIDs.contains(store.meID) }
        case 2: list = list.filter { $0.organizerID == store.meID }
        default: break
        }
        // search, filters and sorting only apply to the "All" list
        if scope == 0, !query.isEmpty { list = list.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.place.localizedCaseInsensitiveContains(query) } }
        if scope == 0, let day = filter.day { list = list.filter { cal.isDate($0.date, inSameDayAs: day) } }
        if scope == 0, filter.charityOnly { list = list.filter(\.organizerIsCharity) }
        switch scope == 0 ? filter.when : .any {
        case .any: break
        case .today: list = list.filter { cal.isDateInToday($0.date) }
        case .week: list = list.filter { $0.date <= cal.date(byAdding: .day, value: 7, to: now)! }
        case .month: list = list.filter { $0.date <= cal.date(byAdding: .day, value: 30, to: now)! }
        }
        switch scope == 0 ? sort : .soonest {
        case .forYou:
            // events that match what I picked at sign-up first (most matches), then the soonest
            let hits = Dictionary(uniqueKeysWithValues: list.map { ($0.id, store.matches(event: $0).count) })
            return list.sorted { hits[$0.id]! != hits[$1.id]! ? hits[$0.id]! > hits[$1.id]! : $0.date < $1.date }
        case .soonest: return list.sorted { $0.date < $1.date }
        case .popular: return list.sorted { $0.attendeeIDs.count > $1.attendeeIDs.count }
        case .nearest: return list.sorted { km($0) < km($1) }
        }
    }

    var body: some View {
        NavigationStack {
            ScreenFrame {
                ZStack(alignment: .bottomTrailing) {
                    VStack(spacing: 0) {
                        controls
                        ScrollView {
                            LazyVStack(spacing: 14) {
                                if events.isEmpty {
                                    switch scope {
                                    case 1: EmptyState(symbol: "calendar", title: "Not going anywhere yet", message: "Join an event to see it here.")
                                    case 2: EmptyState(symbol: "megaphone", title: "Nothing planned yet", message: "Tap + to organize something for your neighbors.")
                                    default: EmptyState(symbol: "calendar.badge.exclamationmark", title: "No events match",
                                                        message: filter.count > 0 ? "Try removing a filter." : "Be the first to organize something for your neighbors.")
                                    }
                                }
                                ForEach(events) { e in
                                    EventCard(eventID: e.id, distance: sort == .nearest ? String(format: "%.1f km", km(e)) : nil,
                                              forYou: scope == 0 ? store.matches(event: e).first : nil)
                                }
                            }
                            .padding(.top, 2).padding(.bottom, 80)
                            .trackScrollOffset()
                            .animation(nil, value: scope)
                        }
                    }
                    FAB(label: "New event", hidden: scrolling) { showCreate = true }
                }
                .onScrollActivity($scrolling)
            }
            .navigationDestination(for: String.self) { EventDetailView(eventID: $0) }
            .navigationDestination(isPresented: $showCreate) { CreateEventView() }
            #if DEBUG
            // `-openEvent <id>` / `-openEventFilter YES` (simulator checks)
            .navigationDestination(item: $debugEvent) { EventDetailView(eventID: $0) }
            .task {
                let d = UserDefaults.standard
                if let id = d.string(forKey: "openEvent") { debugEvent = id }
                if d.bool(forKey: "openEventFilter") { showCalendar = true; try? await Task.sleep(for: .seconds(1)); showFilter = true }
            }
            #endif
        }
    }

    private var filtersActive: Bool { filter.count > 0 || sort != defaultSort }

    private var controls: some View {
        ScopeHeader(titles: ["All", "I'm going", "I'm planning"], selection: $scope,
                    searchPlaceholder: "Search events", query: $query,
                    filtersActive: filtersActive, onClear: { filter = EventFilter(); sortChoice = nil }) {
            Button { showFilter = true } label: { FilterIcon(active: filtersActive) }
                .buttonStyle(.plain)
                .popover(isPresented: $showFilter) { eventFilter }
        } pills: {
            if sort != defaultSort { Pill(text: sort.rawValue, symbol: sort.symbol) }
            if filter.when != .any { Pill(text: filter.when.rawValue, symbol: "clock") }
            if filter.charityOnly { Pill(text: "Charity", symbol: "heart.fill") }
            if let day = filter.day { Pill(text: day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)), symbol: "calendar") }
        }
    }

    /// Sort, quick time ranges and a calendar for one specific day. Changes apply live.
    private var eventFilter: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Filter").font(.sectionTitle).foregroundStyle(Palette.ink)
                Spacer()
                Button("Clear") { withAnimation(.snappy) { filter = EventFilter(); sortChoice = nil; showCalendar = false } }
                    .font(.app(13, .semibold)).foregroundStyle(filtersActive ? Palette.primary : Palette.muted.opacity(0.4))
                    .disabled(!filtersActive)
            }
            FieldLabel(title: "Sort by") {
                FlowLayout(spacing: 8) {
                    ForEach(EventSort.allCases.filter { $0 != .forYou || !store.myInterests.isEmpty }) { o in
                        FilterChip(title: o.rawValue, symbol: o.symbol, selected: sort == o) { sortChoice = o }
                    }
                }
            }
            FieldLabel(title: "When") {
                FlowLayout(spacing: 8) {
                    ForEach(EventWhen.allCases) { w in
                        FilterChip(title: w.rawValue, selected: filter.when == w && filter.day == nil) { filter.when = w; filter.day = nil }
                    }
                    FilterChip(title: filter.day.map { $0.formatted(.dateTime.day().month(.abbreviated)) } ?? "Pick a date",
                               symbol: "calendar", selected: filter.day != nil || showCalendar) {
                        withAnimation(.snappy) { showCalendar.toggle() }
                    }
                }
            }
            FieldLabel(title: "Organizer") {
                FlowLayout(spacing: 8) {
                    FilterChip(title: "Charity events only", symbol: "heart.fill", selected: filter.charityOnly) { filter.charityOnly.toggle() }
                }
            }
            if showCalendar {
                DatePicker("", selection: Binding(get: { filter.day ?? Date() }, set: { filter.day = $0; filter.when = .any }),
                           in: Date()..., displayedComponents: .date)
                    .datePickerStyle(.graphical).labelsHidden().tint(Palette.primary)
            }
        }
        .padding(16).frame(width: 330)
        .presentationCompactAdaptation(.popover)
    }
}

struct EventCard: View {
    @Environment(Store.self) private var store
    let eventID: String
    var distance: String? = nil
    /// The interest that made this event show up ("For you").
    var forYou: Interest? = nil

    var body: some View {
        if let e = store.event(eventID) {
            let going = e.attendeeIDs.contains(store.meID)
            // The card is two siblings: the tappable top (opens the event) and the bottom row with the
            // Join button, which is NOT inside the NavigationLink, so a tap there can never open the event.
            VStack(alignment: .leading, spacing: 0) {
                NavigationLink(value: e.id) {
                    VStack(alignment: .leading, spacing: 0) {
                        ZStack {
                            FilledImage(name: e.coverName)
                            LinearGradient(colors: [.black.opacity(0.35), .clear, .black.opacity(0.15)], startPoint: .top, endPoint: .bottom)
                            VStack {
                                HStack(alignment: .top) {
                                    // date and time in one badge, so the card does not say it twice
                                    VStack(spacing: 0) {
                                        Text(e.date.dayNumber).font(.app(22, .heavy))
                                        Text(e.date.monthShort).font(.app(11, .bold))
                                        Rectangle().fill(.black.opacity(0.12)).frame(width: 28, height: 1).padding(.vertical, 5)
                                        Text(e.date.timeLabel).font(.app(12, .bold)).foregroundStyle(Palette.primary)
                                    }
                                    .foregroundStyle(.black).frame(width: 58).padding(.vertical, 9)
                                    .background(Color.white, in: RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
                                    Spacer()
                                    if let forYou { ForYouPill(interest: forYou, onImage: true) }
                                }
                                Spacer()
                            }
                            .padding(12)
                        }
                        .frame(height: 140)

                        VStack(alignment: .leading, spacing: 8) {
                            Text(e.title).font(.cardTitle).foregroundStyle(Palette.ink)
                                .multilineTextAlignment(.leading)
                            HStack(spacing: 4) {
                                Image(systemName: "mappin.and.ellipse")
                                Text(e.place).lineLimit(1)
                            }
                            .font(.app(13)).foregroundStyle(Palette.muted)
                            HStack {
                                Pill(text: store.community(e.communityID)?.name ?? "", symbol: store.community(e.communityID)?.symbol,
                                     tint: store.community(e.communityID)?.tint ?? Palette.primary)
                                Spacer()
                                if let distance {
                                    Label(distance, systemImage: "location.fill").font(.app(13, .semibold)).foregroundStyle(Palette.muted)
                                }
                            }
                        }
                        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack {
                    AvatarStack(users: e.attendeeIDs.map { store.user($0) }, size: 28)
                    Text("\(e.attendeeIDs.count) going").font(.app(13)).foregroundStyle(Palette.muted)
                    Spacer()
                    if e.status == .upcoming {
                        Button { withAnimation(.snappy) { store.toggleAttend(e.id) } } label: {
                            Text(going ? "Going ✓" : "Join")
                                .font(.app(14, .bold))
                                .foregroundStyle(going ? Palette.primary : Palette.onPrimary)
                                .padding(.horizontal, 18).padding(.vertical, 9)
                                .background(going ? Palette.primary.opacity(0.12) : Palette.primary, in: Capsule())
                                .padding(8).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Pill(text: e.posted ? "Posted" : "Completed", symbol: "checkmark.seal.fill", tint: Palette.moss)
                    }
                }
                .padding(.horizontal, 14).padding(.bottom, 6).padding(.top, 2)
            }
            .card()
            .padding(.horizontal, 16)
        }
    }
}

struct EventDetailView: View {
    @Environment(Store.self) private var store
    let eventID: String
    @State private var showPost = false

    var body: some View {
        if let e = store.event(eventID) {
            Group {
                if e.posted { newsDetail(e) } else { eventDetail(e) }
            }
            .background(Palette.cream)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showPost) { PostEventSheet(event: e) }
        }
    }

    // MARK: News detail (posted events)

    private func newsDetail(_ e: Event) -> some View {
        let going = e.attendeeIDs.contains(store.meID)
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoCarousel(event: e)
                    photoRow(e, canAdd: going).padding(.horizontal, 16)
                }

                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(e.title).font(.screenTitle).foregroundStyle(Palette.ink)
                        HStack(spacing: 6) {
                            Text(store.community(e.communityID)?.name ?? "").font(.app(14, .semibold)).foregroundStyle(Palette.primary)
                            Text("·").foregroundStyle(Palette.muted)
                            Text("\(e.date.dayLabel) · \(e.postedAt?.ago ?? "")").font(.app(14)).foregroundStyle(Palette.muted)
                        }
                    }

                    ReactionBar(eventID: e.id)

                    VStack(alignment: .leading, spacing: 12) {
                        if !e.caption.isEmpty {
                            Text(e.caption).font(.app(19, .semibold)).foregroundStyle(Palette.ink).lineSpacing(3)
                        }
                        let body = e.story.isEmpty ? e.details : e.story
                        if !body.isEmpty {
                            Text(body).font(.app(16)).foregroundStyle(Palette.ink.opacity(0.85)).lineSpacing(5)
                        }
                    }

                    attendees(e)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Where it happened").font(.sectionTitle).foregroundStyle(Palette.ink)
                        InfoRow(symbol: "mappin.and.ellipse", text: e.place)
                        mapView(e)
                    }

                    if going {
                        PrimaryButton(title: "Open event chat", symbol: "bubble.left.and.bubble.right.fill", filled: false) { store.openChat(e.chatID) }
                    } else {
                        HStack(spacing: 10) {
                            Image(systemName: "lock.fill").foregroundStyle(Palette.muted)
                            Text("Only people who joined this event can add photos and see the event chat.")
                                .font(.app(14)).foregroundStyle(Palette.muted)
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.sand, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 30)
        }
        .ignoresSafeArea(edges: .top)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func photoRow(_ e: Event, canAdd: Bool) -> some View {
        HStack {
            Text("\(e.photos.count) photos").font(.app(14, .semibold)).foregroundStyle(Palette.muted)
            Spacer()
            if canAdd { AddPhotosButton(eventID: e.id) }
        }
    }

    // MARK: Event detail (upcoming / not yet posted)

    private func eventDetail(_ e: Event) -> some View {
        DetailScaffold {
            hero(e)
        } content: {
            Text(e.title).font(.screenTitle).foregroundStyle(Palette.ink)
            infoRows(e)
            Text(e.details).font(.app(16)).foregroundStyle(Palette.ink).lineSpacing(4)
            mapView(e)
            attendees(e)
            actions(e)
        }
        .toolbar {
            // in the top bar, in line with the back arrow (a real bar item, so it always receives taps)
            if e.status == .upcoming { ToolbarItem(placement: .topBarTrailing) { joinButton(e) } }
        }
    }

    /// Join / Going on the picture, so it is the first thing you see on an event.
    private func joinButton(_ e: Event) -> some View {
        let going = e.attendeeIDs.contains(store.meID)
        return Button { withAnimation(.snappy) { store.toggleAttend(e.id) } } label: {
            // text only: the top bar turns a Label into just its icon
            Text(going ? "Going ✓" : "Join")
                .font(.app(15, .bold))
                .foregroundStyle(going ? Palette.primary : Palette.onPrimary)
                .padding(.horizontal, 8)
        }
        .buttonStyle(.borderedProminent)
        .tint(going ? Palette.surface : Palette.primary)
        .buttonBorderShape(.capsule)
    }

    private func hero(_ e: Event) -> some View {
        ZStack(alignment: .bottomLeading) {
            FilledImage(name: e.coverName)
            LinearGradient(colors: [.black.opacity(0.35), .clear, .black.opacity(0.15)], startPoint: .top, endPoint: .bottom)
        }
    }

    private func infoRows(_ e: Event) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            InfoRow(symbol: "calendar", text: "\(e.date.dayLabel) · \(e.date.timeLabel)")
            InfoRow(symbol: "mappin.and.ellipse", text: e.place)
            InfoRow(symbol: store.community(e.communityID)?.symbol ?? "leaf.fill", text: store.community(e.communityID)?.name ?? "")
            PersonRow(user: store.user(e.organizerID), label: "Organized by",
                      onMessage: e.organizerID == store.meID ? nil : { store.openDirectChat(with: e.organizerID) })
        }
    }

    private func mapView(_ e: Event) -> some View {
        let coord = CLLocationCoordinate2D(latitude: e.latitude, longitude: e.longitude)
        return Map(initialPosition: .region(MKCoordinateRegion(center: coord, span: MKCoordinateSpan(latitudeDelta: 0.012, longitudeDelta: 0.012)))) {
            Marker(e.place, systemImage: e.type.symbol, coordinate: coord).tint(Palette.terracotta)
        }
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .allowsHitTesting(false)
    }

    private func attendees(_ e: Event) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(e.status == .upcoming ? "Who's coming (\(e.attendeeIDs.count))" : "Who took part (\(e.attendeeIDs.count))")
                .font(.sectionTitle).foregroundStyle(Palette.ink)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(e.attendeeIDs, id: \.self) { id in
                        VStack(spacing: 4) {
                            AvatarView(user: store.user(id), size: 48)
                            Text(store.user(id).firstName).font(.app(12)).foregroundStyle(Palette.muted)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func actions(_ e: Event) -> some View {
        let going = e.attendeeIDs.contains(store.meID)
        let organizer = e.organizerID == store.meID
        VStack(spacing: 10) {
            if e.status == .upcoming {
                if going { PrimaryButton(title: "Open group chat", symbol: "bubble.left.and.bubble.right.fill", filled: false) { store.openChat(e.chatID) } }
                if organizer {
                    PrimaryButton(title: "Mark as completed", symbol: "checkmark.seal.fill", filled: false) {
                        withAnimation { store.markCompleted(e.id) }
                    }
                }
            } else if e.status == .completed && !e.posted && organizer {
                PrimaryButton(title: "Post to newsfeed", symbol: "paperplane.fill") { showPost = true }
            } else {
                Pill(text: "Completed. Waiting for the organizer to post.", symbol: "clock.fill", tint: Palette.muted)
            }
        }
    }
}

/// Full-width, swipeable photo header with a counter (like Airbnb's listing page).
/// A tap opens the full-screen viewer.
struct PhotoCarousel: View {
    let event: Event
    @State private var page = 0
    @State private var viewer: ViewerStart?

    struct ViewerStart: Identifiable { let id = UUID(); let index: Int }

    var body: some View {
        TabView(selection: $page) {
            ForEach(Array(event.photos.enumerated()), id: \.element.id) { i, p in
                PhotoTileView(tile: p)
                    .contentShape(Rectangle())
                    .onTapGesture { viewer = ViewerStart(index: i) }
                    .tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(height: 400)
        .overlay(alignment: .bottomTrailing) {
            Text("\(page + 1) / \(event.photos.count)")
                .font(.app(13, .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(.black.opacity(0.55), in: Capsule())
                .padding(14)
        }
        .fullScreenCover(item: $viewer) { v in
            PhotoViewer(photos: event.photos, start: v.index)
        }
    }
}

struct PhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let photos: [PhotoTile]
    @State var index: Int

    init(photos: [PhotoTile], start: Int) {
        self.photos = photos
        _index = State(initialValue: start)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { i, p in
                    Group {
                        if let url = p.url { RemoteImage(url: url, fit: true) { ProgressView().tint(.white) } }
                        else if let img = p.uiImage { Image(uiImage: img).resizable().scaledToFit() }
                        else if let name = p.imageName { Image(name).resizable().scaledToFit() }
                        else { PhotoTileView(tile: p).aspectRatio(1, contentMode: .fit) }
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 38, height: 38).background(.white.opacity(0.18), in: Circle())
                }
                Spacer()
                Text("\(index + 1) / \(photos.count)").font(.app(14, .semibold)).foregroundStyle(.white)
                Spacer()
                Color.clear.frame(width: 38, height: 38)
            }
            .padding(.horizontal, 16).padding(.top, 8)
        }
    }
}

struct PostEventSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let event: Event
    @State private var metric: String?
    @State private var amount = ""
    @State private var caption = ""
    @State private var story = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Share the result with your community. Everyone who took part can add photos afterwards.")
                        .font(.app(15)).foregroundStyle(Palette.muted)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(event.photos) { PhotoTileView(tile: $0).frame(width: 96, height: 96).clipShape(RoundedRectangle(cornerRadius: 14)) }
                        }
                    }

                    field("What did you achieve?", hint: "Pick what you measured and how much. Optional.") {
                        VStack(alignment: .leading, spacing: 8) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack {
                                    ForEach(store.impactTags) { t in
                                        FilterChip(title: t.name, symbol: t.symbol, selected: metric == t.slug) {
                                            metric = metric == t.slug ? nil : t.slug
                                        }
                                    }
                                }
                            }
                            if let unit = store.impactTags.first(where: { $0.slug == metric })?.unit {
                                TextField("How many \(unit)?", text: $amount).keyboardType(.decimalPad).fieldStyle()
                            }
                        }
                    }
                    field("Short description", hint: "Shown in the newsfeed · \(caption.count)/140") {
                        TextField("One or two sentences", text: $caption, axis: .vertical).lineLimit(2...3)
                            .onChange(of: caption) { if caption.count > 140 { caption = String(caption.prefix(140)) } }
                            .fieldStyle()
                    }
                    field("Your story", hint: "Shown on the news page. Tell what happened.") {
                        TextField("What was the day like? Who helped? What's next?", text: $story, axis: .vertical)
                            .lineLimit(6...14).fieldStyle()
                    }

                    PrimaryButton(title: "Post to newsfeed", symbol: "paperplane.fill") {
                        let value = Double(amount.replacingOccurrences(of: ",", with: ".")).flatMap { $0 > 0 ? $0 : nil }
                        let impact = metric.flatMap { m in value.map { (slug: m, amount: $0) } }
                        store.post(event.id, impact: impact, caption: caption, story: story); dismiss()
                    }
                    .padding(.top, 4)
                }
                .padding(16)
            }
            .background(Palette.cream)
            .navigationTitle("Post event").navigationBarTitleDisplayMode(.inline)
            .toolbar { CloseToolbarButton { dismiss() } }
        }
        .presentationDetents([.large])
    }

    private func field<C: View>(_ title: String, hint: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.app(13, .bold)).foregroundStyle(Palette.ink)
            content()
            Text(hint).font(.app(12)).foregroundStyle(Palette.muted)
        }
    }
}

/// Pushed screen with the same layout as "New request": coloured banner, big title, icon rows, pinned button.
struct CreateEventView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var communityID = ""
    @State private var type: EventType = .cleanup
    @State private var date = Calendar.current.date(byAdding: .day, value: 7, to: Date())!
    @State private var place = ""
    @State private var details = ""
    @FocusState private var titleFocused: Bool

    private var canPost: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CreateHero(symbol: type.symbol, colors: type.gradient)
                VStack(alignment: .leading, spacing: 22) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(EventType.allCases) { t in FilterChip(title: t.rawValue, symbol: t.symbol, selected: type == t) { type = t } }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.horizontal, -16)

                    TextField("What are you organizing?", text: $title, axis: .vertical)
                        .font(.screenTitle).foregroundStyle(Palette.ink).focused($titleFocused).lineLimit(1...3)

                    VStack(alignment: .leading, spacing: 4) {
                        CreateRow(symbol: "calendar") {
                            DatePicker("", selection: $date, in: Date()...).labelsHidden().datePickerStyle(.compact).tint(Palette.primary)
                            Spacer(minLength: 0)
                        }
                        CreateRow(symbol: "mappin.and.ellipse") { TextField("Where? Meeting point", text: $place) }
                    }

                    FieldLabel(title: "Post in") { CommunityPicker(selection: $communityID) }

                    DescriptionBox(placeholder: "What should people know or bring?", text: $details)
                }
                .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 24)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.cream)
        .navigationTitle("New event").navigationBarTitleDisplayMode(.inline)
        .createBottomBar("Create event", symbol: "calendar.badge.plus", enabled: canPost) {
            store.createEvent(title: title.trimmingCharacters(in: .whitespaces), communityID: communityID, type: type, date: date, place: place, details: details)
            dismiss()
        }
        .onAppear { titleFocused = true }
    }
}

/// Picks up to 5 photos from the library and adds them to an event (uploaded in live mode).
struct AddPhotosButton: View {
    @Environment(Store.self) private var store
    let eventID: String
    @State private var items: [PhotosPickerItem] = []

    var body: some View {
        PhotosPicker(selection: $items, maxSelectionCount: 5, matching: .images) {
            Label("Add photo", systemImage: "camera")
                .font(.app(13, .semibold)).foregroundStyle(Palette.ink)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Palette.sand, in: Capsule())
        }
        .buttonStyle(.plain)
        .onChange(of: items) {
            guard !items.isEmpty else { return }
            let picked = items
            items = []
            Task {
                var images: [UIImage] = []
                for item in picked {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        images.append(image)
                    }
                }
                if !images.isEmpty { withAnimation { store.addPhotos(eventID, images: images) } }
            }
        }
    }
}
