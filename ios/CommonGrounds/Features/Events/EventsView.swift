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
    /// Only events that are over and that you organized or joined (to look back and add photos).
    var pastOnly = false
    var count: Int { (when == .any ? 0 : 1) + (day == nil ? 0 : 1) + (charityOnly ? 1 : 0) + (pastOnly ? 1 : 0) }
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
        var list = store.events.filter {
            guard store.active.contains($0.communityID) else { return false }
            if filter.pastOnly { return $0.status != .upcoming && ($0.organizerID == store.meID || $0.attendeeIDs.contains(store.meID)) }
            return $0.status == .upcoming && $0.isVisible(to: store.meID)
        }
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
        if filter.pastOnly { return list.sorted { $0.date > $1.date } }   // newest first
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

    /// Under "I'm going" and "I'm planning": events that are over (done or cancelled), newest first.
    private var pastEvents: [Event] {
        guard scope != 0, !filter.pastOnly else { return [] }
        var list = store.events.filter { $0.status != .upcoming && store.active.contains($0.communityID) }
        list = scope == 1 ? list.filter { $0.attendeeIDs.contains(store.meID) } : list.filter { $0.organizerID == store.meID }
        return list.sorted { $0.date > $1.date }
    }

    var body: some View {
        NavigationStack {
            ScreenFrame {
                ZStack(alignment: .bottomTrailing) {
                    VStack(spacing: 0) {
                        controls
                        ScrollView {
                            LazyVStack(spacing: 14) {
                                if events.isEmpty && pastEvents.isEmpty {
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
                                if !pastEvents.isEmpty {
                                    Text("Completed").font(.sectionTitle).foregroundStyle(Palette.muted)
                                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 10)
                                    // done and cancelled events stay in the list (posted or not), at the very bottom and softened
                                    ForEach(pastEvents) { e in EventCard(eventID: e.id).opacity(0.6).saturation(0.5) }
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
            .navigationDestination(isPresented: $showCreate) { EventFormView() }
            #if DEBUG
            // `-openEvent <id>` / `-openEventFilter YES` (simulator checks)
            .navigationDestination(item: $debugEvent) { EventDetailView(eventID: $0) }
            .task {
                let d = UserDefaults.standard
                if let id = d.string(forKey: "openEvent") { debugEvent = id }
                if d.object(forKey: "eventsScope") != nil { try? await Task.sleep(for: .seconds(4)); scope = d.integer(forKey: "eventsScope") }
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
            if filter.pastOnly { Pill(text: "My past events", symbol: "clock.arrow.circlepath") }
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
            FieldLabel(title: "Show") {
                FlowLayout(spacing: 8) {
                    FilterChip(title: "My past events", symbol: "clock.arrow.circlepath", selected: filter.pastOnly) { filter.pastOnly.toggle() }
                }
            }
            FieldLabel(title: "Organizer") {
                FlowLayout(spacing: 8) {
                    FilterChip(title: "Charity events only", symbol: "heart.fill", selected: filter.charityOnly) { filter.charityOnly.toggle() }
                }
            }
            if showCalendar {
                DatePicker("", selection: Binding(get: { filter.day ?? Date() }, set: { filter.day = $0; filter.when = .any }),
                           in: filter.pastOnly ? Date.distantPast...Date() : Date()...Date.distantFuture, displayedComponents: .date)
                    .datePickerStyle(.graphical).labelsHidden().tint(Palette.primary)
            }
        }
        .padding(16).frame(width: 330)
        .presentationCompactAdaptation(.popover)
    }
}

/// The big picture of an event: its first photo (the cover), or a colored banner with the type's icon.
struct EventCover: View {
    let event: Event
    var body: some View {
        if let first = event.photos.first {
            Color.clear.overlay { PhotoTileView(tile: first) }.clipped()
        } else {
            ZStack {
                LinearGradient(colors: [event.type.gradient.0, event.type.gradient.1], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: event.type.symbol).font(.system(size: 64, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
            }
        }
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
                            EventCover(event: e)
                            LinearGradient(colors: [.black.opacity(0.35), .clear, .black.opacity(0.15)], startPoint: .top, endPoint: .bottom)
                            VStack {
                                HStack(alignment: .top) {
                                    // date and time in one badge, so the card does not say it twice
                                    VStack(spacing: 0) {
                                        Text(e.date.dayNumber).font(.app(22, .heavy))
                                        Text(e.date.monthShort).font(.app(11, .bold))
                                        Rectangle().fill(Palette.line).frame(width: 28, height: 1).padding(.vertical, 5)
                                        Text(e.date.timeLabel).font(.app(12, .bold)).foregroundStyle(Palette.primary)
                                    }
                                    .foregroundStyle(Palette.ink).frame(width: 58).padding(.vertical, 9)
                                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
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
                                    .opensCommunity(e.communityID)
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
                        // the organizer is always part of their own event: nothing to join
                        if e.organizerID != store.meID {
                        Button { withAnimation(.snappy) { store.toggleAttend(e.id) } } label: {
                            Text(going ? "Going ✓" : "Join")
                                .font(.app(14, .bold))
                                .foregroundStyle(going ? Palette.primary : Palette.onPrimary)
                                .padding(.horizontal, 18).padding(.vertical, 9)
                                .background(going ? Palette.primary.opacity(0.12) : Palette.primary, in: Capsule())
                                .padding(8).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        }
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
    @State private var showEdit = false
    @State private var showReminder = false
    /// "Mark as done & post" was tapped: the post sheet opens once the event really is completed.
    @State private var postWhenCompleted = false

    var body: some View {
        if let e = store.event(eventID) {
            Group {
                if e.posted { newsDetail(e) } else if e.exchange != nil { requestDetail(e) } else { eventDetail(e) }
            }
            .background(Palette.cream)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showPost) { PostEventSheet(event: e) }
            #if DEBUG
            .task { if UserDefaults.standard.bool(forKey: "openPostSheet") { try? await Task.sleep(for: .seconds(1)); showPost = true } }
            #endif
            .sheet(isPresented: $showReminder) { ReminderSheet(event: e) }
            .navigationDestination(isPresented: $showEdit) { EventFormView(editing: e) }
            .onChange(of: e.status) {
                if postWhenCompleted && e.status == .completed { postWhenCompleted = false; showPost = true }
            }
        }
    }

    // MARK: News detail (posted events)

    private func newsDetail(_ e: Event) -> some View {
        let going = e.attendeeIDs.contains(store.meID)
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PhotoCarousel(event: e)

                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(e.title).font(.screenTitle).foregroundStyle(Palette.ink)
                        HStack(spacing: 6) {
                            Text(store.community(e.communityID)?.name ?? "").font(.app(14, .semibold)).foregroundStyle(Palette.primary)
                                .opensCommunity(e.communityID)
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

                    if e.organizerID == store.meID {
                        PrimaryButton(title: "Edit post", symbol: "pencil", filled: false) { showPost = true }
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
        .toolbar {
            // in the top bar, in line with the back arrow: the bar covers the photo, so only a bar item receives taps
            if going { ToolbarItem(placement: .topBarTrailing) { AddPhotosButton(eventID: e.id, icon: true) } }
        }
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
            if !e.photos.isEmpty { PhotoCarousel(event: e) }
            photoRow(e, canAdd: e.attendeeIDs.contains(store.meID))
            mapView(e)
            attendees(e)
            actions(e)
        }
        .toolbar {
            // in the top bar, in line with the back arrow (a real bar item, so it always receives taps)
            if e.status == .upcoming && !e.isPastDue {
                // not for the organizer: it is their own event
                if e.organizerID != store.meID { ToolbarItem(placement: .topBarTrailing) { joinButton(e) } }
            } else if e.attendeeIDs.contains(store.meID) && !e.posted {
                ToolbarItem(placement: .topBarTrailing) { AddPhotosButton(eventID: e.id, prominent: true) }
            }
        }
    }

    /// A request that calls for helpers (opened from its newsfeed card). It has no date; people offer to help.
    private func requestDetail(_ e: Event) -> some View {
        let helping = e.attendeeIDs.contains(store.meID)
        let mine = e.organizerID == store.meID
        return DetailScaffold {
            hero(e)
        } content: {
            Text(e.title).font(.screenTitle).foregroundStyle(Palette.ink)
            if !e.reminderMessage.isEmpty {
                Text(e.reminderMessage).font(.app(17, .semibold)).foregroundStyle(Palette.ink).lineSpacing(3)
            }
            if e.place != "To be announced" { InfoRow(symbol: "mappin.and.ellipse", text: e.place) }
            InfoRow(symbol: "person.2", text: e.spotsLeft.map { "\($0) more \($0 == 1 ? "helper" : "helpers") needed" } ?? "Everyone can help")
            Text(e.details).font(.app(16)).foregroundStyle(Palette.ink).lineSpacing(4)
            attendees(e)
            VStack(spacing: 10) {
                if mine {
                    if e.hasActiveReminder {
                        PrimaryButton(title: "Remove call for helpers", symbol: "megaphone", filled: false) { store.clearReminder(e.id) }
                    } else if e.status == .upcoming && !e.isFull {
                        PrimaryButton(title: "Call for helpers", symbol: "megaphone.fill", filled: false) { showReminder = true }
                    }
                } else if e.status == .upcoming {
                    PrimaryButton(title: helping ? "You're helping" : "I can help", symbol: helping ? "checkmark" : "person.badge.plus",
                                  filled: !helping) { store.toggleAttend(e.id) }
                }
            }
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
            EventCover(event: e)
            LinearGradient(colors: [.black.opacity(0.35), .clear, .black.opacity(0.15)], startPoint: .top, endPoint: .bottom)
        }
    }

    private func infoRows(_ e: Event) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            InfoRow(symbol: "calendar", text: "\(e.date.dayLabel) · \(e.date.timeLabel)")
            InfoRow(symbol: "mappin.and.ellipse", text: e.place)
            InfoRow(symbol: store.community(e.communityID)?.symbol ?? "leaf.fill", text: store.community(e.communityID)?.name ?? "")
                .opensCommunity(e.communityID)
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
            Text(e.status == .upcoming && !e.isPastDue ? "Who's coming (\(e.attendeeIDs.count))" : "Who took part (\(e.attendeeIDs.count))")
                .font(.sectionTitle).foregroundStyle(Palette.ink)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(e.attendeeIDs, id: \.self) { id in
                        VStack(spacing: 4) {
                            AvatarView(user: store.user(id), size: 48).opensProfile(id)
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
                if organizer && e.date < Date() {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Did it happen?").font(.app(16, .bold)).foregroundStyle(Palette.ink)
                        Text("Mark it as done and share how it went with your community.")
                            .font(.app(14)).foregroundStyle(Palette.muted)
                        PrimaryButton(title: "Mark as done & post", symbol: "paperplane.fill") {
                            postWhenCompleted = true
                            withAnimation { store.markCompleted(e.id) }
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.sand, in: RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
                }
                if going { PrimaryButton(title: "Open group chat", symbol: "bubble.left.and.bubble.right.fill", filled: false) { store.openChat(e.chatID) } }
                if organizer {
                    PrimaryButton(title: "Edit event", symbol: "pencil", filled: false) { showEdit = true }
                    if e.reminderAt != nil && e.hasActiveReminder {
                        PrimaryButton(title: "Remove call for people", symbol: "megaphone", filled: false) { store.clearReminder(e.id) }
                    } else if !e.isFull && e.date > Date() {
                        PrimaryButton(title: "Call for people", symbol: "megaphone.fill", filled: false) { showReminder = true }
                    }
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
    @Environment(Store.self) private var store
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
                .font(.app(13, .semibold))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .photoBadge()
                .padding(14)
        }
        // who added the picture that is showing
        .overlay(alignment: .bottomLeading) {
            if event.photos.indices.contains(page), let id = event.photos[page].uploaderID {
                HStack(spacing: 6) {
                    AvatarView(user: store.user(id), size: 22).opensProfile(id)
                    Text(id == store.meID ? "You" : store.user(id).name).font(.app(13, .semibold)).lineLimit(1)
                }
                .padding(.leading, 6).padding(.trailing, 12).padding(.vertical, 5)
                .photoBadge()
                .padding(14)
            }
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
    @State private var story: String
    /// The pictures as they will be saved (first = cover), plus new ones picked here.
    @State private var kept: [PhotoTile]
    @State private var images: [UIImage] = []

    /// A posted event opens in edit mode with what was posted. A new post starts with the event's own
    /// description, so posting takes one tap; the organizer can change it.
    init(event: Event) {
        self.event = event
        _kept = State(initialValue: event.photos)
        if event.posted {
            _story = State(initialValue: event.story.isEmpty ? event.caption : event.story)
            _metric = State(initialValue: event.impactSlug)
            _amount = State(initialValue: event.impactAmount.map { String(format: "%g", $0) } ?? "")
        } else {
            _story = State(initialValue: event.details.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private var isEdit: Bool { event.posted }

    /// The short text of the feed card is the start of the story, unless the story was left as it was.
    private var caption: String {
        let text = story.trimmingCharacters(in: .whitespacesAndNewlines)
        if isEdit, text == event.story.trimmingCharacters(in: .whitespacesAndNewlines), !event.caption.isEmpty { return event.caption }
        return String(text.prefix(140))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PhotoEditor(kept: $kept, images: $images)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("What happened?").font(.app(13, .bold)).foregroundStyle(Palette.ink)
                        TextField("Tell your community how it went", text: $story, axis: .vertical)
                            .lineLimit(4...10).fieldStyle()
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Impact (optional)").font(.app(13, .bold)).foregroundStyle(Palette.ink)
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

                    PrimaryButton(title: isEdit ? "Save changes" : "Post to newsfeed", symbol: isEdit ? "checkmark" : "paperplane.fill") {
                        let value = Double(amount.replacingOccurrences(of: ",", with: ".")).flatMap { $0 > 0 ? $0 : nil }
                        let impact = metric.flatMap { m in value.map { (slug: m, amount: $0) } }
                        if isEdit { store.updatePost(event.id, impact: impact, caption: caption, story: story) }
                        else { store.post(event.id, impact: impact, caption: caption, story: story) }
                        store.updateEventPhotos(event.id, keep: kept, images: images)
                        // a new post: show it where it was posted to
                        if !isEdit { store.tab = .feed }
                        dismiss()
                    }
                    .padding(.top, 4)
                }
                .padding(16)
            }
            .background(Palette.cream)
            .navigationTitle(isEdit ? "Edit post" : "Post event").navigationBarTitleDisplayMode(.inline)
            .toolbar { CloseToolbarButton { dismiss() } }
        }
        .presentationDetents([.large])
    }
}

/// Picks up to 5 photos from the library and adds them to an event (uploaded in live mode).
struct AddPhotosButton: View {
    @Environment(Store.self) private var store
    let eventID: String
    /// A text button for the top bar, in the place of "Join" on an event that is over.
    var prominent = false
    /// Only an icon, for the top bar.
    var icon = false
    @State private var items: [PhotosPickerItem] = []

    var body: some View {
        picker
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

    @ViewBuilder private var picker: some View {
        if icon {
            PhotosPicker(selection: $items, maxSelectionCount: 5, matching: .images) {
                // an icon only: the top bar draws its own round background
                Image(systemName: "photo.badge.plus").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.ink)
            }
            .buttonStyle(.plain).accessibilityLabel("Add photos")
        } else if prominent {
            PhotosPicker(selection: $items, maxSelectionCount: 5, matching: .images) {
                // text only: the top bar turns a Label into just its icon
                Text("Add photos").font(.app(15, .bold)).foregroundStyle(Palette.onPrimary).padding(.horizontal, 8)
            }
            .buttonStyle(.borderedProminent).tint(Palette.primary).buttonBorderShape(.capsule)
        } else {
            PhotosPicker(selection: $items, maxSelectionCount: 5, matching: .images) {
                Label("Add photo", systemImage: "camera")
                    .font(.app(13, .semibold)).foregroundStyle(Palette.ink)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Palette.sand, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}
