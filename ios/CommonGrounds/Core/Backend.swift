import SwiftUI
import CoreLocation

// Live mode of the Store: loads everything from the backend and sends the user's actions to it.
// The views only talk to the Store, so they work the same in live mode (signed in with Apple or dev login)
// and in mock mode (the "Continue with email" preview, which keeps using Mock/MockData.swift).
//
// Ids: posts, chats and users use the backend UUID strings. Communities use their slug when they have one
// (so the outlines and images hard-coded under Mock/ keep working), otherwise the UUID; the Store maps
// between the two with `serverCommunityID` / `localCommunityID`.

// MARK: - Enum <-> API values (the backend stores the Swift case names)

extension EventType {
    var apiValue: String { String(describing: self) }
    init?(api: String?) { guard let v = Self.allCases.first(where: { $0.apiValue == api }) else { return nil }; self = v }
}

extension WantedCategory {
    var apiValue: String { String(describing: self) }
    init?(api: String?) { guard let v = Self.allCases.first(where: { $0.apiValue == api }) else { return nil }; self = v }
}

extension OfferCategory {
    var apiValue: String { String(describing: self) }
    init?(api: String?) { guard let v = Self.allCases.first(where: { $0.apiValue == api }) else { return nil }; self = v }
}

extension CommunityKind {
    var apiValue: String { String(describing: self) }
    init(api: String) { self = Self.allCases.first { $0.apiValue == api } ?? .neighborhood }
    var symbol: String {
        switch self {
        // every community uses the same icon: a person
        case .city, .neighborhood, .interest: return "person.3.fill"
        }
    }
}

extension Reaction {
    var apiValue: String { String(describing: self) }
    init?(api: String) { guard let v = Self.allCases.first(where: { $0.apiValue == api }) else { return nil }; self = v }
}

// MARK: - Connecting

extension Store {
    var isLive: Bool { api != nil }

    /// Switches to live mode: drops the mock data and loads the signed-in user's data, then refreshes every 15 s.
    func connect(api: APIClient, onUnauthorized: @escaping () -> Void) {
        disconnect()
        self.api = api
        self.onUnauthorized = onUnauthorized
        NotificationSettings.shared.start(api: api)
        meID = ""
        charityProfile = nil
        users = []; communities = []; joined = []; selected = []
        events = []; exchangePosts = []; wanted = []; offers = []; chats = []
        chatPath = []; tab = .feed
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    /// Back to mock mode (signed out, or the email preview session).
    func disconnect() {
        refreshTask?.cancel(); refreshTask = nil
        pollTask?.cancel(); pollTask = nil
        liveChatSocket?.stop(); liveChatSocket = nil
        guard api != nil else { return }
        api = nil
        onUnauthorized = nil
        serverCommunityID = [:]; localCommunityID = [:]
        loadedChats = []; seenMessageIDs = []; lastMessageAt = [:]
        meID = "me"
        users = MockData.users; communities = MockData.communities; joined = ["munich", "freimann", "running"]
        selected = []; events = MockData.events; exchangePosts = []; wanted = MockData.wanted; offers = MockData.offers
        charityProfile = nil
        chats = MockData.chats; impactTags = ImpactMetric.defaults
        chatPath = []; tab = .feed
    }

    /// Runs a backend call, shows `success` as a toast, then reloads. Errors become toasts; 401 signs out.
    func perform(_ success: String? = nil, refreshAfter: Bool = true, refreshOnError: Bool = false,
                 _ op: @escaping @MainActor (APIClient) async throws -> Void) {
        guard let api else { return }
        Task {
            do {
                try await op(api)
                if let success { show(success) }
                if refreshAfter { await refresh() }
            } catch {
                handle(error)
                // After an optimistic change: load the real state again so the screen shows what the server has.
                if refreshOnError { await refresh() }
            }
        }
    }

    func handle(_ error: Error) {
        if let e = error as? APIError, e.isUnauthorized {
            onUnauthorized?()
            return
        }
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return }
        if let e = error as? APIError, let detail = e.detail { show(detail); return }
        show((error as? URLError) != nil ? "Can't reach the server" : "Something went wrong")
    }

    func serverID(community localID: String) -> String { serverCommunityID[localID] ?? localID }

    // MARK: - Loading

    func refresh() async {
        guard let api else { return }
        refreshSeq += 1
        let seq = refreshSeq
        let origin = self.origin
        do {
            async let meCall: APIUser = api.request("/me")
            async let mineCall: [APICommunity] = api.request("/me/communities")
            async let nearbyCall: [APICommunity] = api.request(
                "/communities/nearby?lat=\(origin.lat)&lon=\(origin.lon)&max_km=60")
            async let postsCall: [APIPost] = api.request("/events?lat=\(origin.lat)&lon=\(origin.lon)")
            async let chatsCall: [APIChat] = api.request("/chats")
            async let tagsCall: [APIImpactTag] = api.request("/impact-tags")
            let (me, mine, nearby, posts, chatList, tags) =
                try await (meCall, mineCall, nearbyCall, postsCall, chatsCall, tagsCall)
            charityProfile = me.accountType == "charity" ? try? await api.request("/me/charity") : nil
            guard isLive, seq > appliedRefreshSeq else { return }
            appliedRefreshSeq = seq
            apply(me: me, mine: mine, nearby: nearby, posts: posts, chats: chatList, tags: tags)
        } catch {
            handle(error)
        }
    }

    private func apply(me: APIUser, mine: [APICommunity], nearby: [APICommunity], posts: [APIPost],
                       chats chatList: [APIChat], tags: [APIImpactTag]) {
        var people: [String: User] = Dictionary(users.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        /// Adds a person we have not seen yet; for known people the photo follows the server (nil = no photo).
        func remember(_ id: String?, _ name: String?, _ photo: String?) {
            guard let id else { return }
            let url = photo.flatMap(URL.init(string:))
            if people[id] == nil {
                people[id] = User(id: id, name: name ?? "Neighbor", tintIndex: Store.tintIndex(id), photoURL: url)
            } else {
                people[id]?.photoURL = url
            }
        }
        meID = me.id
        remember(me.id, me.name, me.photoUrl)

        // Communities: nearby ones (with distance) plus the joined ones that are further away
        var seen = Set<String>()
        var mapped: [Community] = []
        for c in nearby + mine where seen.insert(c.id).inserted {
            let local = c.slug ?? c.id
            serverCommunityID[local] = c.id
            localCommunityID[c.id] = local
            mapped.append(community(from: c))
        }
        communities = mapped
        boundaries = Dictionary((nearby + mine).compactMap { c in
            c.boundary.map { (c.slug ?? c.id, $0.coordinates) }
        }.filter { !$0.1.isEmpty }, uniquingKeysWith: { a, _ in a })
        joined = mine.map { $0.slug ?? $0.id }
        // A join or leave that the server hasn't confirmed yet wins over what this (possibly older) answer says.
        for (id, wantsToBeMember) in pendingMembership {
            if wantsToBeMember { if !joined.contains(id) { joined.append(id) } } else { joined.removeAll { $0 == id } }
        }
        selected = selected.intersection(Set(joined))
        impactTags = tags.map { ImpactMetric(slug: $0.slug, name: $0.name, unit: $0.unit) }

        var newEvents: [Event] = [], newWanted: [WantedRequest] = [], newOffers: [OfferItem] = [], newExchange: [Event] = []
        for p in posts {
            p.participants.forEach { remember($0.id, $0.name, $0.photoUrl) }
            guard let communityID = localCommunityID[p.communityId] else { continue }
            switch p.kind {
            case "need":
                if p.status == "open" { newWanted.append(wanted(from: p, communityID: communityID)) }
                newExchange.append(event(from: p, communityID: communityID))
            case "offer":
                if p.status == "open" { newOffers.append(offer(from: p, communityID: communityID)) }
                newExchange.append(event(from: p, communityID: communityID))
            default: newEvents.append(event(from: p, communityID: communityID))
            }
        }
        events = newEvents
        exchangePosts = newExchange
        wanted = newWanted.sorted { $0.id > $1.id }
        offers = newOffers

        for c in chatList {
            c.members.forEach { remember($0.id, $0.name, $0.photoUrl) }
            remember(c.lastMessage?.userId, c.lastMessage?.userName, c.lastMessage?.userPhotoUrl)
        }
        users = Array(people.values)
        chats = chatList.map(chat(from:)).filter { !hiddenChatIDs.contains($0.id) }
    }

    private func community(from c: APICommunity) -> Community {
        let kind = CommunityKind(api: c.kind)
        let local = c.slug ?? c.id
        // Seeded communities borrow the prototype's icon and color.
        let mock = c.slug.flatMap { slug in MockData.communities.first { $0.id == slug } }
        let previous = communities.first { $0.id == local }
        return Community(id: local, name: c.name, kind: kind, symbol: mock?.symbol ?? kind.symbol,
                         tint: mock?.tint ?? Palette.avatarTints[Store.tintIndex(c.id) % Palette.avatarTints.count],
                         details: c.description ?? "", members: c.memberCount, latitude: c.lat, longitude: c.lon,
                         radiusMeters: Double(c.radiusM), distanceKm: c.distanceKm ?? previous?.distanceKm ?? 0,
                         impact: Store.impactLabel(events: c.postedEventCount, c.impact),
                         isAdmin: c.role == "admin", isSeeded: c.slug != nil)
    }

    private func event(from p: APIPost, communityID: String) -> Event {
        let type = EventType(api: p.type) ?? .social
        let comm = community(communityID)
        var e = Event(id: p.id, title: p.name, details: p.description ?? "", communityID: communityID,
                      organizerID: p.organizerId ?? "", date: p.startsAt ?? p.createdAt,
                      place: p.place ?? "To be announced",
                      latitude: p.lat ?? comm?.latitude ?? AppConfig.defaultLocation.lat,
                      longitude: p.lon ?? comm?.longitude ?? AppConfig.defaultLocation.lon,
                      type: type, attendeeIDs: p.participants.filter { $0.status == "accepted" }.map(\.id),
                      chatID: p.chatId ?? "")
        e.status = (p.status == "took_place" || p.status == "done") ? .completed : p.status == "cancelled" ? .cancelled : .upcoming
        e.exchange = p.kind == "need" ? .need : p.kind == "offer" ? .offer : nil
        e.posted = p.postedAt != nil
        e.capacity = p.capacity
        e.reminderAt = p.reminderAt
        e.reminderMessage = p.reminderMessage ?? ""
        e.organizerIsCharity = p.organizerIsCharity ?? false
        e.postedAt = p.postedAt
        // Uploaded photos. Seeded demo events without uploads keep the bundled photos of their type.
        if !p.photos.isEmpty {
            e.photos = photoTiles(p.photos, seed: EventType.allCases.firstIndex(of: type) ?? 0)
        } else if p.id.hasPrefix("5eed0000-"), e.status == .completed {
            e.photos = MockData.tiles(type, count: 3)
        }
        e.impact = Store.impactLabel(events: nil, p.impacts)
        e.impactSlug = p.impacts.first?.slug
        e.impactAmount = p.impacts.first?.amount
        e.caption = p.caption ?? ""
        e.story = p.story ?? ""
        e.reactions = Dictionary(uniqueKeysWithValues: p.reactions.compactMap { k, v in Reaction(api: k).map { ($0, v) } })
        e.myReactions = Set(p.myReactions.compactMap(Reaction.init(api:)))
        return e
    }

    private func helpers(_ p: APIPost) -> [String] {
        p.participants.filter { $0.role == "participant" && $0.status == "accepted" }.map(\.id)
    }

    private func wanted(from p: APIPost, communityID: String) -> WantedRequest {
        let helpers = helpers(p)
        return WantedRequest(id: p.id, title: p.name, details: p.description ?? "",
                            category: WantedCategory(api: p.type) ?? .care, requesterID: p.organizerId ?? "",
                            communityID: communityID,
                            when: p.startsAt.map { "\($0.dayLabel) · \($0.timeLabel)" } ?? "Flexible",
                            helperIDs: helpers, needed: p.capacity ?? max(1, helpers.count), chatID: p.chatId ?? "",
                            photos: photoTiles(p.photos, seed: 0))
    }

    private func offer(from p: APIPost, communityID: String) -> OfferItem {
        OfferItem(id: p.id, title: p.name, details: p.description ?? "",
                     category: OfferCategory(api: p.type) ?? .other, ownerID: p.organizerId ?? "",
                     communityID: communityID, place: p.place ?? community(communityID)?.name ?? "",
                     distance: p.distanceKm.map { String(format: "%.1f km", $0) } ?? "nearby",
                     reservedByID: helpers(p).first, postedAgo: p.createdAt.ago,
                     photos: photoTiles(p.photos, seed: 0))
    }

    private func chat(from c: APIChat) -> Chat {
        let communityID = c.communityId.flatMap { localCommunityID[$0] }
        let kind: ChatKind, subtitle: String, symbol: String, tint: Color
        switch (c.kind, c.eventKind) {
        case ("direct", _):
            kind = .direct; subtitle = "Private chat"; symbol = "person.fill"
            let other = c.members.first { $0.id != meID }?.id ?? c.id
            tint = Palette.avatarTints[Store.tintIndex(other) % Palette.avatarTints.count]
        case ("community", _):
            let comm = communityID.flatMap { self.community($0) }
            kind = .community; subtitle = "Community chat"
            symbol = comm?.symbol ?? "person.3.fill"; tint = comm?.tint ?? Palette.primary
        case (_, "need"):
            kind = .wanted; subtitle = "Wanted"; symbol = "hand.raised.fill"; tint = Palette.plum
        case (_, "offer"):
            let category = OfferCategory(api: c.eventType) ?? .other
            kind = .offered; subtitle = "Offered"; symbol = category.symbol; tint = category.gradient.0
        default:
            let type = EventType(api: c.eventType) ?? .social
            kind = .event; subtitle = "Event chat"; symbol = type.symbol; tint = type.gradient.0
        }
        let previous = self.chat(c.id)
        var messages = previous?.messages ?? []
        if loadedChats.contains(c.id) {
            if let last = c.lastMessage, last.createdAt > (lastMessageAt[c.id] ?? .distantPast) {
                Task { await loadMessages(c.id) }
            }
        } else {
            messages = c.lastMessage.map { [message(from: $0)] } ?? []
        }
        let originID = kind == .community ? communityID : c.eventId
        return Chat(id: c.id, title: c.title ?? "Chat", subtitle: subtitle, kind: kind, communityID: communityID,
                    memberIDs: c.members.map(\.id), messages: messages, unread: c.unread, symbol: symbol, tint: tint,
                    originID: originID)
    }

    private func message(from m: APIMessage) -> Message {
        Message(senderID: m.userId ?? "", text: m.text, date: m.createdAt)
    }

    // MARK: - Chat messages (polling)

    /// Loads the messages the app does not have yet. The first call loads the latest 200.
    func loadMessages(_ chatID: String) async {
        guard let api else { return }
        var path = "/chats/\(chatID)/messages"
        if loadedChats.contains(chatID), let since = lastMessageAt[chatID] {
            let stamp = ISO8601DateFormatter.withFractions.string(from: since)
            path += "?since=" + (stamp.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? stamp)
        }
        do {
            let incoming: [APIMessage] = try await api.request(path)
            guard let i = chats.firstIndex(where: { $0.id == chatID }) else { return }
            if !loadedChats.contains(chatID) {
                chats[i].messages = []
                loadedChats.insert(chatID)
            }
            var gotNew = false
            for m in incoming where seenMessageIDs.insert(m.id).inserted {
                if users.first(where: { $0.id == m.userId }) == nil, let id = m.userId {
                    users.append(User(id: id, name: m.userName ?? "Neighbor", tintIndex: Store.tintIndex(id),
                                      photoURL: m.userPhotoUrl.flatMap(URL.init(string:))))
                }
                chats[i].messages.append(message(from: m))
                lastMessageAt[chatID] = max(lastMessageAt[chatID] ?? .distantPast, m.createdAt)
                gotNew = true
            }
            if gotNew, chatPath.last == chatID {
                chats[i].unread = 0
                try? await api.send("/chats/\(chatID)/read")
            }
        } catch {
            handle(error)
        }
    }

    /// Opens the live stream for the chat. HTTP remains the durable fallback and is used for history.
    func startPolling(_ chatID: String) {
        pollTask?.cancel()
        liveChatSocket?.stop()
        guard let api, let url = api.websocketURL("/chats/\(chatID)/socket") else { return }
        let socket = LiveChatSocket(url: url)
        socket.onMessage = { [weak self] message in self?.receiveLiveMessage(message, in: chatID) }
        socket.onTyping = { [weak self] userID, isTyping in
            guard let self, userID != self.meID else { return }
            if isTyping { self.typingUserIDs.insert(userID) } else { self.typingUserIDs.remove(userID) }
        }
        liveChatSocket = socket
        socket.start()
        Task { await loadMessages(chatID) }
    }

    func setTyping(_ isTyping: Bool, in chatID: String) {
        guard liveChatSocket != nil, chatPath.last == chatID else { return }
        liveChatSocket?.sendTyping(isTyping)
    }

    private func receiveLiveMessage(_ m: APIMessage, in chatID: String) {
        guard let i = chats.firstIndex(where: { $0.id == chatID }), seenMessageIDs.insert(m.id).inserted else { return }
        if let id = m.userId, users.first(where: { $0.id == id }) == nil {
            users.append(User(id: id, name: m.userName ?? "Neighbor", tintIndex: Store.tintIndex(id),
                              photoURL: m.userPhotoUrl.flatMap(URL.init(string:))))
        }
        chats[i].messages.append(message(from: m))
        lastMessageAt[chatID] = max(lastMessageAt[chatID] ?? .distantPast, m.createdAt)
        if chatPath.last == chatID { chats[i].unread = 0 }
    }

    func sendLive(_ text: String, in chatID: String) {
        perform(refreshAfter: false) { [weak self] api in
            let m: APIMessage = try await api.request("/chats/\(chatID)/messages", method: "POST", body: MessageBody(text: text))
            guard let self, let i = self.chats.firstIndex(where: { $0.id == chatID }) else { return }
            if self.seenMessageIDs.insert(m.id).inserted {
                self.chats[i].messages.append(self.message(from: m))
                self.lastMessageAt[chatID] = max(self.lastMessageAt[chatID] ?? .distantPast, m.createdAt)
            }
        }
    }

    /// Opens (creating it the first time) the private chat with another user, e.g. an event's organizer.
    func openDirectChatLive(with userID: String) {
        perform(refreshAfter: false) { [weak self] api in
            let c: APIChat = try await api.request("/chats/direct", method: "POST", body: DirectChatBody(userId: userID))
            guard let self else { return }
            self.hiddenChatIDs.remove(c.id)
            UserDefaults.standard.set(Array(self.hiddenChatIDs), forKey: "hidden.chat.ids")
            await self.refresh()
            self.tab = .messages
            self.chatPath = [c.id]
        }
    }

    // MARK: - Helpers

    static func tintIndex(_ id: String) -> Int { id.unicodeScalars.reduce(0) { $0 + Int($1.value) } }

    /// "3 events · 14 bags of litter · 630 km run"
    static func impactLabel(events: Int?, _ impacts: [APIImpact]) -> String {
        var parts = impacts.map { "\($0.amount.formatted(.number.precision(.fractionLength(0...1)))) \($0.unit)" }
        if let events, events > 0 { parts.insert(events == 1 ? "1 event" : "\(events) events", at: 0) }
        return parts.joined(separator: " · ")
    }
}

extension ISO8601DateFormatter {
    static let withFractions: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}

extension GeoJSONShape {
    init(coordinates rings: [[CLLocationCoordinate2D]]) {
        self.init(rings: rings.map { $0.map { [$0.longitude, $0.latitude] } })
    }
    var coordinates: [[CLLocationCoordinate2D]] {
        rings.map { $0.compactMap { $0.count >= 2 ? CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) : nil } }
    }
}

// MARK: - Photo uploads

extension UIImage {
    /// The photo as it is uploaded: at most `maxSide` px on the longest side, JPEG. Redrawing the image drops
    /// its metadata, so the location where the photo was taken never leaves the phone.
    func uploadJPEG(maxSide: CGFloat = 1600, quality: CGFloat = 0.8) -> (data: Data, width: Int, height: Int)? {
        let longest = max(size.width, size.height)
        let factor = longest > maxSide ? maxSide / longest : 1
        let target = CGSize(width: (size.width * factor).rounded(), height: (size.height * factor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let redrawn = UIGraphicsImageRenderer(size: target, format: format).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
        guard let data = redrawn.jpegData(compressionQuality: quality) else { return nil }
        return (data, Int(target.width), Int(target.height))
    }
}

extension Store {
    /// Uploads photos to a post one after the other, in the given order.
    func uploadPhotos(_ images: [UIImage], to postID: String, api: APIClient) async throws {
        for image in images {
            guard let jpeg = image.uploadJPEG() else { continue }
            let _: APIPhoto = try await api.upload("/events/\(postID)/photos", jpeg: jpeg.data,
                                                   width: jpeg.width, height: jpeg.height)
        }
    }

    func photoTiles(_ photos: [APIPhoto], seed: Int) -> [PhotoTile] {
        photos.enumerated().map { i, p in PhotoTile(symbol: "photo", gradientIndex: seed + i, url: p.url, serverID: p.id, uploaderID: p.uploadedBy) }
    }
}
