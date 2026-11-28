import SwiftUI
import MapKit

enum EventSort: String, CaseIterable, Identifiable {
    case soonest = "Date", popular = "Popular", nearest = "Distance"
    var id: String { rawValue }
    var symbol: String {
        switch self { case .soonest: return "clock"; case .popular: return "person.2"; case .nearest: return "location" }
    }
}

enum EventWhen: String, CaseIterable, Identifiable {
    case any = "Any time", today = "Today", week = "Next 7 days", month = "Next 30 days"
    var id: String { rawValue }
}

struct EventFilter: Equatable {
    var types: Set<EventType> = []
    var when: EventWhen = .any
    var goingOnly = false
    var organizingOnly = false
    var charityOnly = false
    var count: Int { (types.isEmpty ? 0 : 1) + (when == .any ? 0 : 1) + (goingOnly ? 1 : 0) + (organizingOnly ? 1 : 0) + (charityOnly ? 1 : 0) }
}

struct EventsView: View {
    @Environment(Store.self) private var store
    @State private var filter = EventFilter()
    @State private var sort: EventSort = .soonest
    @State private var showFilter = false
    @State private var query = ""
    @State private var showCreate = false

    /// Pretend home location (Freimann) for the "Nearest" sort.
    private let home = CLLocation(latitude: 48.1965, longitude: 11.6100)
    private func km(_ e: Event) -> Double { CLLocation(latitude: e.latitude, longitude: e.longitude).distance(from: home) / 1000 }

    private var events: [Event] {
        let now = Date(), cal = Calendar.current
        var list = store.events.filter { $0.status == .upcoming && store.active.contains($0.communityID) }
        if !query.isEmpty { list = list.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.place.localizedCaseInsensitiveContains(query) } }
        if !filter.types.isEmpty { list = list.filter { filter.types.contains($0.type) } }
        switch filter.when {
        case .any: break
        case .today: list = list.filter { cal.isDateInToday($0.date) }
        case .week: list = list.filter { $0.date <= cal.date(byAdding: .day, value: 7, to: now)! }
        case .month: list = list.filter { $0.date <= cal.date(byAdding: .day, value: 30, to: now)! }
        }
        if filter.goingOnly { list = list.filter { $0.attendeeIDs.contains(store.meID) } }
        if filter.organizingOnly { list = list.filter { $0.organizerID == store.meID } }
        if filter.charityOnly { list = list.filter(\.organizerIsCharity) }
        switch sort {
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
                            LazyVStack(spacing: 16) {
                                if events.isEmpty {
                                    EmptyState(symbol: "calendar.badge.exclamationmark", title: "No events match",
                                               message: filter.count > 0 ? "Try removing a filter." : "Be the first to organize something for your neighbors.")
                                }
                                ForEach(events) { e in
                                    EventCard(eventID: e.id, distance: sort == .nearest ? String(format: "%.1f km", km(e)) : nil)
                                }
                            }
                            .padding(.vertical, 6).padding(.bottom, 70)
                        }
                    }
                    FAB(label: "New event") { showCreate = true }
                }
            }
            .navigationDestination(for: String.self) { EventDetailView(eventID: $0) }
            .sheet(isPresented: $showCreate) { CreateEventView() }
            .sheet(isPresented: $showFilter) { EventFilterSheet(filter: $filter, sort: $sort, resultCount: events.count) }
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            SearchFilterRow(placeholder: "Search events", query: $query) {
                Button { showFilter = true } label: { FilterIcon(active: filter.count > 0 || sort != .soonest) }
                    .buttonStyle(.plain)
            }
            ActiveFilters(active: filter.count > 0 || sort != .soonest, onClear: { filter = EventFilter(); sort = .soonest }) {
                if sort != .soonest { Pill(text: sort.rawValue, symbol: sort.symbol) }
                if filter.when != .any { Pill(text: filter.when.rawValue, symbol: "clock") }
                ForEach(EventType.allCases.filter { filter.types.contains($0) }) { Pill(text: $0.rawValue, symbol: $0.symbol, tint: $0.gradient.0) }
                if filter.goingOnly { Pill(text: "Going", symbol: "checkmark.circle.fill") }
                if filter.organizingOnly { Pill(text: "Organizing", symbol: "star.fill") }
                if filter.charityOnly { Pill(text: "Charity", symbol: "heart.fill") }
            }
        }
        .padding(.vertical, 12)
    }
}

struct EventFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var filter: EventFilter
    @Binding var sort: EventSort
    let resultCount: Int

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    section("Sort by") {
                        FlowChips {
                            ForEach(EventSort.allCases) { o in
                                FilterChip(title: o.rawValue, symbol: o.symbol, selected: sort == o) { sort = o }
                            }
                        }
                    }
                    section("When") {
                        FlowChips {
                            ForEach(EventWhen.allCases) { w in
                                FilterChip(title: w.rawValue, selected: filter.when == w) { filter.when = w }
                            }
                        }
                    }
                    section("Type") {
                        FlowChips {
                            ForEach(EventType.allCases) { t in
                                FilterChip(title: t.rawValue, symbol: t.symbol, selected: filter.types.contains(t)) {
                                    if filter.types.contains(t) { filter.types.remove(t) } else { filter.types.insert(t) }
                                }
                            }
                        }
                    }
                    section("Mine") {
                        Toggle("Only events I'm going to", isOn: $filter.goingOnly)
                        Toggle("Only events I organize", isOn: $filter.organizingOnly)
                    }
                    section("Organizer") {
                        Toggle("Charity events only", isOn: $filter.charityOnly)
                    }
                    .font(.app(16, .medium)).tint(Palette.primary)
                }
                .padding(16)
            }
            .background(Palette.cream)
            .navigationTitle("Filter").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Reset") { filter = EventFilter(); sort = .soonest }.disabled(filter.count == 0 && sort == .soonest) }
                ToolbarItem(placement: .confirmationAction) { Button("Show \(resultCount)") { dismiss() }.fontWeight(.semibold) }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.app(13, .bold)).foregroundStyle(Palette.muted)
            content()
        }
    }
}

/// Simple wrapping row of chips.
struct FlowChips<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { content } }
    }
}

struct EventCard: View {
    @Environment(Store.self) private var store
    let eventID: String
    var distance: String? = nil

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
                                    VStack(spacing: 0) {
                                        Text(e.date.dayNumber).font(.app(22, .heavy))
                                        Text(e.date.monthShort).font(.app(11, .bold))
                                    }
                                    .foregroundStyle(.black).frame(width: 52, height: 52)
                                    .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    Spacer()
                                }
                                Spacer()
                            }
                            .padding(12)
                        }
                        .frame(height: 140)

                        VStack(alignment: .leading, spacing: 8) {
                            Text(e.title).font(.app(18, .bold)).foregroundStyle(Palette.ink)
                                .multilineTextAlignment(.leading)
                            HStack(spacing: 4) {
                                Image(systemName: "clock")
                                Text("\(e.date.dayLabel), \(e.date.timeLabel)")
                                Text("·")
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
                        Text(e.title).font(.app(30, .bold)).tracking(-0.8).foregroundStyle(Palette.ink)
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
                        Text("Where it happened").font(.app(18, .bold)).foregroundStyle(Palette.ink)
                        row("mappin.and.ellipse", e.place)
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
            if canAdd {
                Button { withAnimation { store.addPhoto(e.id) } } label: {
                    Label("Add photo", systemImage: "camera")
                        .font(.app(13, .semibold)).foregroundStyle(Palette.ink)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Palette.sand, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Event detail (upcoming / not yet posted)

    private func eventDetail(_ e: Event) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                hero(e)
                VStack(alignment: .leading, spacing: 18) {
                    Text(e.title).font(.app(26, .heavy)).foregroundStyle(Palette.ink)
                    infoRows(e)
                    Text(e.details).font(.app(16)).foregroundStyle(Palette.ink).lineSpacing(4)
                    mapView(e)
                    attendees(e)
                    actions(e)
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 30)
        }
    }

    private func hero(_ e: Event) -> some View {
        ZStack(alignment: .bottomLeading) {
            FilledImage(name: e.coverName)
            LinearGradient(colors: [.black.opacity(0.35), .clear, .black.opacity(0.15)], startPoint: .top, endPoint: .bottom)
        }
        .frame(height: 220)
    }

    private func infoRows(_ e: Event) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            row("calendar", "\(e.date.dayLabel) · \(e.date.timeLabel)")
            row("mappin.and.ellipse", e.place)
            row(store.community(e.communityID)?.symbol ?? "leaf.fill", store.community(e.communityID)?.name ?? "")
            HStack(spacing: 10) {
                AvatarView(user: store.user(e.organizerID), size: 26)
                Text("Organized by \(store.user(e.organizerID).name)").font(.app(15)).foregroundStyle(Palette.ink)
                if e.organizerID != store.meID {
                    Spacer()
                    Button { store.openDirectChat(with: e.organizerID) } label: {
                        Label("Message", systemImage: "bubble.left.fill").font(.app(13, .semibold))
                    }
                    .buttonStyle(.bordered).tint(Palette.primary)
                }
            }
        }
    }

    private func row(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Palette.primary).frame(width: 26)
            Text(text).font(.app(15)).foregroundStyle(Palette.ink)
        }
    }

    private func mapView(_ e: Event) -> some View {
        let coord = CLLocationCoordinate2D(latitude: e.latitude, longitude: e.longitude)
        return Map(initialPosition: .region(MKCoordinateRegion(center: coord, span: MKCoordinateSpan(latitudeDelta: 0.012, longitudeDelta: 0.012)))) {
            Marker(e.place, systemImage: e.type.symbol, coordinate: coord).tint(Palette.terracotta)
        }
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .allowsHitTesting(false)
    }

    private func attendees(_ e: Event) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(e.status == .upcoming ? "Who's coming (\(e.attendeeIDs.count))" : "Who took part (\(e.attendeeIDs.count))")
                .font(.app(18, .bold)).foregroundStyle(Palette.ink)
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
                PrimaryButton(title: going ? "You're going ✓" : "Join this event", symbol: going ? nil : "hand.thumbsup.fill", filled: !going) {
                    withAnimation(.snappy) { store.toggleAttend(e.id) }
                }
                if going { PrimaryButton(title: "Open group chat", symbol: "bubble.left.and.bubble.right.fill", filled: false) { store.openChat(e.chatID) } }
                if organizer {
                    PrimaryButton(title: "Mark as completed", symbol: "checkmark.seal.fill", filled: false, tint: Palette.terracotta) {
                        withAnimation { store.markCompleted(e.id) }
                    }
                }
            } else if e.status == .completed && !e.posted && organizer {
                PrimaryButton(title: "Post to newsfeed", symbol: "paperplane.fill", tint: Palette.terracotta, fg: .white) { showPost = true }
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
                        if let name = p.imageName { Image(name).resizable().scaledToFit() }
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

                    PrimaryButton(title: "Post to newsfeed", symbol: "paperplane.fill", tint: Palette.terracotta, fg: .white) {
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
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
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

struct CreateEventView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var communityID = ""
    @State private var type: EventType = .cleanup
    @State private var date = Calendar.current.date(byAdding: .day, value: 7, to: Date())!
    @State private var place = ""
    @State private var details = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    label("Title")
                    TextField("e.g. Litter pick in the park", text: $title).fieldStyle()
                    label("Type")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(EventType.allCases) { t in FilterChip(title: t.rawValue, symbol: t.symbol, selected: type == t) { type = t } } }
                    }
                    label("Community")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(store.joinedCommunities) { c in FilterChip(title: c.name, symbol: c.symbol, selected: communityID == c.id) { communityID = c.id } } }
                    }
                    label("When")
                    DatePicker("", selection: $date, in: Date()...).labelsHidden().datePickerStyle(.compact).tint(Palette.primary)
                    label("Where")
                    TextField("Meeting point", text: $place).fieldStyle()
                    label("Description")
                    TextField("What should people know or bring?", text: $details, axis: .vertical).lineLimit(3...6).fieldStyle()
                    PrimaryButton(title: "Create event", symbol: "calendar.badge.plus") {
                        store.createEvent(title: title.isEmpty ? "Neighborhood meetup" : title, communityID: communityID, type: type, date: date, place: place, details: details)
                        dismiss()
                    }
                    .padding(.top, 8)
                }
                .padding(16)
            }
            .background(Palette.cream)
            .navigationTitle("New event").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear { if communityID.isEmpty { communityID = store.active.first ?? store.joined.first ?? "" } }
        }
        .presentationDetents([.large])
    }

    private func label(_ t: String) -> some View {
        Text(t).font(.app(13, .bold)).foregroundStyle(Palette.muted)
    }
}
