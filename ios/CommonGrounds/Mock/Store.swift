import SwiftUI
import Observation
import CoreLocation

@MainActor
@Observable
final class Store {
    /// Keeps the email preview available for browsing without an account.
    var emailPreviewSession = false
    /// First-run flow after sign-up (interests, location, communities). While true the app shows `OnboardingView`.
    var onboardingPending = false
    /// Profile page, shown over the whole app (not a sheet, and independent of which tab's navigation stack is active).
    var showProfile = false
    /// Tab of the exchange screen to open next (0 all, 1 I'm helping, 2 I'm seeking); set by the profile links.
    var exchangeScope: Int?
    var showEditProfile = false
    /// Profile picture, kept on the device (Documents/profile.jpg). Not synced to the backend yet.
    var profileImage: UIImage?
    /// Shown on the profile; set during onboarding (mock default so the demo profile is not empty).
    /// Picked at sign-up, kept on the device (the server has no interests yet).
    var interests: [String] = []
    var bio = "Always up for a clean-up, and a coffee afterwards."
    /// Search origin for nearby communities and events. Set during onboarding, defaults to central Munich.
    var origin = AppConfig.defaultLocation
    var charityProfile: APICharity?
    var tab: AppTab = .feed
    var toast: String?
    var chatPath: [String] = []
    /// Chat shown as a sheet over the current screen (used by "I can help", so the user stays in context).
    var presentedChatID: String?
    var draftHelpRequestID: String?
    var draftOfferID: String?

    /// "me" in mock mode, the backend user id in live mode.
    var meID = "me"
    var users = MockData.users
    var communities = MockData.communities
    /// Outlines of communities created in the app (exterior rings), by community id. Seeded ones live in Mock/*Boundaries.swift.
    var boundaries: [String: [[CLLocationCoordinate2D]]] = [:]
    var joined: [String] = ["munich", "freimann", "running"]
    /// Explicitly picked communities. Empty = no filter = everything.
    var selected: Set<String> = []
    var events = MockData.events
    /// Requests and offers in the same shape as events, for the newsfeed (posts and "needs helpers" cards) and the post
    /// sheet. Live mode only; they never show up in the Events tab.
    var exchangePosts: [Event] = []
    var wanted = MockData.wanted
    var offers = MockData.offers
    var chats = MockData.chats
    /// Chats hidden by this user on this device. The backend keeps durable chat history.
    var hiddenChatIDs: Set<String> = []
    var impactTags = ImpactMetric.defaults
    var typingUserIDs: Set<String> = []
    /// Set when leaving a community was refused because I am its only admin; the finder explains what to do.
    var leaveBlockedID: String?

    // Live mode (Core/Backend.swift). nil api = mock mode with MockData.
    @ObservationIgnored var api: APIClient?
    @ObservationIgnored var onUnauthorized: (() -> Void)?
    @ObservationIgnored var serverCommunityID: [String: String] = [:]
    @ObservationIgnored var localCommunityID: [String: String] = [:]
    @ObservationIgnored var loadedChats: Set<String> = []
    @ObservationIgnored var seenMessageIDs: Set<String> = []
    @ObservationIgnored var lastMessageAt: [String: Date] = [:]
    /// Joins and leaves the user just tapped (local community id -> wants to be a member), kept until the
    /// server has caught up, so a refresh that was already running can't flip the row back.
    @ObservationIgnored var pendingMembership: [String: Bool] = [:]
    /// Numbers the refreshes; an older one that finishes late is dropped instead of overwriting a newer state.
    @ObservationIgnored var refreshSeq = 0
    @ObservationIgnored var appliedRefreshSeq = 0
    @ObservationIgnored var refreshTask: Task<Void, Never>?
    @ObservationIgnored var pollTask: Task<Void, Never>?
    @ObservationIgnored var liveChatSocket: LiveChatSocket?

    init() { loadProfile() }

    // MARK: Lookups
    var me: User { user(meID) }
    func user(_ id: String) -> User { users.first { $0.id == id } ?? User(id: id, name: "Neighbor", tintIndex: 0) }
    func community(_ id: String) -> Community? { communities.first { $0.id == id } }
    func event(_ id: String) -> Event? { events.first { $0.id == id } ?? exchangePosts.first { $0.id == id } }
    func chat(_ id: String) -> Chat? { chats.first { $0.id == id } }
    func offer(_ id: String) -> OfferItem? { offers.first { $0.id == id } }
    var joinedCommunities: [Community] { joined.compactMap { community($0) } }

    /// Communities whose content is shown. Nothing picked means all joined communities.
    var active: Set<String> {
        let j = Set(joined)
        let s = selected.intersection(j)
        return s.isEmpty ? j : s
    }
    var hasSelection: Bool { !selected.intersection(Set(joined)).isEmpty }

    func tapCommunity(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }
    func clearSelection() { selected = [] }

    /// Text for headings: "all my communities", "Munich", "Munich & Freimann", "Munich, Freimann +1".
    var scopeTitle: String {
        guard hasSelection else { return "all my communities" }
        let names = joinedCommunities.filter { selected.contains($0.id) }.map(\.name)
        switch names.count {
        case 1: return names[0]
        case 2: return names[0] + " & " + names[1]
        default: return names[0] + ", " + names[1] + " +\(names.count - 2)"
        }
    }

    func show(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            if toast == message { toast = nil }
        }
    }

    // MARK: Communities
    func isJoined(_ id: String) -> Bool { joined.contains(id) }
    func toggleCommunity(_ id: String) {
        if let api {
            let name = community(id)?.name ?? "community"
            let server = serverID(community: id)
            // The list changes right away and stays that way until the server confirms. If it refuses
            // (e.g. the only admin can't leave), the real state is loaded again and the row snaps back.
            let wantsToBeMember = !isJoined(id)
            // An admin leaving may be refused (the only admin can't), so the row waits for the server instead of moving.
            let optimistic = wantsToBeMember || community(id)?.isAdmin != true
            if optimistic {
                pendingMembership[id] = wantsToBeMember
                if wantsToBeMember { joined.append(id) } else { selected.remove(id); joined.removeAll { $0 == id } }
            }
            Task {
                do {
                    try await api.send("/communities/\(server)/\(wantsToBeMember ? "join" : "leave")")
                    show(wantsToBeMember ? "Joined \(name)" : "You left \(name)")
                } catch {
                    if pendingMembership[id] == wantsToBeMember { pendingMembership[id] = nil }
                    if !wantsToBeMember, case .http(let status, _)? = error as? APIError, status == 409 {
                        leaveBlockedID = id
                    } else {
                        handle(error)
                    }
                }
                await refresh()   // started after the change, so it shows the real state
                if pendingMembership[id] == wantsToBeMember { pendingMembership[id] = nil }
            }
            return
        }
        if let i = joined.firstIndex(of: id) {
            guard joined.count > 1 else { show("Keep at least one community"); return }
            joined.remove(at: i)
            selected.remove(id)
        } else {
            joined.append(id)
            show("Joined \(community(id)?.name ?? "community")")
        }
    }
    // MARK: Events
    var upcomingEvents: [Event] {
        events.filter { $0.status == .upcoming && $0.isVisible(to: meID) && active.contains($0.communityID) }.sorted { $0.date < $1.date }
    }
    var feedPosts: [Event] {
        events.filter { $0.posted && active.contains($0.communityID) }
            .sorted { ($0.postedAt ?? .distantPast) > ($1.postedAt ?? .distantPast) }
    }
    /// What the newsfeed shows: recaps of posted events and active "needs people" cards, newest first.
    var feedItems: [Event] {
        (events + exchangePosts).filter { ($0.posted || $0.hasActiveReminder) && active.contains($0.communityID) }
            .sorted { ($0.postedAt ?? $0.reminderAt ?? .distantPast) > ($1.postedAt ?? $1.reminderAt ?? .distantPast) }
    }

    private func updateEvent(_ id: String, _ change: (inout Event) -> Void) {
        guard let i = events.firstIndex(where: { $0.id == id }) else { return }
        change(&events[i])
    }
    private func updateChat(_ id: String, _ change: (inout Chat) -> Void) {
        guard let i = chats.firstIndex(where: { $0.id == id }) else { return }
        change(&chats[i])
    }

    func toggleAttend(_ id: String) {
        guard let e = event(id) else { return }
        if isLive {
            let going = e.attendeeIDs.contains(meID)
            // Optimistic: flip the button right away instead of waiting for the server and a full refresh.
            updateEvent(id) { going ? $0.attendeeIDs.removeAll { $0 == meID } : $0.attendeeIDs.append(meID) }
            perform(going ? "You left the event" : "You're in! See you there") { [weak self] api in
                do { try await api.send("/events/\(id)/\(going ? "leave" : "join")") }
                catch { await self?.refresh(); throw error }   // roll back the optimistic change
            }
            return
        }
        if e.attendeeIDs.contains(meID) {
            updateEvent(id) { $0.attendeeIDs.removeAll { $0 == meID } }
            updateChat(e.chatID) { $0.memberIDs.removeAll { $0 == meID } }
            show("You left the event")
        } else {
            updateEvent(id) { $0.attendeeIDs.append(meID) }
            updateChat(e.chatID) { if !$0.memberIDs.contains(meID) { $0.memberIDs.append(meID) } }
            show("You're in! See you there")
        }
    }
    func markCompleted(_ id: String) {
        if isLive {
            perform("Event marked as completed") {
                let _: APIPost = try await $0.request("/events/\(id)/status", method: "PATCH", body: StatusBody(status: "took_place"))
            }
            return
        }
        updateEvent(id) { $0.status = .completed }
        show("Event marked as completed")
    }
    /// `impact`: the metric slug and amount picked in the post sheet, if any.
    func post(_ id: String, impact: (slug: String, amount: Double)?, caption: String, story: String) {
        guard let e = event(id) else { return }
        let caption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        let story = story.trimmingCharacters(in: .whitespacesAndNewlines)
        if isLive {
            let body = PublishBody(caption: caption.isEmpty ? nil : caption, story: story.isEmpty ? nil : story,
                                   impacts: impact.map { [ImpactBody(tag: $0.slug, amount: $0.amount)] } ?? [])
            perform("Posted to the newsfeed") { let _: APIPost = try await $0.request("/events/\(id)/post", method: "POST", body: body) }
            return
        }
        let label = impact.flatMap { i in impactTags.first { $0.slug == i.slug }.map { "\(i.amount.formatted()) \($0.unit)" } }
        updateEvent(id) {
            $0.posted = true
            $0.postedAt = Date()
            $0.impact = label ?? e.type.defaultImpact
            if $0.photos.isEmpty { $0.photos = MockData.tiles(e.type, count: 2) }
            $0.caption = caption
            $0.story = story
        }
        show("Posted to the newsfeed")
    }
    /// Organizer changes an already posted news post: caption, story and the recorded impact are replaced.
    func updatePost(_ id: String, impact: (slug: String, amount: Double)?, caption: String, story: String) {
        guard let e = event(id), e.organizerID == meID, e.posted else { return }
        let caption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        let story = story.trimmingCharacters(in: .whitespacesAndNewlines)
        if isLive {
            let body = PublishBody(caption: caption.isEmpty ? nil : caption, story: story.isEmpty ? nil : story,
                                   impacts: impact.map { [ImpactBody(tag: $0.slug, amount: $0.amount)] } ?? [])
            perform("Post updated") { let _: APIPost = try await $0.request("/events/\(id)/post", method: "PATCH", body: body) }
            return
        }
        let label = impact.flatMap { i in impactTags.first { $0.slug == i.slug }.map { "\(i.amount.formatted()) \($0.unit)" } }
        updateEvent(id) {
            $0.caption = caption
            $0.story = story
            if let impact {
                $0.impact = label ?? $0.impact
                $0.impactSlug = impact.slug; $0.impactAmount = impact.amount
            } else if $0.impactSlug != nil {
                $0.impact = ""; $0.impactSlug = nil; $0.impactAmount = nil
            }
        }
        show("Post updated")
    }
    func addPhotos(_ id: String, images: [UIImage]) {
        guard let e = event(id), !images.isEmpty else { return }
        guard e.attendeeIDs.contains(meID) else { show("Only people who joined this event can add photos"); return }
        let done = images.count == 1 ? "Photo added" : "\(images.count) photos added"
        if isLive {
            show(images.count == 1 ? "Uploading photo…" : "Uploading \(images.count) photos…")
            perform(done) { try await self.uploadPhotos(images, to: id, api: $0) }
            return
        }
        let tiles = images.enumerated().map { i, image in
            PhotoTile(symbol: "photo", gradientIndex: e.photos.count + i, uiImage: image)
        }
        updateEvent(id) { $0.photos.append(contentsOf: tiles) }
        show(done)
    }
    func toggleReaction(_ id: String, _ r: Reaction) {
        let wasMine = event(id)?.myReactions.contains(r) == true
        updateEvent(id) {
            if $0.myReactions.contains(r) {
                $0.myReactions.remove(r); $0.reactions[r, default: 0] = max(0, $0.reactions[r, default: 0] - 1)
            } else {
                $0.myReactions.insert(r); $0.reactions[r, default: 0] += 1
            }
        }
        // Shown right away (above), then confirmed by the backend.
        if isLive { perform { try await $0.send("/events/\(id)/reactions/\(r.apiValue)", method: wasMine ? "DELETE" : "PUT") } }
    }
    /// `coordinate`: the picked meeting point (nil: next to the community's center). `images` are uploaded
    /// right after the event exists. `capacity` nil means no limit.
    func createEvent(title: String, communityID: String, type: EventType, date: Date, place: String, details: String,
                     coordinate: CLLocationCoordinate2D? = nil, capacity: Int? = nil, images: [UIImage] = []) {
        let comm = community(communityID)
        let point = coordinate ?? CLLocationCoordinate2D(latitude: (comm?.latitude ?? 48.137) + 0.002,
                                                          longitude: (comm?.longitude ?? 11.575) + 0.002)
        if isLive {
            let body = PostCreateBody(kind: "event", name: title, description: details.isEmpty ? nil : details, startsAt: date,
                                      place: place.isEmpty ? nil : place,
                                      lat: point.latitude, lon: point.longitude,
                                      type: type.apiValue, capacity: capacity)
            perform("Event created") {
                let created: APIPost = try await $0.request("/communities/\(self.serverID(community: communityID))/events", method: "POST", body: body)
                if !images.isEmpty { try await self.uploadPhotos(images, to: created.id, api: $0) }
            }
            return
        }
        let id = "e-" + UUID().uuidString.prefix(6)
        let chatID = "chat-" + id
        var event = Event(id: id, title: title, details: details.isEmpty ? "Join us, everyone is welcome!" : details,
                          communityID: communityID, organizerID: meID, date: date,
                          place: place.isEmpty ? "To be announced" : place,
                          latitude: point.latitude, longitude: point.longitude,
                          type: type, attendeeIDs: [meID], chatID: chatID)
        event.capacity = capacity
        event.photos = images.enumerated().map { PhotoTile(symbol: "photo", gradientIndex: $0.offset, uiImage: $0.element) }
        events.append(event)
        chats.insert(Chat(id: chatID, title: title, subtitle: "Event chat", kind: .event, communityID: communityID, memberIDs: [meID],
                          messages: [Message(senderID: meID, text: "Welcome! Use this chat to coordinate. 👋", date: Date())],
                          symbol: type.symbol, tint: type.gradient.0, originID: id), at: 0)
        show("Event created")
    }

    /// Organizer edits a planned event. The form always sends every field, so `capacity: nil` clears the limit.
    func updateEventDetails(_ id: String, title: String, type: EventType, date: Date, place: String, details: String,
                            coordinate: CLLocationCoordinate2D?, capacity: Int?) {
        guard let e = event(id), e.organizerID == meID, e.status == .upcoming else { return }
        if let capacity, capacity < e.joinedCount { show("\(e.joinedCount) people already joined"); return }
        if isLive {
            let point = coordinate ?? CLLocationCoordinate2D(latitude: e.latitude, longitude: e.longitude)
            let body = EventUpdateBody(name: title, description: details.isEmpty ? nil : details, startsAt: date,
                                       place: place.isEmpty ? nil : place, lat: point.latitude, lon: point.longitude,
                                       type: type.apiValue, capacity: capacity)
            perform("Event updated") { let _: APIPost = try await $0.request("/events/\(id)", method: "PATCH", body: body) }
            return
        }
        updateEvent(id) {
            $0.title = title; $0.type = type; $0.date = date; $0.details = details
            $0.place = place.isEmpty ? "To be announced" : place
            if let coordinate { $0.latitude = coordinate.latitude; $0.longitude = coordinate.longitude }
            $0.capacity = capacity
        }
        show("Event updated")
    }

    /// Organizer calls for more people: the event shows as a card in the community newsfeed (once per 24 hours).
    func sendReminder(_ id: String, message: String) {
        guard let e = event(id), e.organizerID == meID, e.status == .upcoming, !e.isFull else { return }
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if isLive {
            perform("Reminder sent to the community") {
                let _: APIPost = try await $0.request("/events/\(id)/reminder", method: "POST",
                                                      body: ReminderBody(message: text.isEmpty ? nil : text))
            }
            return
        }
        if let at = e.reminderAt, Date().timeIntervalSince(at) < 24 * 3600 { show("You already sent a reminder today"); return }
        updateEvent(id) { $0.reminderAt = Date(); $0.reminderMessage = text }
        show("Reminder sent to the community")
    }

    /// Organizer: keeps `keep` in this order (the first is the cover), removes the other existing photos, then adds `images`.
    func updateEventPhotos(_ id: String, keep: [PhotoTile], images: [UIImage]) {
        guard let e = event(id), e.organizerID == meID else { return }
        if isLive { syncPhotos(id, original: e.photos, keep: keep, images: images); return }
        updateEvent(id) { $0.photos = keep + self.newTiles(images, after: keep.count) }
    }

    /// The owner of a request changes its pictures (same rules as for events).
    func updateWantedPhotos(_ id: String, keep: [PhotoTile], images: [UIImage]) {
        guard let i = wanted.firstIndex(where: { $0.id == id }), wanted[i].requesterID == meID else { return }
        if isLive { syncPhotos(id, original: wanted[i].photos, keep: keep, images: images); return }
        wanted[i].photos = keep + newTiles(images, after: keep.count)
    }

    /// The owner of an offer changes its pictures.
    func updateOfferPhotos(_ id: String, keep: [PhotoTile], images: [UIImage]) {
        guard let i = offers.firstIndex(where: { $0.id == id }), offers[i].ownerID == meID else { return }
        if isLive { syncPhotos(id, original: offers[i].photos, keep: keep, images: images); return }
        offers[i].photos = keep + newTiles(images, after: keep.count)
    }

    private func newTiles(_ images: [UIImage], after count: Int) -> [PhotoTile] {
        images.enumerated().map { PhotoTile(symbol: "photo", gradientIndex: count + $0.offset, uiImage: $0.element, uploaderID: meID) }
    }

    /// Live: deletes the pictures that were removed, saves the new order, then uploads the new ones.
    private func syncPhotos(_ id: String, original: [PhotoTile], keep: [PhotoTile], images: [UIImage]) {
        // match by the photo's own key: the tiles are built again whenever the events are loaded
        let keepKeys = Set(keep.map(\.key))
        let removedIDs = original.filter { !keepKeys.contains($0.key) }.compactMap(\.serverID)
        let changedOrder = keep.map(\.key) != original.map(\.key).filter(keepKeys.contains)
        guard !removedIDs.isEmpty || changedOrder || !images.isEmpty else { return }
        let order = keep.compactMap(\.serverID)
        perform { api in
            for photoID in removedIDs { try await api.send("/photos/\(photoID)", method: "DELETE") }
            if changedOrder && !order.isEmpty {
                try await api.send("/events/\(id)/photos/order", method: "PUT", body: PhotoOrderBody(ids: order))
            }
            if !images.isEmpty { try await self.uploadPhotos(images, to: id, api: api) }
        }
    }

    func clearReminder(_ id: String) {
        if isLive {
            perform("Reminder removed") { try await $0.send("/events/\(id)/reminder", method: "DELETE") }
            return
        }
        updateEvent(id) { $0.reminderAt = nil; $0.reminderMessage = "" }
        show("Reminder removed")
    }

    // MARK: Wanted
    /// Live mode only: join/leave through the backend. Mock mode uses the chat flow in `offerHelp`.
    private func liveToggleHelp(_ id: String) {
        guard let s = wanted.first(where: { $0.id == id }) else { return }
        let helping = s.helperIDs.contains(meID)
        perform(helping ? "You're no longer helping" : "Thanks for helping!") {
            try await $0.send("/events/\(id)/\(helping ? "leave" : "join")")
        }
    }
    /// "I can help": opens (or creates) a private chat with the requester. The counter only goes up once
    /// the requester confirms with "Help done" in that chat.
    func offerHelp(_ id: String) {
        if isLive { liveToggleHelp(id); return }
        guard let i = wanted.firstIndex(where: { $0.id == id }) else { return }
        guard wanted[i].requesterID != meID, !wanted[i].isFulfilled || chat("chat-\(id)-\(meID)") != nil else { return }
        let chatID = "chat-\(id)-\(meID)"
        // Nothing is saved yet: the chat only becomes real once the first message is sent.
        if chat(chatID) == nil { draftHelpRequestID = id }
        presentChat(chatID)
    }
    /// Not-yet-saved chat for an "I can help" tap.
    func draftChat(_ id: String) -> Chat? {
        if let oid = draftOfferID, id == "chat-\(oid)-\(meID)", let o = offers.first(where: { $0.id == oid }) {
            return Chat(id: id, title: o.title, subtitle: "with \(user(o.ownerID).firstName)", kind: .offered,
                        communityID: o.communityID, memberIDs: [meID, o.ownerID], messages: [],
                        symbol: o.category.symbol, tint: o.category.gradient.0, originID: oid, offerID: oid, askerID: meID)
        }
        guard let sid = draftHelpRequestID, id == "chat-\(sid)-\(meID)", let s = wanted.first(where: { $0.id == sid }) else { return nil }
        return Chat(id: id, title: s.title, subtitle: "with \(user(s.requesterID).firstName)", kind: .wanted,
                    communityID: s.communityID, memberIDs: [meID, s.requesterID], messages: [],
                    symbol: s.category.symbol, tint: s.category.tint, originID: sid, helpID: sid, helperID: meID)
    }
    private func commitDraft(_ id: String) {
        if let d = draftChat(id), let oid = d.offerID, let i = offers.firstIndex(where: { $0.id == oid }) {
            chats.insert(d, at: 0)
            if !offers[i].interestedIDs.contains(meID) { offers[i].interestedIDs.append(meID) }
            draftOfferID = nil
            return
        }
        guard let d = draftChat(id), let sid = d.helpID, let i = wanted.firstIndex(where: { $0.id == sid }) else { return }
        chats.insert(d, at: 0)
        if !wanted[i].helperIDs.contains(meID) { wanted[i].pendingHelperIDs.append(meID) }
        draftHelpRequestID = nil
    }
    /// Requester taps "Help done" in a chat: the helper is confirmed and the counter goes up.
    func confirmHelp(chatID: String) {
        guard let c = chat(chatID), let sid = c.helpID, let helper = c.helperID,
              let i = wanted.firstIndex(where: { $0.id == sid }), wanted[i].requesterID == meID else { return }
        wanted[i].pendingHelperIDs.removeAll { $0 == helper }
        if !wanted[i].helperIDs.contains(helper) { wanted[i].helperIDs.append(helper) }
        updateChat(chatID) { $0.messages.append(Message(senderID: meID, text: "Help done ✓ Thank you so much!", date: Date())) }
        show("Marked as done. Thank you!")
    }
    func canConfirmHelp(chatID: String) -> Bool {
        guard let c = chat(chatID), let sid = c.helpID, let helper = c.helperID,
              let s = wanted.first(where: { $0.id == sid }) else { return false }
        return s.requesterID == meID && s.pendingHelperIDs.contains(helper)
    }
    func createWanted(title: String, details: String, category: WantedCategory, communityID: String, when: String, place: String = "", organization: String? = nil, needed: Int = 1, emojis: [String]? = nil, photos: [UIImage] = []) {
        if isLive {
            // A need. The free-text "when"/"place" have no columns yet, so they go into the description.
            let text = [details, when.isEmpty ? "" : "When: \(when)", organization.map { "Organization: \($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: "\n\n")
            let body = PostCreateBody(kind: "need", name: title, description: text.isEmpty ? nil : text, place: place.isEmpty ? nil : place,
                                      type: category.apiValue, capacity: needed)
            perform("Request posted") {
                let post: APIPost = try await $0.request("/communities/\(self.serverID(community: communityID))/events", method: "POST", body: body)
                try await self.uploadPhotos(photos, to: post.id, api: $0)
            }
            return
        }
        let id = "s-" + UUID().uuidString.prefix(6)
        let chatID = "chat-" + id
        wanted.insert(WantedRequest(id: id, title: title, details: details.isEmpty ? "Every donation helps!" : details, category: category,
                                   requesterID: meID, communityID: communityID, when: when.isEmpty ? "Flexible" : when,
                                   helperIDs: [], needed: needed, chatID: chatID, emojis: emojis,
                                   organization: organization, place: place,
                                   photos: newTiles(photos, after: 0)), at: 0)
        show("Request posted")
    }

    /// The requester edits their own request. Helpers and chats stay as they are.
    func updateWanted(_ id: String, title: String, details: String, category: WantedCategory, communityID: String,
                     when: String, place: String, organization: String?, needed: Int, emojis: [String]? = nil) {
        if isLive { show("Editing isn't available on the server yet"); return }
        guard let i = wanted.firstIndex(where: { $0.id == id }), wanted[i].requesterID == meID else { return }
        wanted[i].title = title
        wanted[i].details = details.isEmpty ? "Every donation helps!" : details
        wanted[i].category = category
        wanted[i].communityID = communityID
        wanted[i].when = when.isEmpty ? "Flexible" : when
        wanted[i].place = place
        wanted[i].organization = organization
        wanted[i].needed = needed
        wanted[i].emojis = emojis
        show("Request updated")
    }

    func markFulfilled(_ id: String) {
        if isLive {
            guard wanted.first(where: { $0.id == id })?.requesterID == meID else { return }
            perform("Marked as fulfilled. You can post it with Post news in the newsfeed.") {
                let _: APIPost = try await $0.request("/events/\(id)/status", method: "PATCH", body: StatusBody(status: "done"))
            }
            return
        }
        guard let i = wanted.firstIndex(where: { $0.id == id }), wanted[i].requesterID == meID else { return }
        wanted[i].closed = true
        show("Marked as fulfilled. Thank you!")
    }

    // MARK: Resources
    func claim(_ id: String) {
        guard let i = offers.firstIndex(where: { $0.id == id }) else { return }
        let r = offers[i]
        if isLive {
            // Claim the offer, then open the private chat with its owner and say hi.
            let owner = user(r.ownerID).firstName
            perform("Reserved. Say hi to \(owner)!", refreshAfter: false) { api in
                try await api.send("/events/\(id)/join")
                let chat: APIChat = try await api.request("/chats/direct", method: "POST", body: DirectChatBody(userId: r.ownerID))
                let hello = "Hi \(owner)! Is the \(r.title.lowercased()) still available? I'd love to pick it up."
                let _: APIMessage = try await api.request("/chats/\(chat.id)/messages", method: "POST", body: MessageBody(text: hello))
                await self.refresh()
                self.tab = .messages
                self.chatPath = [chat.id]
            }
            return
        }
        askForOffer(id)
    }
    /// "I'd like this": opens a private chat with the owner. Nothing is saved until the first message is sent.
    func askForOffer(_ id: String) {
        guard let i = offers.firstIndex(where: { $0.id == id }), offers[i].ownerID != meID, !offers[i].isGiven else { return }
        let chatID = "chat-\(id)-\(meID)"
        if chat(chatID) == nil { draftOfferID = id }
        presentChat(chatID)
    }
    /// The owner taps "Handed over" in the chat with the person who asked: the offer counts as given away.
    func confirmHandOver(chatID: String) {
        guard let c = chat(chatID), let oid = c.offerID, let asker = c.askerID,
              let i = offers.firstIndex(where: { $0.id == oid }), offers[i].ownerID == meID else { return }
        if isLive {
            let oid = offers[i].id
            perform("Marked as given away. You can post it with Post news in the newsfeed.") {
                let _: APIPost = try await $0.request("/events/\(oid)/status", method: "PATCH", body: StatusBody(status: "done"))
            }
            return
        }
        offers[i].givenToID = asker
        offers[i].interestedIDs.removeAll { $0 == asker }
        updateChat(chatID) { $0.messages.append(Message(senderID: meID, text: "Handed over ✓ Enjoy it!", date: Date())) }
        show("Marked as given away. Thank you!")
    }
    func canConfirmHandOver(chatID: String) -> Bool {
        guard let c = chat(chatID), let oid = c.offerID, let asker = c.askerID,
              let o = offers.first(where: { $0.id == oid }) else { return false }
        return o.ownerID == meID && !o.isGiven && o.interestedIDs.contains(asker)
    }
    /// The owner edits their own offer. Interested people and chats stay as they are.
    func updateOffer(_ id: String, title: String, details: String, category: OfferCategory, communityID: String,
                     place: String, pickup: String) {
        if isLive { show("Editing isn't available on the server yet"); return }
        guard let i = offers.firstIndex(where: { $0.id == id }), offers[i].ownerID == meID else { return }
        offers[i].title = title
        offers[i].details = details.isEmpty ? "Free to a good home." : details
        offers[i].category = category
        offers[i].communityID = communityID
        offers[i].place = place.isEmpty ? offers[i].place : place
        offers[i].pickup = pickup
        show("Offer updated")
    }
    func createOffer(title: String, details: String, category: OfferCategory, communityID: String,
                     place: String = "", pickup: String = "", photos: [UIImage] = []) {
        if isLive {
            // An offer for one person.
            let text = [details, pickup.isEmpty ? "" : "Pick-up: \(pickup)"].filter { !$0.isEmpty }.joined(separator: "\n\n")
            let body = PostCreateBody(kind: "offer", name: title, description: text.isEmpty ? nil : text,
                                      place: place.isEmpty ? nil : place, type: category.apiValue, capacity: 1)
            perform("Offer posted") { api in
                let post: APIPost = try await api.request("/communities/\(self.serverID(community: communityID))/events", method: "POST", body: body)
                try await self.uploadPhotos(photos, to: post.id, api: api)
            }
            return
        }
        let id = "r-" + UUID().uuidString.prefix(6)
        offers.insert(OfferItem(id: id, title: title, details: details.isEmpty ? "Free to a good home." : details,
                                      category: category, ownerID: meID, communityID: communityID,
                                      place: place.isEmpty ? "Freimann" : place, distance: "0.1 km", postedAgo: "Just now", pickup: pickup,
                                      photos: newTiles(photos, after: 0)), at: 0)
        show("Offer posted")
    }

    // MARK: Chats
    func openChat(_ id: String) {
        // OfferedView opens "chat-<offer id>": in live mode that is the private chat with the offer's owner.
        if isLive, chat(id) == nil, id.hasPrefix("chat-"), let r = offer(String(id.dropFirst(5))) {
            openDirectChat(with: r.ownerID)
            return
        }
        guard chat(id)?.memberIDs.contains(meID) == true else { show("Only members can open this chat"); return }
        tab = .messages
        chatPath = [id]
    }
    func presentChat(_ id: String) {
        guard chat(id)?.memberIDs.contains(meID) == true || draftChat(id) != nil else { show("Only members can open this chat"); return }
        presentedChatID = id
    }
    func markRead(_ id: String) {
        updateChat(id) { $0.unread = 0 }
        if isLive {
            perform(refreshAfter: false) { try await $0.send("/chats/\(id)/read") }
            startPolling(id)
        }
    }

    /// Removes a chat from this device's inbox. It does not delete the shared conversation for other members.
    func deleteChat(_ id: String) {
        chats.removeAll { $0.id == id }
        hiddenChatIDs.insert(id)
        UserDefaults.standard.set(Array(hiddenChatIDs), forKey: "hidden.chat.ids")
        if chatPath.contains(id) { chatPath.removeAll { $0 == id } }
        show("Chat deleted")
    }

    /// Private chat with another user, e.g. an event's organizer.
    func openDirectChat(with userID: String) {
        guard userID != meID else { return }
        if isLive { openDirectChatLive(with: userID); return }
        let id = "dm-" + userID
        if chat(id) == nil {
            let other = user(userID)
            chats.insert(Chat(id: id, title: other.name, subtitle: "Private chat", kind: .direct, communityID: nil,
                              memberIDs: [meID, userID], messages: [], symbol: "person.fill", tint: other.tint), at: 0)
        }
        tab = .messages
        chatPath = [id]
    }
    func send(_ text: String, in chatID: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        if isLive { sendLive(t, in: chatID); return }
        if chat(chatID) == nil { commitDraft(chatID) }
        updateChat(chatID) { $0.messages.append(Message(senderID: meID, text: t, date: Date())) }
        // A friendly mock reply so the chat feels alive.
        guard let c = chat(chatID), let replier = c.memberIDs.filter({ $0 != meID }).randomElement() else { return }
        let replies = ["Sounds great! 🙌", "Perfect, thanks for letting us know.", "Count me in!", "Love it. See you there.", "Thanks! I'll bring something to share."]
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            updateChat(chatID) { $0.messages.append(Message(senderID: replier, text: replies.randomElement()!, date: Date())) }
        }
    }
}

// MARK: - Onboarding
extension Store {
    private var onboardedKey: String { "onboarded.\(meID)" }

    /// Starts the first-run flow. In mock mode the demo user starts with no communities, so the flow fills the app.
    func beginOnboarding() {
        interests = []; bio = ""
        UserDefaults.standard.removeObject(forKey: "origin.lat"); UserDefaults.standard.removeObject(forKey: "origin.lon")
        if !isLive { joined = []; selected = [] }
        onboardingPending = true
    }

    /// Live mode: asks for the flow when a freshly registered user has no communities yet.
    /// Users who already belong to communities are marked as done, so they never see it later.
    func checkOnboardingNeeded() {
        guard isLive, !meID.isEmpty, !onboardingPending else { return }
        let done = UserDefaults.standard.bool(forKey: onboardedKey)
        if joined.isEmpty, !done { onboardingPending = true }
        else if !joined.isEmpty, !done { UserDefaults.standard.set(true, forKey: onboardedKey) }
    }

    func finishOnboarding(joining ids: [String], origin newOrigin: (lat: Double, lon: Double), interests picked: [String] = []) {
        origin = newOrigin
        UserDefaults.standard.set(newOrigin.lat, forKey: "origin.lat"); UserDefaults.standard.set(newOrigin.lon, forKey: "origin.lon")
        interests = picked
        UserDefaults.standard.set(picked, forKey: "profile.interests")
        // mock mode starts in the demo neighborhood; a new user belongs where they are
        if !isLive && !ids.contains("freimann") { joined.removeAll { $0 == "freimann" } }
        for id in ids where !isJoined(id) {
            if isLive { perform { try await $0.send("/communities/\(self.serverID(community: id))/join") } }
            else { joined.append(id) }
        }
        if isLive { UserDefaults.standard.set(true, forKey: onboardedKey) }
        tab = .feed
        onboardingPending = false
        show("Welcome to Common Grounds!")
    }
}

// MARK: - Profile editing (stored on the device)
extension Store {
    private var photoURL: URL { URL.documentsDirectory.appending(path: "profile.jpg") }

    func loadProfile() {
        let d = UserDefaults.standard
        hiddenChatIDs = Set(d.stringArray(forKey: "hidden.chat.ids") ?? [])
        if let name = d.string(forKey: "profile.name"), !name.isEmpty, let i = users.firstIndex(where: { $0.id == meID }) { users[i].name = name }
        if let bio = d.string(forKey: "profile.bio") { self.bio = bio }
        if let list = d.stringArray(forKey: "profile.interests") { interests = list }
        // where the person lives (set in onboarding): without it, distances and "nearby" would start from the city centre again after every restart
        if d.object(forKey: "origin.lat") != nil { origin = (lat: d.double(forKey: "origin.lat"), lon: d.double(forKey: "origin.lon")) }
        if let data = try? Data(contentsOf: photoURL) { profileImage = UIImage(data: data) }
    }

    func updateProfile(name: String, bio newBio: String, interests newInterests: [String], image: UIImage?, removeImage: Bool) {
        let d = UserDefaults.standard
        if let i = users.firstIndex(where: { $0.id == meID }) { users[i].name = name }
        bio = newBio; interests = newInterests
        d.set(name, forKey: "profile.name"); d.set(newBio, forKey: "profile.bio"); d.set(newInterests, forKey: "profile.interests")
        if let image {
            profileImage = image
            if let data = image.jpegData(compressionQuality: 0.85) { try? data.write(to: photoURL) }
        } else if removeImage {
            profileImage = nil
            try? FileManager.default.removeItem(at: photoURL)
        }
        if api != nil, image != nil || removeImage {
            // Live mode: the photo also goes to the server so other people see it.
            perform { api in
                if let image, let jpeg = image.uploadJPEG(maxSide: 800) {
                    let _: APIUser = try await api.upload("/me/photo", method: "PUT", jpeg: jpeg.data, width: nil, height: nil)
                } else if removeImage {
                    try await api.send("/me/photo", method: "DELETE")
                }
            }
        }
        show("Profile saved")
    }
}
