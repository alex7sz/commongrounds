import SwiftUI
import Observation

@MainActor
@Observable
final class Store {
    /// TODO(backend): temporary. The email form only pretends to sign in until the backend supports it.
    var emailPreviewSession = false
    var tab: AppTab = .feed
    var toast: String?
    var chatPath: [String] = []

    let meID = "me"
    var users = MockData.users
    var communities = MockData.communities
    var joined: [String] = ["munich", "freimann", "running"]
    /// Explicitly picked communities. Empty = no filter = everything.
    var selected: Set<String> = []
    var events = MockData.events
    var skills = MockData.skills
    var resources = MockData.resources
    var chats = MockData.chats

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
        if let i = joined.firstIndex(of: id) {
            guard joined.count > 1 else { show("Keep at least one community"); return }
            joined.remove(at: i)
            selected.remove(id)
        } else {
            joined.append(id)
            show("Joined \(community(id)?.name ?? "community")")
        }
    }
    func createCommunity(name: String, kind: CommunityKind, details: String, radiusKm: Double) {
        let id = "c-" + UUID().uuidString.prefix(6)
        let symbol = kind == .city ? "building.2.fill" : kind == .neighborhood ? "house.fill" : "person.2.fill"
        let tint = Palette.avatarTints.randomElement()!
        communities.append(Community(id: id, name: name, kind: kind, symbol: symbol, tint: tint, details: details,
                                     members: 1, latitude: 48.17, longitude: 11.59, radiusMeters: radiusKm * 1000,
                                     distanceKm: 0.2, impact: "Just started 🌱"))
        joined.append(id)
        show("\(name) created")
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
        updateEvent(id) { $0.status = .completed }
        show("Event marked as completed")
    }
    func post(_ id: String, impact: String, caption: String, story: String) {
        guard let e = event(id) else { return }
        updateEvent(id) {
            $0.posted = true
            $0.postedAt = Date()
            $0.impact = impact.isEmpty ? e.type.defaultImpact : impact
            if $0.photos.isEmpty { $0.photos = MockData.tiles(e.type, count: 2) }
            $0.caption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
            $0.story = story.trimmingCharacters(in: .whitespacesAndNewlines)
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
        updateEvent(id) {
            if $0.myReactions.contains(r) {
                $0.myReactions.remove(r); $0.reactions[r, default: 0] = max(0, $0.reactions[r, default: 0] - 1)
            } else {
                $0.myReactions.insert(r); $0.reactions[r, default: 0] += 1
            }
        }
    }
    func createEvent(title: String, communityID: String, type: EventType, date: Date, place: String, details: String) {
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
    func toggleHelp(_ id: String) {
        guard let s = skills.first(where: { $0.id == id }), let i = skills.firstIndex(where: { $0.id == id }) else { return }
        if s.helperIDs.contains(meID) {
            skills[i].helperIDs.removeAll { $0 == meID }
            updateChat(s.chatID) { $0.memberIDs.removeAll { $0 == meID } }
            show("You're no longer helping")
        } else {
            skills[i].helperIDs.append(meID)
            updateChat(s.chatID) { if !$0.memberIDs.contains(meID) { $0.memberIDs.append(meID) } }
            show("Thanks! You joined the help group")
        }
    }
    func createSkill(title: String, details: String, category: SkillCategory, communityID: String, when: String) {
        let id = "s-" + UUID().uuidString.prefix(6)
        let chatID = "chat-" + id
        skills.insert(SkillRequest(id: id, title: title, details: details.isEmpty ? "Any help is appreciated!" : details, category: category,
                                   requesterID: meID, communityID: communityID, when: when.isEmpty ? "Flexible" : when,
                                   helperIDs: [], needed: 1, chatID: chatID), at: 0)
        chats.insert(Chat(id: chatID, title: title, subtitle: "Help group", kind: .skill, communityID: communityID, memberIDs: [meID],
                          messages: [], symbol: "hand.raised.fill", tint: Palette.plum), at: 0)
        show("Request posted")
    }

    // MARK: Resources
    func claim(_ id: String) {
        guard let i = resources.firstIndex(where: { $0.id == id }) else { return }
        let r = resources[i]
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
        let id = "r-" + UUID().uuidString.prefix(6)
        resources.insert(ResourceItem(id: id, title: title, details: details.isEmpty ? "Free to a good home." : details,
                                      category: category, ownerID: meID, communityID: communityID,
                                      place: "Freimann", distance: "0.1 km", postedAgo: "Just now"), at: 0)
        show("Your offer is live")
    }

    // MARK: Chats
    func openChat(_ id: String) {
        guard chat(id)?.memberIDs.contains(meID) == true else { show("Only members can open this chat"); return }
        tab = .messages
        chatPath = [id]
    }
    func markRead(_ id: String) { updateChat(id) { $0.unread = 0 } }
    func send(_ text: String, in chatID: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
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
