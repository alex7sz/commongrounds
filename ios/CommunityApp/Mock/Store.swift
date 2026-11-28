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
    var showEditProfile = false
    /// Profile picture, kept on the device (Documents/profile.jpg). Not synced to the backend yet.
    var profileImage: UIImage?
    /// Shown on the profile; set during onboarding (mock default so the demo profile is not empty).
    var interests: [String] = ["Clean-ups & nature", "Cycling", "Gardening"]
    var bio = "Always up for a clean-up, and a coffee afterwards."
    /// Search origin for nearby communities and events. Set during onboarding, defaults to central Munich.
    var origin = AppConfig.defaultLocation
    var charityProfile: APICharity?
    var tab: AppTab = .feed
    var toast: String?
    var chatPath: [String] = []
    /// Chat shown as a sheet over the current screen (used by "I can help", so the user stays in context).
    var presentedChatID: String?
    var draftHelpSkillID: String?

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
    var skills = MockData.skills
    var resources = MockData.resources
    var chats = MockData.chats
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
    func event(_ id: String) -> Event? { events.first { $0.id == id } }
    func chat(_ id: String) -> Chat? { chats.first { $0.id == id } }
    func resource(_ id: String) -> ResourceItem? { resources.first { $0.id == id } }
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
        events.filter { $0.status == .upcoming && active.contains($0.communityID) }.sorted { $0.date < $1.date }
    }
    var feedPosts: [Event] {
        events.filter { $0.posted && active.contains($0.communityID) }
            .sorted { ($0.postedAt ?? .distantPast) > ($1.postedAt ?? .distantPast) }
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
    func addPhoto(_ id: String) {
        guard let e = event(id) else { return }
        guard e.attendeeIDs.contains(meID) else { show("Only people who joined this event can add photos"); return }
        let tile = MockData.tiles(e.type, count: 1, offset: e.photos.count + 1)[0]
        updateEvent(id) { $0.photos.append(tile) }
        show("Photo added")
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
    func createEvent(title: String, communityID: String, type: EventType, date: Date, place: String, details: String) {
        if isLive {
            // TODO(location): no map pin in the form yet; the event sits next to the community's center.
            let comm = community(communityID)
            let body = PostCreateBody(kind: "event", name: title, description: details.isEmpty ? nil : details, startsAt: date,
                                      place: place.isEmpty ? nil : place,
                                      lat: comm.map { $0.latitude + 0.002 }, lon: comm.map { $0.longitude + 0.002 },
                                      type: type.apiValue)
            perform("Event created") {
                let _: APIPost = try await $0.request("/communities/\(self.serverID(community: communityID))/events", method: "POST", body: body)
            }
            return
        }
        let id = "e-" + UUID().uuidString.prefix(6)
        let comm = community(communityID)
        let chatID = "chat-" + id
        events.append(Event(id: id, title: title, details: details.isEmpty ? "Join us, everyone is welcome!" : details,
                            communityID: communityID, organizerID: meID, date: date,
                            place: place.isEmpty ? "To be announced" : place,
                            latitude: (comm?.latitude ?? 48.137) + 0.002, longitude: (comm?.longitude ?? 11.575) + 0.002,
                            type: type, attendeeIDs: [meID], chatID: chatID))
        chats.insert(Chat(id: chatID, title: title, subtitle: "Event chat", kind: .event, communityID: communityID, memberIDs: [meID],
                          messages: [Message(senderID: meID, text: "Welcome! Use this chat to coordinate. 👋", date: Date())],
                          symbol: type.symbol, tint: type.gradient.0), at: 0)
        show("Event created")
    }

    // MARK: Skills
    /// Live mode only: join/leave through the backend. Mock mode uses the chat flow in `offerHelp`.
    private func liveToggleHelp(_ id: String) {
        guard let s = skills.first(where: { $0.id == id }) else { return }
        let helping = s.helperIDs.contains(meID)
        perform(helping ? "You're no longer helping" : "Thanks! You joined the help group") {
            try await $0.send("/events/\(id)/\(helping ? "leave" : "join")")
        }
    }
    /// "I can help": opens (or creates) a private chat with the requester. The counter only goes up once
    /// the requester confirms with "Help done" in that chat.
    func offerHelp(_ id: String) {
        if isLive { liveToggleHelp(id); return }
        guard let i = skills.firstIndex(where: { $0.id == id }) else { return }
        guard skills[i].requesterID != meID, !skills[i].isFulfilled || chat("chat-\(id)-\(meID)") != nil else { return }
        let chatID = "chat-\(id)-\(meID)"
        // Nothing is saved yet: the chat only becomes real once the first message is sent.
        if chat(chatID) == nil { draftHelpSkillID = id }
        presentChat(chatID)
    }
    /// Not-yet-saved chat for an "I can help" tap.
    func draftChat(_ id: String) -> Chat? {
        guard let sid = draftHelpSkillID, id == "chat-\(sid)-\(meID)", let s = skills.first(where: { $0.id == sid }) else { return nil }
        return Chat(id: id, title: s.title, subtitle: "with \(user(s.requesterID).firstName)", kind: .skill,
                    communityID: s.communityID, memberIDs: [meID, s.requesterID], messages: [],
                    symbol: s.category.symbol, tint: s.category.tint, helpID: sid, helperID: meID)
    }
    private func commitDraft(_ id: String) {
        guard let d = draftChat(id), let sid = d.helpID, let i = skills.firstIndex(where: { $0.id == sid }) else { return }
        chats.insert(d, at: 0)
        if !skills[i].helperIDs.contains(meID) { skills[i].pendingHelperIDs.append(meID) }
        draftHelpSkillID = nil
    }
    /// Requester taps "Help done" in a chat: the helper is confirmed and the counter goes up.
    func confirmHelp(chatID: String) {
        guard let c = chat(chatID), let sid = c.helpID, let helper = c.helperID,
              let i = skills.firstIndex(where: { $0.id == sid }), skills[i].requesterID == meID else { return }
        skills[i].pendingHelperIDs.removeAll { $0 == helper }
        if !skills[i].helperIDs.contains(helper) { skills[i].helperIDs.append(helper) }
        updateChat(chatID) { $0.messages.append(Message(senderID: meID, text: "Help done ✓ Thank you so much!", date: Date())) }
        show("Marked as done. Thank you!")
    }
    func canConfirmHelp(chatID: String) -> Bool {
        guard let c = chat(chatID), let sid = c.helpID, let helper = c.helperID,
              let s = skills.first(where: { $0.id == sid }) else { return false }
        return s.requesterID == meID && s.pendingHelperIDs.contains(helper)
    }
    func createSkill(title: String, details: String, category: SkillCategory, communityID: String, when: String, place: String = "", organization: String? = nil, needed: Int = 1, emojis: [String]? = nil) {
        if isLive {
            // A need. The free-text "when"/"place" have no columns yet, so they go into the description.
            let text = [details, when.isEmpty ? "" : "When: \(when)", organization.map { "Organization: \($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: "\n\n")
            let body = PostCreateBody(kind: "need", name: title, description: text.isEmpty ? nil : text, place: place.isEmpty ? nil : place,
                                      type: category.apiValue, capacity: needed)
            perform("Request posted") {
                let _: APIPost = try await $0.request("/communities/\(self.serverID(community: communityID))/events", method: "POST", body: body)
            }
            return
        }
        let id = "s-" + UUID().uuidString.prefix(6)
        let chatID = "chat-" + id
        skills.insert(SkillRequest(id: id, title: title, details: details.isEmpty ? "Every donation helps!" : details, category: category,
                                   requesterID: meID, communityID: communityID, when: when.isEmpty ? "Flexible" : when,
                                   helperIDs: [], needed: needed, chatID: chatID, emojis: emojis,
                                   organization: organization, place: place), at: 0)
        show("Your request is live")
    }

    /// The requester edits their own request. Helpers and chats stay as they are.
    func updateSkill(_ id: String, title: String, details: String, category: SkillCategory, communityID: String,
                     when: String, place: String, organization: String?, needed: Int, emojis: [String]? = nil) {
        if isLive { show("Editing isn't available on the server yet"); return }
        guard let i = skills.firstIndex(where: { $0.id == id }), skills[i].requesterID == meID else { return }
        skills[i].title = title
        skills[i].details = details.isEmpty ? "Every donation helps!" : details
        skills[i].category = category
        skills[i].communityID = communityID
        skills[i].when = when.isEmpty ? "Flexible" : when
        skills[i].place = place
        skills[i].organization = organization
        skills[i].needed = needed
        skills[i].emojis = emojis
        show("Request updated")
    }

    func markFulfilled(_ id: String) {
        if isLive { show("Closing requests isn't available on the server yet"); return }
        guard let i = skills.firstIndex(where: { $0.id == id }), skills[i].requesterID == meID else { return }
        skills[i].closed = true
        show("Marked as fulfilled. Thank you!")
    }

    // MARK: Resources
    func claim(_ id: String) {
        guard let i = resources.firstIndex(where: { $0.id == id }) else { return }
        let r = resources[i]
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
        resources[i].reservedByID = meID
        let chatID = "chat-" + id
        if chat(chatID) == nil {
            chats.insert(Chat(id: chatID, title: r.title, subtitle: "with \(user(r.ownerID).firstName)", kind: .resource,
                              communityID: r.communityID, memberIDs: [meID, r.ownerID],
                              messages: [Message(senderID: meID, text: "Hi \(user(r.ownerID).firstName)! Is the \(r.title.lowercased()) still available? I'd love to pick it up.", date: Date())],
                              symbol: r.category.symbol, tint: r.category.gradient.0), at: 0)
        }
        show("Reserved. Say hi to \(user(r.ownerID).firstName)!")
        openChat(chatID)
    }
    func createResource(title: String, details: String, category: ResourceCategory, communityID: String) {
        if isLive {
            // An offer for one person.
            let body = PostCreateBody(kind: "offer", name: title, description: details.isEmpty ? nil : details,
                                      type: category.apiValue, capacity: 1)
            perform("Your offer is live") {
                let _: APIPost = try await $0.request("/communities/\(self.serverID(community: communityID))/events", method: "POST", body: body)
            }
            return
        }
        let id = "r-" + UUID().uuidString.prefix(6)
        resources.insert(ResourceItem(id: id, title: title, details: details.isEmpty ? "Free to a good home." : details,
                                      category: category, ownerID: meID, communityID: communityID,
                                      place: "Freimann", distance: "0.1 km", postedAgo: "Just now"), at: 0)
        show("Your offer is live")
    }

    // MARK: Chats
    func openChat(_ id: String) {
        // ResourcesView opens "chat-<offer id>": in live mode that is the private chat with the offer's owner.
        if isLive, chat(id) == nil, id.hasPrefix("chat-"), let r = resource(String(id.dropFirst(5))) {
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
        interests = picked
        for id in ids where !isJoined(id) {
            if isLive { perform { try await $0.send("/communities/\(self.serverID(community: id))/join") } }
            else { joined.append(id) }
        }
        if isLive { UserDefaults.standard.set(true, forKey: onboardedKey) }
        tab = .feed
        onboardingPending = false
        show("Welcome to Common Ground!")
    }
}

// MARK: - Profile editing (stored on the device)
extension Store {
    private var photoURL: URL { URL.documentsDirectory.appending(path: "profile.jpg") }

    func loadProfile() {
        let d = UserDefaults.standard
        if let name = d.string(forKey: "profile.name"), !name.isEmpty, let i = users.firstIndex(where: { $0.id == meID }) { users[i].name = name }
        if let bio = d.string(forKey: "profile.bio") { self.bio = bio }
        if let list = d.stringArray(forKey: "profile.interests") { interests = list }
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
        show("Profile saved")
    }
}
